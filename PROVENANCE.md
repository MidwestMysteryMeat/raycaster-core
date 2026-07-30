# Provenance

This file records where the code in this repository came from. It is not a legal
document; it exists so that anyone building on this knows exactly what is and is not
covered by the [MIT license](LICENSE).

## Summary

| File | Origin |
|---|---|
| `raycaster.lua` | **Implements a well-known algorithm, built with reference to third-party sources. See caveat below.** |
| `worldgen.lua` | Written for this project |
| `atmosphere.lua` | Written for this project |
| `themes.lua` | Written for this project |
| `doors.lua` | Written for this project |
| `corruption.lua` | Written for this project |
| `player.lua` | Written for this project |
| `camera.lua` | Written for this project |
| `main.lua` | Written for this project (demo harness, not library code) |

## The caveat on `raycaster.lua`

`raycaster.lua` implements **DDA raycasting** — the technique used by Wolfenstein 3D,
most widely documented in Lode Vandevenne's raycasting tutorial. It was written with
reference to that body of material and to existing open-source Lua/LÖVE raycaster
implementations and tutorials.

**The specific upstream sources consulted were not recorded at the time of writing.**
That is a real gap, and stating it plainly is more useful than a confident claim of
originality would be.

### What a code comparison shows (added after review)

The wall loop was compared against the canonical listing in Lode Vandevenne's tutorial.
The correspondence is close enough to name that tutorial as the most likely reference:

- The identifier set is the tutorial's, in full: `cameraX`, `rayDirX/Y`, `mapX/Y`,
  `sideDistX/Y`, `deltaDistX/Y`, `stepX/Y`, `side`, `hit`, `perpWallDist`, `lineHeight`,
  `drawStart`, `drawEnd`, `wallX`, `texX`.
- `deltaDistX = (rayDirX == 0) and 1e30 or math.abs(1 / rayDirX)` matches the tutorial's
  `(rayDirX == 0) ? 1e30 : std::abs(1 / rayDirX)`. **`1e30` is the notable one.** The
  algorithm needs only "some very large number"; `math.huge`, `1e9` or a guard clause
  would all serve. `1e30` is an arbitrary choice that happens to be the tutorial's, and it
  appears nowhere else in this repository.
- `sideDistX = (posX - mapX) * deltaDistX`, the `perpWallDist = sideDist - deltaDist`
  form, and the `texX` mirroring conditions all match line for line. The mirroring is the
  one place this code diverges stylistically — the tutorial's two separate `if`s are
  consolidated into a single `or` expression here.

Set against that: most of those names *are* the algorithm's conventional vocabulary, used
by a large number of independent ports and derivative tutorials, so shared naming alone is
weak evidence. There is also no sign of mechanical transcription elsewhere — no comments
carried over, no tutorial-style prose, no non-English text, no naming or dead code
inconsistent with the rest of the repository. The resemblance is confined to the ~150-line
wall loop.

**The tutorial page itself carries "Copyright (c) 2004-2020 by Lode Vandevenne. All rights
reserved." and no permission-to-use statement for its code.** Note also that the code may
have reached this project through an intermediate port rather than the tutorial directly,
and many of those ports are themselves permissively licensed — so identifying the actual
path matters and is not yet done.

This is a description of what the code looks like, not a legal opinion, and nothing here
should be read as one. If certainty matters for your use, get advice from someone
qualified to give it.

Two things follow:

1. **The algorithm is not the concern.** DDA raycasting is decades old, freely and
   widely described, and not itself subject to copyright. Implementing it is not
   copying anyone.
2. **Specific code expression could be.** Where variable naming, structure, or
   particular expressions were carried over from a reference implementation, that
   expression may still belong to its original author under its original license.

## What the MIT license does and does not cover

The MIT license in this repository is granted by the copyright holder over the
copyright holder's own contribution. **It cannot grant rights over third-party code,**
and nothing in it should be read as a warranty that no third-party code is present —
the license text itself disclaims all warranties.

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

Do your own provenance review of `raycaster.lua` before you do. The file is ~910 lines
and the DDA wall loop is the only section where this question arises; everything around
it (texture generation, theming, atmosphere blending, door intersection, corruption
tinting) is original.

If you would rather not carry the uncertainty, the wall loop is roughly 150 lines and is
straightforward to rewrite from the published algorithm description. `docs/RAYCASTER.md`
documents it in enough detail to do that without reading the existing code.

## If you recognise your work here

Please open an issue. It will be credited properly, relicensed to match, or replaced —
whichever you prefer. That is a genuine offer, not boilerplate.
