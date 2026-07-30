# Procedural world generation

`worldgen.lua` builds multi-floor tile dungeons with BSP room layout, L-shaped corridors,
doors at room thresholds and linked staircases. Output is a table that satisfies the
interface `raycaster.lua` expects, so a generated map can be handed straight to the
renderer.

## Public API

```lua
local WorldGen = require("worldgen")

local map = WorldGen.generate("dungeon", {
    width  = 48,        -- grid width in tiles      (default 48)
    height = 48,        -- grid height in tiles     (default 48)
    floors = 3,         -- number of floors         (default 3)
    seed   = 12345,     -- generation seed          (default os.time())
})

-- One biome per floor instead of one biome throughout:
local map = WorldGen.generateMultiBiome({"town", "dungeon", "crypt"}, { width = 64 })
```

Both return a map object with these methods:

| Method | Returns |
|---|---|
| `map:getData()` | The current floor's `{ name, data, rooms, stairs, doors }` |
| `map:getTile(x, y)` | Tile value; out-of-bounds returns the biome's `primaryWall` |
| `map:setTile(x, y, v)` | Writes a tile (used for destructible walls) |
| `map:getWidth()` / `getHeight()` | Grid dimensions |
| `map:isWalkable(x, y)` | Floor, stairs, or an open door |
| `map:getStairsAt(x, y)` | The stair record on that tile, or `nil` |
| `map:changeFloor(n, x, y)` | Switches the active floor; returns the passed position or `nil, nil` |
| `map:getFloorName()` | Themed floor name, e.g. `"Deep Vault"` |
| `map:getFloorCount()` | Number of floors |

Plus the fields `map.theme` (the visual theme this biome wants), `map.biome`,
`map.spawnX` / `map.spawnY` (centre of floor 1's first room) and `map.currentFloor`.

`generate` also calls `Doors.init()` and registers floor 1's doors with the `Doors`
module. **It does not do this for floors 2+** — that is the caller's job on every floor
change. See `syncDoorsForCurrentFloor` in `main.lua`; skip it and doors on deeper floors
are invisible to the raycaster and non-solid to collision.

## Tile values

| Value | Meaning |
|---:|---|
| `0` | Open floor |
| `1`–`5` | Solid wall; the index selects one of the theme's five wall colours |
| `10` | Door (geometry owned by `doors.lua`) |
| `11` | Stairs up |
| `12` | Stairs down |

## The algorithm

Per floor, in order:

1. **Fill.** Every cell is set to `biome.primaryWall`.
2. **BSP split.** Start with one container inset 2 tiles from the grid edge. Up to **5**
   split passes; each pass splits every container that is at least
   `2 × (roomMinSize + 3)` along one axis, direction chosen at random but forced to the
   axis that fits when only one does. The split point is randomised inside the legal
   range so containers are uneven. Splitting stops early once the container count reaches
   `roomCount.max`.
3. **Rooms.** One room per container, sized `clamp(container - 2, roomMinSize,
   roomMaxSize)` and placed at a random offset inside its container. Containers beyond
   `roomCount.max` are dropped.
4. **Carve.** Room interiors are set to `0`, leaving a one-tile wall border. Rooms are
   stored with `x1,y1,x2,y2` and a precomputed `centerX,centerY`.
5. **Corridors.** Consecutive rooms in container order are joined `1→2→3→…→n` by an
   L-shaped corridor between centres, with the horizontal-first or vertical-first order
   picked at random per pair.
6. **Doors.** `placeDoors` scans for corridor tiles adjacent to a room boundary and marks
   the threshold `10`, recording a `{x, y, dir}` entry. Doors go at room entrances only,
   never mid-corridor.
7. **Stairs.** A down staircase (`12`) at the last room's centre on every floor but the
   deepest; an up staircase (`11`) at the first room's centre on every floor but the
   first. Both overwrite whatever was on that tile.
8. **Name.** `getFloorName` picks from a per-biome list of five themed names, so floor 3
   of `crypt` is `"Catacombs"` and floor 3 of `coral_reef` is `"Reef Plateau"`.

Floors are then linked: each floor's down staircase gets the `targetX/targetY` of the
next floor's up staircase and vice versa. `targetFloor` is set at placement time.

### Connectivity

The corridor pass chains rooms in a single path, which guarantees every room is
reachable but produces no loops — a generated floor is topologically a line, not a graph.
Rooms that happen to sit adjacent may share a wall opening by coincidence, not by design.
If you want loops, add extra `carveCorridor` calls between non-consecutive rooms.

### Seeding

`generate` calls `math.randomseed(seed)` — the **global** Lua RNG. The same seed and the
same `width/height/floors` always produce the same dungeon, which is what the self test
relies on. Two consequences:

- Generation perturbs global RNG state for the rest of your program.
- Anything that consumes `math.random` right after generation also becomes deterministic.
  `Raycaster.init` does exactly that, so wall texture noise is reproducible per seed too.

## Biomes

`WorldGen.BIOMES` holds 14 entries. `theme` names the palette in `themes.lua`, which
doubles as the atmosphere preset key in `atmosphere.lua`.

| Biome | Theme | Rooms (max) | Room size | Corridor | Ceiling |
|---|---|---:|---|---:|:-:|
| `dungeon` | dungeon | 8 | 4–9 | 1 | ✓ |
| `cave` | dungeon | 6 | 5–12 | 2 | — |
| `crypt` | dungeon | 10 | 3–7 | 1 | ✓ |
| `mine` | dungeon | 12 | 3–6 | 1 | ✓ |
| `town` | town | 9 | 4–8 | 3 * | — |
| `desert_ruins` | desert | 7 | 5–10 | 2 | — |
| `forest` | forest | 6 | 4–8 | 2 | — |
| `void_sanctum` | void | 5 | 6–10 | 2 | ✓ |
| `castle` | castle | 7 | 5–12 | 2 | ✓ |
| `coral_reef` | underwater | 9 | 5–11 | 2 | — |
| `kelp_forest` | underwater | 10 | 4–8 | 1 | — |
| `volcanic_vent` | underwater | 7 | 3–7 | 1 | ✓ |
| `abyssal_trench` | underwater | 5 | 4–9 | 1 | ✓ |
| `sunken_ruins` | underwater | 8 | 5–10 | 2 | ✓ |

\* Declared 3, carves the same 3 tiles as width 2 — see below.

The `hasCeiling` column is not consumed by the generator — it is advice for the caller,
which turns it into `Raycaster.addCeilingZone` calls. `main.lua` registers the whole grid
when it is set and nothing when it is not, which is what makes indoor biomes feel enclosed
and outdoor ones show sky above the walls.

### Adding a biome

Add an entry to `WorldGen.BIOMES` and a five-name list to `getFloorName`. `theme` must
name an existing entry in `Themes.definitions`; if it does not, the raycaster falls back
to `dungeon`. No other file needs touching — add the id to `BIOME_ORDER` in `main.lua` to
get it into the `[B]` cycle and the self test.

### Fields that are declared but never read

Two biome fields look meaningful and are not:

- **`wallTypes` and `secondaryWall` are unused.** The fill pass writes `primaryWall`
  everywhere and nothing ever varies it, so every wall on a generated floor uses the same
  texture index. Within-biome wall variety exists in the data and not in the output.
- **`roomCount.min` is unused.** Only `.max` is read, as a cap on container and room
  count. The actual room count is whatever the 5 BSP passes produced, so a floor can come
  out well under `min` — `void_sanctum` (min 3, max 5) regularly yields 5 rooms while
  `mine` (min 8, max 12) yields 12, but neither bound is enforced.

And one value that is read but quantised:

- **`corridorWidth` 2 and 3 carve identically.** `carveCorridor` expands the centre line
  by `floor(width / 2)` in each direction, so width 1 gives a 1-tile corridor and both
  width 2 and width 3 give 3 tiles. `town` is declared as 3-wide streets and is in fact
  the same width as `cave`'s 2. Widths 4–5 would give 5 tiles, and so on.

All three are cheap to fix; see [`GAP_ANALYSIS.md`](GAP_ANALYSIS.md).

## Sizing and cost

Generation is fast enough to be unnoticeable — 0.2–1.3 ms for a 48×48×3 dungeon across
all 14 biomes, measured by the self test. It is a single pass over the grid plus a
bounded recursion, so cost scales with `width × height × floors`.

The 5-pass split cap means a larger grid gives you **bigger** rooms, not more of them.
For more rooms, raise `maxSplits` in `generateRoomsBSP` along with `roomCount.max`.

```lua
WorldGen.generate("crypt",  { width = 32, height = 32, floors = 5 })  -- tight, deep
WorldGen.generate("cave",   { width = 64, height = 64, floors = 2 })  -- few, huge
WorldGen.generate("castle", { width = 96, height = 96, floors = 4 })  -- large halls
```

## Reference output

All at seed `12345`, 48×48, 3 floors, floor 1, taken from the self test:

| | |
|---|---|
| ![dungeon](media/dungeon.png) `dungeon` — 8 rooms, corridor width 1, ceiling on | ![town](media/town.png) `town` — 9 rooms, corridor width 3, open sky |
| ![desert_ruins](media/desert_ruins.png) `desert_ruins` — 7 rooms, width 2 | ![coral_reef](media/coral_reef.png) `coral_reef` — 9 rooms, width 2 |

The minimap in the top-left of each shot is the generated floor: dark grey is wall, light
grey is floor, orange is a door, green is stairs up, red is stairs down.

Run `love . --selftest` to regenerate all 14.
