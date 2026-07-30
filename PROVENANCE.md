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
