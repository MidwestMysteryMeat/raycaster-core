# Gap analysis

Known limitations of the renderer and the generator, written down so nobody has to discover
them the hard way. Everything below was read out of the code, not inferred from behaviour.

None of it stops the demo from running — `love . --selftest` passes on all 14 biomes. These
are the things you will hit once you start building on it.

## Generator: declared-but-unused biome fields

Three biome parameters do not do what the table says they do. Each is a small, contained
fix.

**`wallTypes` / `secondaryWall` are never read.** `generateFloor` fills the grid with
`biome.primaryWall` and nothing varies it afterwards, so every wall on a floor renders with
the same texture index — the palette holds five wall colours per theme and generated maps
only ever show one of them. This is the single largest visual win available.

> Fix: after carving, pick `secondaryWall` for the boundary ring of each room, or sample
> `wallTypes` per room, so rooms read as distinct materials. Anything that writes values
> 1–5 into the grid works; the renderer already indexes them.

**`roomCount.min` is never read.** Only `.max` is used, as a cap. Room count is really a
function of how many containers 5 BSP passes produced, so a biome asking for at least 8
rooms may get fewer with no error.

> Fix: after the split loop, if `#rooms < roomCount.min`, run additional passes or
> subdivide the largest remaining containers until the minimum is met.

**`corridorWidth` 2 and 3 are the same width.** `carveCorridor` expands by
`floor(width / 2)` each side, so 1 → 1 tile and both 2 and 3 → 3 tiles. `town`'s "wide
streets" are the same width as `cave`'s passages.

> Fix: derive the span from the requested width directly rather than from a halved,
> floored radius.

## Themes and presets: fewer distinct looks than the biome count suggests

**14 biomes, 7 themes.** Each biome names a theme, and several name the same one:

| Theme | Biomes using it |
|---|---|
| `dungeon` | `dungeon`, `cave`, `crypt`, `mine` |
| `underwater` | `coral_reef`, `kelp_forest`, `volcanic_vent`, `abyssal_trench`, `sunken_ruins` |
| `town`, `desert`, `forest`, `void`, `castle` | one biome each |

Because the theme name also selects the atmosphere preset, biomes sharing a theme share their
palette, fog, ambient light and colour grading as well. The five underwater biomes are
pixel-for-pixel the same material and lighting; only the layout differs. This is the reason
`wallTypes`/`secondaryWall` (above) matters so much — with a single wall index *and* a shared
palette, four of the fourteen biomes are hard to tell apart in a screenshot.

> Fix: give each biome its own theme key, or vary the palette per biome on top of a shared
> base. `Themes.definitions` is a plain table; adding entries costs nothing at runtime.

**Two themes are unreachable from any biome.** `wreck` and `habitat` are fully defined in both
`themes.lua` and `atmosphere.lua` but no biome references them. They are reachable only by
cycling `[T]` in the demo.

**Five atmosphere presets are unreachable entirely.** `deep_ocean`, `surface`, `deep`, `abyss`
and `trench` exist in `atmosphere.lua` with full hostile/safe variants, but have no
counterpart in `themes.lua` and no biome names them — and `[T]` cycles `Themes.getList()`, so
the demo cannot reach them either. That is roughly 170 lines of tuned preset data that nothing
can currently select. Either wire them to biomes (`abyssal_trench` → `trench` and
`sunken_ruins` → `deep_ocean` are the obvious pairings, and would immediately fix the
five-identical-underwater-biomes problem) or delete them.

## Leftovers from the game this came out of

These are inert — they do not affect rendering or generation — but they will confuse anyone
reading the modules as a clean library.

**`player.lua` carries an unreachable swimming/depth model.** `Player.setSwimming` is never
called by anything in this repo, so `player.isSwimming` is permanently `false`. That makes the
`SWIM_SPEED` branch, the `SWIM_BOB_*` bob path, and the whole Space/LCtrl depth-control block
(`player.depthInput`, written but read by nobody) dead in this repo. Roughly 25 lines.

**`player.isInHabitat` is write-only.** `Player.setInHabitat` sets it and nothing ever reads
it. `Player.setSpeedMultiplier` is likewise never called, but `speedMultiplier` *is* read, so
that one is a working extension point rather than a leftover.

**`renderFloodedFloor` is a near-verbatim copy of `renderCorruptedFloor`.** ~60 lines
duplicated, differing only in which module is queried. If the flooding hook is kept, the two
should share one parameterised floor-overlay routine.

**Module headers describe the original game.** `atmosphere.lua` mentions conditions easing
"when the player establishes a base" (that is what `setBaseEstablished`/`[G]` actually is),
`corruption.lua` refers to "the Lich's influence", and `player.lua` describes an "underwater
city builder". The code is generic; only the prose is not.

## Generator: structural limits

**Floors are topologically a line.** `connectRooms` joins room `i` to room `i+1` and stops.
Every room is reachable, but there are no loops, no dead ends and no branching — which
reads as a corridor chain once you have walked a few floors. Adding a handful of extra
corridors between non-consecutive rooms would fix this in a few lines.

**Room count does not scale with grid size.** `maxSplits` is hard-coded to 5, so a 96×96
grid produces the same number of rooms as a 48×48 one, just larger. Deriving `maxSplits`
from grid area would make large maps behave as expected.

**Stairs overwrite room centres unconditionally.** `grid[stairY][stairX] = 12` with no
check on what was there. Harmless now because nothing else claims that tile, but it will
silently eat a feature the moment anything else wants room centres.

**Only the first down staircase per floor is linked.** The linking loop `break`s after the
first `dir == "down"` stair it finds. Fine for the current one-staircase-per-floor
placement; a blocker for any layout with multiple routes down.

**Generation mutates the global RNG.** `math.randomseed(seed)` is a program-wide side
effect. Anything else relying on `math.random` sequencing across a generate call will be
disturbed.

## Renderer: performance

**Floor overlays are per-tile, not per-column.** `renderCorruptedFloor` (and
`renderFloodedFloor`, unused here) loop over visible tiles issuing quads, while the wall
pass is a tight per-column loop. With many corrupted tiles the overlay dominates the frame.

**`hasCeiling` is a linear scan per query.** Fine for the intended single whole-grid
rectangle; quadratic-feeling if anyone registers per-room zones. A tile-indexed boolean
grid would make it constant time.

**Theme switching regenerates every texture synchronously.** Six texture sets, each a
64×64 per-pixel Lua loop, on the calling frame. Visible hitch. Caching generated sets per
theme name would make `[T]` instant.

## Renderer: missing features

**No sprite renderer.** `render` returns the z-buffer that billboard sprites need, but
nothing here consumes it. Billboard rendering is left to the caller: project the sprite,
then draw each of its columns only where its distance beats the z-buffer entry.

**No floor or ceiling texturing.** Floors and ceilings are flat gradients from a
pre-rendered canvas, not perspective-correct textured surfaces. Real floorcasting is the
next step up in renderer fidelity and the largest single change available.

**No variable wall height, no thin walls, no windows.** Standard DDA limitation: one wall
per cell, full height, aligned to the grid. Doors are the sole exception, handled by a
separate ray-versus-segment test.

**Pitch is a horizon shift, not a rotation.** Looking up and down slides the horizon line
in pixels, which is the correct cheap trick for this renderer but shears at extreme
angles. `player.lua` caps pitch at ±1.2 rad for exactly that reason.

## Testing

**`love . --selftest` is the only automated coverage** and it is a smoke test. It asserts
that each biome generates a grid with rooms, a walkable spawn and the requested floor
count, that a frame renders with a populated z-buffer, and that every key binding runs
without erroring. It does not check that floors are fully connected, that doors sit on
legal thresholds, that stair pairs actually link, or that anything looks right.

The gaps worth closing first, in order of value per effort:

1. A flood-fill connectivity assertion per generated floor — catches the whole class of
   "unreachable room" bugs the corridor pass could introduce.
2. A stair round-trip assertion — descend and ascend every floor, confirm you land back
   where you started.
3. A door-placement assertion — every tile marked `10` is adjacent to exactly one room
   boundary.

All three are pure logic checks on `map:getData()` and need no rendering, so they could
also run headless under plain Lua if `worldgen.lua` were separated from its `Doors`
dependency.

**There is no headless test path.** `worldgen.lua` requires `doors.lua`, which is pure Lua
and safe, but `raycaster.lua` needs a live LÖVE graphics context. Generator-only tests
could run under standalone Lua today; renderer tests cannot.

## Fixed during extraction

For the record, three things were repaired when these modules were pulled out of the game
they came from:

1. **First-person pitch was discarded.** `Camera.update` set `camState.horizonShift = 0`,
   overwriting the value `Player.update` had just computed from mouse pitch and view bob.
   Vertical look had no effect on the render.
2. **Doors were not registered past floor 1.** `WorldGen.generate` registers floor 1's
   doors only; the game's stair handler never repeated it, so every door on floors 2+ was
   invisible to the raycaster and non-solid to collision. `main.lua` now re-syncs on floor
   change.
3. **No automated coverage existed.** The self test is new.
