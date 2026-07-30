# Provenance

This file records where the code in this repository came from. It is not a legal
document; it exists so that anyone building on this knows exactly what is and is not
covered by the [MIT license](LICENSE).

## Summary

| File | Origin |
|---|---|
| `raycaster.lua` | Written for this project, **except** the DDA wall loop, which is derived from BSD-2-Clause licensed code. See below. |
| `worldgen.lua` | Written for this project |
| `atmosphere.lua` | Written for this project |
| `themes.lua` | Written for this project |
| `doors.lua` | Written for this project |
| `corruption.lua` | Written for this project |
| `player.lua` | Written for this project |
| `camera.lua` | Written for this project |
| `main.lua` | Written for this project (demo harness, not library code) |

## The DDA wall loop in `raycaster.lua` — resolved

An earlier revision of this file flagged the wall loop in `Raycaster.render()` as
having an unrecorded upstream source, and warned that the most likely reference —
Lode Vandevenne's raycasting tutorial — carried no permission-to-use statement.
**That warning was wrong on the licence question, and this section replaces it.**

### The source

The loop is derived from
[`raycaster_textured.cpp`](https://lodev.org/cgtutor/files/raycaster_textured.cpp),
the reference implementation Lode Vandevenne publishes alongside the
[raycasting tutorial](https://lodev.org/cgtutor/raycasting.html). The tutorial page
links that file directly, and says of it: *"The code of the untextured and textured
raycasters is given in this document completely, but it's quite long, you can also
download the code instead."* The inline listing and the downloadable file are the
same code.

The correspondence is not in doubt:

- The identifier set is that file's, in full: `cameraX`, `rayDirX/Y`, `mapX/Y`,
  `sideDistX/Y`, `deltaDistX/Y`, `stepX/Y`, `side`, `hit`, `perpWallDist`,
  `lineHeight`, `drawStart`, `drawEnd`, `wallX`, `texX`.
- `deltaDistX = (rayDirX == 0) and 1e30 or math.abs(1 / rayDirX)` is a transcription
  of `double deltaDistX = (rayDirX == 0) ? 1e30 : std::abs(1 / rayDirX);`. The
  algorithm needs only "some very large number" — `math.huge` or a guard clause would
  serve — so the specific constant `1e30` is an arbitrary choice, it is that file's
  choice, and it appears nowhere else in this repository. It is the single most
  load-bearing piece of evidence.
- `sideDistX = (posX - mapX) * deltaDistX`, the `perpWallDist = sideDist - deltaDist`
  shortcut, the `wallX` derivation, and the `texX` mirroring conditions all match line
  for line. Two divergences: the mirroring's two separate `if`s are consolidated into
  one `or` expression here, and the upstream `pitch` is this project's `horizonShift`.

### The licence

`raycaster_textured.cpp` opens with a **2-clause BSD licence** granted by Vandevenne:

> Copyright (c) 2004-2019, Lode Vandevenne
>
> All rights reserved.
>
> Redistribution and use in source and binary forms, with or without modification, are
> permitted provided that the following conditions are met:
>
> * Redistributions of source code must retain the above copyright notice, this list of
>   conditions and the following disclaimer.
> * Redistributions in binary form must reproduce the above copyright notice, this list
>   of conditions and the following disclaimer in the documentation and/or other
>   materials provided with the distribution.

(The full text, including the warranty disclaimer, is reproduced in
[`NOTICE`](NOTICE).) The companion `raycaster_flat.cpp` carries the same licence,
dated 2004-2021.

The "All rights reserved" line that prompted the earlier warning is standard BSD
notice boilerplate sitting *inside* the grant, and the tutorial page's footer carries
the same phrase. It does not withdraw the permissions the next paragraph gives.

**BSD-2-Clause is permissive and compatible with redistributing the result under
MIT.** The one obligation it imposes is retaining the copyright notice, the conditions
and the disclaimer — which is what `NOTICE` and the comment above the loop in
`raycaster.lua` now do. No rewrite is required, and none was performed.

### What was checked, and what remains unknown

Because a chain through an intermediate Lua/LÖVE port was plausible, several were
examined for a closer match than the C++ original. None was a better fit:

| Candidate | Licence | Match |
|---|---|---|
| [Nikaoto/raycast-love2d](https://github.com/Nikaoto/raycast-love2d) | none | `deltaDist`/`sideDist` vocabulary present, but **no `1e30`** — divides unguarded |
| [agilul/raycaster-maze-love2d](https://github.com/agilul/raycaster-maze-love2d) | MIT | no `1e30`, no `deltaDist`; uses `math.huge` and a different formulation |
| [pratik2709/RayCasting-Engine](https://github.com/pratik2709/RayCasting-Engine) | MIT | no `1e30`, no `deltaDist`/`sideDist` |
| [ramirezmike/Raycaster-in-Love2D](https://github.com/ramirezmike/Raycaster-in-Love2D) | none | pre-dates the `1e30` revision of the tutorial |
| [FuZzledd/Love2D-Raycasting-Engine](https://github.com/FuZzledd/Love2D-Raycasting-Engine) | none | uses the older `sqrt(1 + (rayDirY/rayDirX)^2)` form |

`1e30` is specific to Vandevenne's own C++ files among the implementations examined,
so the most defensible reading is that the loop traces to those files rather than to
any of these ports. Whether it arrived directly or via some other intermediary was not
recorded at the time of writing and still isn't known — but it no longer matters for
licensing: the licence at the head of that chain is BSD-2-Clause, every port examined
is either permissive or a derivative of the same BSD-licensed original, and the
attribution now in the repository satisfies the only condition BSD-2-Clause imposes.

This section describes code and reproduces a published licence. It is not legal
advice and nothing here should be read as such. If certainty matters for your use, get
advice from someone qualified to give it.

Two things still worth keeping straight:

1. **The algorithm is not the concern.** DDA grid traversal is decades old — see
   Amanatides & Woo, *A Fast Voxel Traversal Algorithm for Ray Tracing* (1987) — and
   is freely and widely described. Implementing it is not copying anyone.
2. **Specific code expression can be**, which is why the attribution above exists
   rather than a bare claim of originality.

## What the MIT license does and does not cover

The MIT license in this repository is granted by the copyright holder over the
copyright holder's own contribution. **It cannot grant rights over third-party code.**
The one identified third-party portion is the DDA wall loop, and it reaches you under
BSD-2-Clause as recorded in `NOTICE`. Both licences are permissive; in practice the
combined obligation on a redistributor is to keep `LICENSE` and `NOTICE` intact.

## If you found this code somewhere else under a different licence

The same modules also exist on the `raycaster-core` **branch** of
[Thresher's Hope](https://github.com/MidwestMysteryMeat/ThreshersHope), the game they were
extracted from. That repository is under a proprietary "Ephemeral" licence, which does not
permit commercial use or modification — the opposite of what the MIT licence here grants.

**This repository is the intended distribution, and the MIT licence here is the one that
applies to it.** The branch is extraction scaffolding that was not cleaned up. If you are
relying on the MIT grant, take the code from this repository so that the licence covering
your copy is unambiguous.

## If you are shipping this commercially

Ship `NOTICE` alongside `LICENSE`. That is the whole of it — BSD-2-Clause has no
copyleft, no advertising clause, and no restriction on commercial use. Everything in
`raycaster.lua` other than the wall loop (procedural texture generation, theming,
atmosphere blending, door and stairs intersection, corruption tinting, flooded-floor
and ceiling passes, z-buffer construction) is this project's own work under MIT.

## If you recognise your work here

Please open an issue. It will be credited properly, relicensed to match, or replaced —
whichever you prefer. That is a genuine offer, not boilerplate.
