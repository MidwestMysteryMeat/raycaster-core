# The raycaster

`raycaster.lua` renders a first-person 3D view of a 2D tile grid using the DDA
(Digital Differential Analyzer) algorithm — the Wolfenstein 3D technique. There is no
3D geometry, no depth buffer in the GPU sense and no perspective matrix. For each
vertical column of pixels on screen it walks one ray through the grid until it hits
something solid, then draws a single textured vertical strip whose height is the
reciprocal of the hit distance.

Everything is `love.graphics` calls against a canvas. It runs on the CPU for the ray
walk and on the GPU only for the strip blits.

## Public API

```lua
local Raycaster = require("raycaster")

Raycaster.init(config, gameMap, themeName)   -- config needs renderWidth/renderHeight
Raycaster.render(viewState, config)          -- returns a z-buffer (array, one per column)

Raycaster.setTheme(themeName)                -- regenerates all textures + sky/floor
Raycaster.getTheme()

Raycaster.addCeilingZone(x1, y1, x2, y2)     -- these tiles get a ceiling, not sky
Raycaster.clearCeilingZones()
Raycaster.hasCeiling(x, y)

Raycaster.setFlooding(module)                -- optional; see "Optional flooding hook"
```

`init` must be called before `render`, and again whenever the map changes — it caches
the map reference, sizes internal canvases, generates every texture, and pre-allocates
one `love.graphics.Quad` per texture column so the render loop allocates nothing.

### The view state

`render` takes a plain table, not a player object. It reads six required fields and two
optional ones:

| Field | Meaning |
|---|---|
| `x`, `y` | Camera position in tile units (fractional) |
| `dirX`, `dirY` | Unit facing vector |
| `planeX`, `planeY` | Camera plane, perpendicular to facing. Its length sets the FOV. |
| `horizonShift` | Optional. Pixels to move the horizon by — vertical look and view bob. |
| `minRenderDist` | Optional. Skip hits closer than this, so a third-person camera does not render the wall it is sitting inside. |

`camera.lua` produces exactly this shape for both first and third person, which is why
the renderer needs no knowledge of either. Anything that can fill in those fields can
drive it.

The classic FOV relationship applies: with `dir` a unit vector, `|plane| = tan(fov/2)`.
The default `planeY = 0.66` is roughly a 66° horizontal FOV.

## Tile encoding

The renderer reads the grid through `map:getTile(x, y)` and interprets the value:

| Value | Meaning |
|---:|---|
| `0` | Empty, walkable, ray passes through |
| `1`–`5` | Solid wall, indexes into the theme's five-colour wall palette |
| `10` | Door — geometry comes from the `Doors` module, not the grid |
| `11` | Stairs up |
| `12` | Stairs down |

Any grid with a `getTile(x, y)` method works. `worldgen.lua` supplies one, but so would a
hand-authored table with a two-line metatable.

## The render pipeline

`Raycaster.render` runs these stages in order, all into the currently bound canvas:

1. **Sky and floor.** A pre-rendered gradient canvas (`generateSkyFloor`) is blitted
   whole. Built once per theme from `theme.sky.top/bottom` and `theme.floor.near/far`,
   so it costs one draw call rather than a per-pixel floorcast.
2. **Corruption floor** (`renderCorruptedFloor`) — per-tile tinted quads for any tile the
   `Corruption` module reports as affected.
3. **Flooded floor** (`renderFloodedFloor`) — no-ops unless a flooding module was
   injected.
4. **The wall loop** — one DDA walk per screen column. This is the bulk of the work.
5. **Water plane and submerged overlay** — also no-ops without a flooding module.

### The DDA walk

For column `x` of `screenWidth`:

```lua
local cameraX = 2 * x / screenWidth - 1      -- -1 at left edge, +1 at right
local rayDirX = dirX + planeX * cameraX
local rayDirY = dirY + planeY * cameraX
```

The ray starts in the camera's tile and steps to the next grid line — either vertical or
horizontal, whichever is nearer — accumulating `sideDistX` / `sideDistY` by the constant
per-axis step lengths `deltaDistX = |1/rayDirX|` and `deltaDistY = |1/rayDirY|`. Because
those deltas are constant, each step is two adds and a compare; no square roots and no
trigonometry inside the loop.

Stepping stops on the first solid tile, or after `Atmosphere.getMaxViewDist()` steps —
so view distance is an atmosphere property, and fog is not painted over geometry that was
drawn anyway, it is geometry that was never walked to. `side` records whether the hit
crossed a vertical or horizontal grid line, which gives free directional shading and the
correct texture axis.

The distance used is the **perpendicular** distance to the wall plane, not the ray
length. Using the ray length instead is the classic fisheye bug.

```lua
perpWallDist  = (side == 0) and (sideDistX - deltaDistX) or (sideDistY - deltaDistY)
lineHeight    = screenHeight / perpWallDist
```

`perpWallDist` is clamped to a floor of `0.2`, and `lineHeight` to a ceiling of 4×
`screenHeight`, so standing flush against a wall cannot produce an absurd strip.

### Shading

Strips are drawn as a single textured column quad tinted by `setColor` — there is no
per-pixel work. The tint is built in this order:

1. **Distance falloff.** Reciprocal, not exponential, and floored so walls dim with
   distance but never reach black:
   ```lua
   distFactor = 1 / (1 + perpWallDist * fogDensity * 2)
   shade      = ambient * (0.2 + 0.8 * distFactor)
   ```
2. **Side darkening.** Hits that crossed a horizontal grid line (`side == 1`) get
   `shade * 0.75`. That single multiply is the whole lighting model, and it is what makes
   corners legible. Doors and stairs are exempt so their own texture reads clearly.
3. **Fog blend.** A linear lerp toward `Atmosphere.getFogColor()`, saturating at 85% so
   distant walls never fully dissolve:
   ```lua
   fogT = min(perpWallDist * fogDensity * 0.5, 0.85)
   r    = shade * (1 - fogT) + fogColor[1] * fogT
   ```
4. **Corruption tint** — `Corruption.applyTint(r, g, b, level)` for the hit tile.
5. **Water tint** — only if a flooding module is present.
6. **Colour grading** — `Atmosphere.applyColorGrading` applies desaturation and an RGB
   shift, which is where each environment's overall cast comes from.

Texture X comes from the fractional part of the hit coordinate along the wall, mirrored
for two of the four facing cases so adjacent walls do not show reversed texture.

The per-frame constants (fog density, fog colour, ambient, max view distance, half
screen height) are hoisted out of the column loop, and `math.floor/min/max/sin/abs` are
localised at module scope. That matters: this loop runs `renderWidth` times per frame.

### Doors

Doors are not grid geometry. When the walk enters a tile the `Doors` module claims, it
branches on the door's swing angle:

- **Closed** (`angle <= 0.01`): treated exactly like a wall at the cell boundary, with
  the texture coordinate derived the same way. This keeps closed doors flush with the
  wall line instead of floating inside the cell.
- **Open or opening**: `Doors.rayIntersect` does a real ray-versus-line-segment test
  against the swung door plane, so a half-open door renders at its actual angle and you
  can see past it.

### Ceilings

Ceiling zones are rectangles registered with `addCeilingZone`. Tiles inside one get the
generated ceiling texture; tiles outside get the sky gradient. This is what separates
indoor biomes from outdoor ones — see `applyCeilingZones` in `main.lua`, which registers
the whole grid when `biome.hasCeiling` is set and nothing otherwise.

Zone lookup is a linear scan over the zone list, so keep the list short. One
whole-grid rectangle is the intended usage; hundreds of per-room rectangles would show up
in the profile.

## Textures

**No image files.** `generateTextures` builds a 64×64 `ImageData` per wall colour in the
active theme, filling it with an offset brick pattern (16×8 bricks, alternating rows
offset by half a brick, mortar lines darkened to 60%) plus ±0.075 per-pixel noise, then
uploads it with nearest filtering and repeat wrap. Door, ceiling, corrupted-floor and
stairs textures are generated the same way from the theme's palette.

Consequences worth knowing:

- Switching theme regenerates six texture sets — do it on load or on a transition, not
  per frame.
- The noise comes from the global `math.random`, so texture detail is only reproducible if
  the RNG was seeded beforehand. In the demo it is: `WorldGen.generate` seeds it, and
  `Raycaster.init` runs immediately after, so the same seed gives the same walls.
- Adding real textures means replacing the bodies of the `generate*Texture` functions.
  Nothing downstream cares where the `Image` came from, as long as it is 64×64 and set
  to `repeat` wrap.

## The z-buffer

`render` returns a table holding the `perpWallDist` of each column's wall hit, keyed by
column index `0 .. renderWidth-1` (zero-based, so `#zBuffer` is one less than the column
count). That is what billboard sprites need in order to be occluded correctly — draw a
sprite column only where its distance is less than the z-buffer entry.

There is no sprite renderer here — the return value is the integration point if you want
to add one.

## Optional flooding hook

`setFlooding(module)` injects a water simulation. Every call site is nil-guarded, so the
renderer works fully without one, which is how the water simulation was dropped from the
original game without touching `raycaster.lua`. A module passed in must provide:

```
getFogMultiplier()          getRoomWaterLevel()      getSubmergedOverlay()
getLevelFast(x, y)          isBreachFast(x, y)       getAllFlooded()
getColor(level)             applyTint(r, g, b, level)
```

## Using it in another project

Minimum viable integration:

```lua
local Raycaster = require("raycaster")

local CONFIG = { renderWidth = 640, renderHeight = 400 }
local canvas = love.graphics.newCanvas(CONFIG.renderWidth, CONFIG.renderHeight)
canvas:setFilter("nearest", "nearest")

-- Any table with getTile(x, y) will do.
local grid = { {1,1,1,1}, {1,0,0,1}, {1,0,0,1}, {1,1,1,1} }
local map = { getTile = function(_, x, y) return (grid[y] and grid[y][x]) or 1 end }

require("corruption").init()
require("atmosphere").init("dungeon")
require("doors").init()
Raycaster.init(CONFIG, map, "dungeon")

function love.draw()
    love.graphics.setCanvas(canvas)
    love.graphics.clear()
    Raycaster.render({
        x = 2.5, y = 2.5, dirX = 1, dirY = 0, planeX = 0, planeY = 0.66,
    }, CONFIG)
    love.graphics.setCanvas()
    love.graphics.draw(canvas, 0, 0, 0, 2, 2)
end
```

`themes.lua`, `doors.lua`, `corruption.lua` and `atmosphere.lua` are hard `require`s at
the top of `raycaster.lua` and must come along. `Atmosphere.update(dt)` must be called
each frame or fog and ambient stay frozen at whatever the last preset snap set them to.

## Performance notes

Cost is `O(renderWidth × maxViewDist)` per frame and completely independent of window
size — the canvas is rendered at `renderWidth × renderHeight` and then scaled. Halving
`renderWidth` halves the ray work; the window can stay 4K.

`maxViewDist` comes from the atmosphere preset (14 tiles hostile, 28 safe on the dungeon
preset). It is the other lever, and lowering it is visually coherent because fog hides
what the shortened walk never reached.

Known costs that have not been optimised:

- `renderCorruptedFloor` and `renderFloodedFloor` are per-tile quad loops over the
  visible area, not per-column. With many corrupted tiles they will dominate.
- `hasCeiling` is a linear scan per query.
- Theme switching regenerates every texture synchronously — a visible hitch.
