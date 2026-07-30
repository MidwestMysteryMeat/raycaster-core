# raycaster-core


<!-- wip-contact-banner -->
> **Work in progress.** This is an active side project alongside my main game development, so progress is intermittent — expect bugs, missing features, and rough edges.
>
> Bug reports, feedback, or contributions are welcome via GitHub issues/PRs, or email **midwestmysterymeatstudios@gmail.com**. If you'd like to support the work, tips are appreciated but never expected.

**A from-scratch DDA software raycaster and a BSP dungeon generator for LÖVE, in ~4,200 lines of Lua. No 3D engine, no image assets, no dependencies.**

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

![Town biome](docs/media/town.png)

Drop-in first-person rendering for a 2D tile grid, plus a generator to make the grids. It renders textured walls, sky and floor gradients, ceilings, swinging doors, staircases, distance fog and per-environment colour grading — all with `love.graphics` calls against a canvas, no shaders and no external files.

Everything in the repo is Lua and Markdown. Every texture is generated procedurally at runtime from a colour palette, so there is no art pipeline and nothing to attribute downstream.

## Modules

| Module | Lines | What it does |
|---|---:|---|
| `raycaster.lua` | ~910 | DDA raycaster: walls, textures, sky/floor, ceilings, doors, stairs, fog |
| `worldgen.lua` | ~780 | BSP dungeon generator: rooms, corridors, doors, stairs, 14 biomes, seeded |
| `atmosphere.lua` | ~860 | Fog/ambient/view-distance/vignette/colour-grading presets, blended per environment |
| `themes.lua` | ~280 | Palette sets — wall colours, sky gradient, floor gradient, fog, door colour |
| `doors.lua` | ~266 | Swinging doors with ray-line intersection, so half-open doors render at an angle |
| `corruption.lua` | ~190 | Spreading environmental tint, sampled by the renderer per tile |
| `player.lua` | ~215 | Movement, mouse look, pitch, wall collision |
| `camera.lua` | ~120 | First/third-person view state fed to the raycaster |
| `main.lua` | ~530 | Demo harness + self test. **Not part of the library** — delete it. |

The renderer needs `themes`, `doors`, `corruption` and `atmosphere` (hard `require`s). `worldgen` needs `doors`. `player` and `camera` are conveniences — the renderer takes a plain table of position/direction vectors, so anything that can fill six numbers can drive it.

## Try it

Requires [LÖVE 11.4](https://love2d.org/).

```sh
love .              # from this directory
lovec .             # console build on Windows, prints the boot log
love . --selftest   # generate all 14 biomes, render each, screenshot each, exit
```

| Key | Action |
|---|---|
| `WASD` / arrows | Move and strafe |
| Mouse | Look (yaw + pitch) |
| `E` | Open/close the door you are facing |
| `B` | Next biome (regenerates) |
| `P` | Reseed the current biome |
| `T` / `Y` | Cycle visual theme / return to the biome's own theme |
| `G` | Toggle atmosphere between the `safe` (lit) and `hostile` (dark) preset variants |
| `V` | First/third person · mouse wheel zooms in third person |
| `X` / `C` | Drop a corruption source at your feet / clear all |
| `M` `F` `H` | Toggle minimap, FPS, help line |
| `F5` | Screenshot to the LÖVE save directory |
| `ESC` | Quit |

Walk onto a green (up) or red (down) staircase tile on the minimap to change floor.

## Minimum integration

The renderer does not care where the grid came from. Any table with a `getTile(x, y)` method works:

```lua
local Raycaster = require("raycaster")

local CONFIG = { renderWidth = 640, renderHeight = 400 }
local canvas = love.graphics.newCanvas(CONFIG.renderWidth, CONFIG.renderHeight)
canvas:setFilter("nearest", "nearest")

local grid = { {1,1,1,1}, {1,0,0,1}, {1,0,0,1}, {1,1,1,1} }
local map = { getTile = function(_, x, y) return (grid[y] and grid[y][x]) or 1 end }

require("corruption").init()
require("atmosphere").init("dungeon")
require("doors").init()
Raycaster.init(CONFIG, map, "dungeon")

function love.update(dt)
    require("atmosphere").update(dt)   -- or fog and ambient stay frozen
end

function love.draw()
    love.graphics.setCanvas(canvas)
    love.graphics.clear()
    Raycaster.render({
        x = 2.5, y = 2.5, dirX = 1, dirY = 0, planeX = 0, planeY = 0.66,
    }, CONFIG)
    love.graphics.setCanvas()
    love.graphics.draw(canvas, 0, 0, 0, 2, 2)   -- scale the low-res canvas up
end
```

Or let the generator build the grid:

```lua
local map = require("worldgen").generate("crypt", {
    width = 48, height = 48, floors = 3, seed = 12345,
})
Raycaster.init(CONFIG, map, map.theme)
```

`render` returns a z-buffer — the wall distance for each screen column, keyed `0 .. renderWidth-1`. That is the hook for billboard sprites: draw a sprite column only where its distance beats the z-buffer entry. There is no sprite renderer here.

## Documentation

- **[`docs/RAYCASTER.md`](docs/RAYCASTER.md)** — the render pipeline, tile encoding, the DDA walk, exact shading order, and the full embedding guide.
- **[`docs/WORLDGEN.md`](docs/WORLDGEN.md)** — the BSP algorithm step by step, the biome table, seeding behaviour, and the map API.
- **[`docs/GAP_ANALYSIS.md`](docs/GAP_ANALYSIS.md)** — honest limitations, including three biome fields that don't do what their names suggest.

Read `GAP_ANALYSIS.md` before building on this. It is a working renderer, not a polished library, and it says so specifically.

## Self test

`love . --selftest` is the only automated coverage, in two phases.

**Biomes.** All 14 at seed `12345`, one per frame. Each asserts the generator produced a grid, carved at least one room, placed a walkable spawn point and the requested floor count — then renders a frame and checks the z-buffer came back populated. Each frame is captured to `shots/<biome>.png` in the LÖVE save directory.

**Key bindings.** Every binding is fired once through `love.keypressed` and checked for errors.

The run exits non-zero if anything failed.

```
selftest: generating 14 biomes at seed 12345
  ok   dungeon           8 rooms    0.4 ms
  ok   cave              6 rooms    0.4 ms
  ...
  ok   sunken_ruins      8 rooms    0.3 ms
selftest: exercising 16 key bindings
  ok   key [e]
  ...
SELFTEST PASSED — 14 biomes generated and rendered, 16 key bindings exercised
```

The screenshots in this README come out of that run, so the docs cannot drift from what the code actually renders.

## Sample output

Same seed (`12345`), same 48×48×3 generator call, four different biomes:

| | |
|---|---|
| ![Dungeon](docs/media/dungeon.png) **`dungeon`** — indoor, ceiling on, narrow corridors | ![Desert ruins](docs/media/desert_ruins.png) **`desert_ruins`** — outdoor, sky gradient, wide corridors |
| ![Coral reef](docs/media/coral_reef.png) **`coral_reef`** — underwater palette, heavy fog | ![Town](docs/media/town.png) **`town`** — wide streets between building blocks |

All four shots are taken in the lit (`safe`) atmosphere variant, which is the demo default — `G` switches to `hostile`, which is darker. `void_sanctum` renders near-black even lit, because the `void` preset sits at ambient `0.30` in its safe variant and `0.10` in its hostile one; that is deliberate.

Note that the 14 biomes share 7 themes between them: the four dungeon-family biomes (`dungeon`, `cave`, `crypt`, `mine`) all use the `dungeon` palette, and all five underwater biomes use `underwater`. They differ in layout — room sizing, corridor width, ceilings — but not in colour. See [`docs/GAP_ANALYSIS.md`](docs/GAP_ANALYSIS.md).

## Origin

Extracted from [Thresher's Hope](https://github.com/MidwestMysteryMeat/ThreshersHope), an underwater survival game, where these modules sit under mining, crafting, flooding, power, tech trees, crew and enemies. None of that came along. What's here is the reusable half, with three fixes made during the extraction:

- **First-person pitch was discarded.** `camera.lua` zeroed the `horizonShift` that `player.lua` had just computed from mouse pitch and view bob, so vertical look did nothing.
- **Doors were not registered past floor 1.** `WorldGen.generate` registers only floor 1's doors with the `Doors` module; the caller must repeat it on every floor change or deeper floors have doors that are invisible to the raycaster and non-solid to collision. `main.lua` shows the two-line fix.
- **The self test.** There was no automated coverage before.

## Provenance and third-party code

**Read [`PROVENANCE.md`](PROVENANCE.md) before redistributing.** The short version:

The DDA wall loop in `raycaster.lua` is derived from [`raycaster_textured.cpp`](https://lodev.org/cgtutor/files/raycaster_textured.cpp), the reference implementation published with Lode Vandevenne's [raycasting tutorial](https://lodev.org/cgtutor/raycasting.html). **That file is licensed BSD-2-Clause by its author** — permissive, no copyleft, no restriction on commercial use. Its copyright notice and licence text are reproduced in [`NOTICE`](NOTICE), and the loop itself carries an attribution comment.

So: redistribute `NOTICE` alongside `LICENSE` and you have met every obligation. Nothing needs rewriting. An earlier revision of `PROVENANCE.md` warned that this code might be an unlicensed derivative of an all-rights-reserved tutorial page; that warning was mistaken — the tutorial's own source files carry the BSD grant — and `PROVENANCE.md` now records the resolved chain, including the Lua/LÖVE ports that were checked and ruled out as intermediaries.

Everything else — `worldgen.lua`, `atmosphere.lua`, `themes.lua`, `doors.lua`, `corruption.lua`, `player.lua`, `camera.lua` — was written for this project.

If you recognise your work in here, open an issue and it will be credited or replaced.

## Contributing

Issues and PRs welcome, particularly on anything in [`docs/GAP_ANALYSIS.md`](docs/GAP_ANALYSIS.md). The highest-value item is wiring up `wallTypes`/`secondaryWall` in the generator — they're declared per biome and never read, so every wall on a generated floor currently uses a single texture index out of the five available.

Developed with AI assistance (Claude Code for implementation, Codex for review). Design direction is the author's.

## License

Licensed under the **[Apache License 2.0](LICENSE)** — free to use, modify, fork and build on, commercially or not.

**Credit is required.** Apache-2.0 §4(c)–(d) obliges you to keep the copyright notice and to reproduce [`NOTICE`](NOTICE) in anything you distribute, including binaries and hosted builds. Credit it as `raycaster-core by MysteryMeat` (https://github.com/MidwestMysteryMeat/raycaster-core) in your credits screen, About box, or docs. The project name and the MysteryMeat name are not licensed for endorsement or promotion (§6).

The DDA wall loop additionally carries **BSD-2-Clause** from its upstream — see [`NOTICE`](NOTICE) and [`PROVENANCE.md`](PROVENANCE.md). Both licenses are permissive and compatible; keep both files with redistributions and satisfy both attribution requirements.

Previously MIT; relicensed to Apache-2.0 on 2026-07-30. Snapshots released under MIT stay MIT.
