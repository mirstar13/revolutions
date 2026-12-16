# Living Velin · M2.7B

> The original M2.7B figure tests measure rendering. [Living physical inhabitants](INHABITANTS.md) documents v5 material batches, physical actors and separate campaign measurements.

[Walk through the district](media/population/walk.mp4) · [Windows launch](../README.md#windows-launch) · [Test and capture](TESTING.md#population-review) · [Blender source and licensing](../asset_sources/characters/population/README.md)

From [95fa860](https://github.com/mirstar13/revolutions/commit/95fa860728655a9fd982198c60935b2629892f88) on living-velin-foundation. This is a review build of the ordinary district. The roster remains 100 people, including Mira Venn and Neri Vale. The existing public street selection still caps at 16. The same presentations follow those people onto quarter paths on their scheduled days. Civic Hall shows the current steward beside the terminal when that person is neither the player nor an active street walker. Vera Branik (33) steps aside when Mira accepts the office.

## Street walk

| Original presentations | Fitted presentations |
|---|---|
| ![Workshop before](media/population/before.png) | ![Workshop now](media/population/workshop.png) |
| **Mira in third person** | **Mira looking down** |
| ![Street](media/population/third.png) | ![Body](media/population/first.png) |
| **Neri at her post before reload** | **After SQLite reload** |
| ![Neri](media/population/neri.png) | ![Reloaded](media/population/reload.png) |

[Clinic approach](media/population/clinic.png) · [Vera at Civic Hall](media/population/plaza.png). The recording drives actual movement input at 30 fixed frames per second, turns the pawn and switches viewpoints. The last shots use a stationary camera at the clinic for the save comparison. The silent movie contains 236 frames at 1280 × 800. Recording took 28 seconds here. The workshop baseline uses the original frontend with this capture script, current native bridge and matched ambient and shadow settings. Camera mounting and lane spacing differ slightly. The player was never switched to Ren.

## Neutral fittings

| Former Mira, Neri, Ivo and Ada | Same four identities and scale reference |
|---|---|
| ![Previous](media/population/legacy.png) | ![New](media/population/row0.png) |

![Oren Hale, Lev Orra, Elin Branik and Rami Branik](media/population/row1.png)

Left to right in the second row, Oren Hale shares Ivo’s canvas bib, Lev Orra wears Mira’s dock jacket, and Elin Branik and Rami Branik share the exposed knit cut. The first row pairs Neri’s clinic smock with Ada Kest’s sage version. Oren and Lev also show the limits of a repeated face.

| Mira | Neri | Ivo |
|---|---|---|
| ![Freckles](media/population/face0.png) | ![Knot](media/population/face1.png) | ![Older worker](media/population/face2.png) |

[Ada](media/population/face3.png) · [Oren](media/population/face4.png). Ivo’s age treatment, the builds and colouring are art assignments. The scenario supplies occupation and identity. No demographic facts were added to simulation.

## Identity and assembly

[World::appearance](../crates/sim-core/src/appearance.rs) hashes a fixed Velin 3 recipe namespace, the saved little-endian seed and PersonId, and resolves workwear from the embedded starting employment. The authored fittings for IDs 1, 7 and 4 override generated choices. The first draft overused Ivo’s silver beard. The integration commit diversified that draft before the first playable release. The final seed-42 projection over all 100 IDs hashes to `a0b369c08d6a7dbe536cb8c6599a5cc0702e9052e9dea47dfee5788f5bf5f9e5`. Preserve this dispatch for v3. Pre-manifest campaigns retain the legacy models. No new strategic version, serialized mesh data or replay inputs are required.

SimBridge projects only the controlled person, visible residents, public steward and companion. CampaignSession retains the bridge. Loading another campaign can refit the pawn and recreate the affected presentations. [Wardrobe](../frontends/godot/wardrobe.gd) validates each slot before changing the actor. A smock requires a breast badge, a bib requires canvas trousers and the other cuts use denim. The dressed shell omits hidden anatomy. Each build has matching torso, sleeve, outer, belt and trouser pieces. The four head contours vary jaw, nose and cheek proportions. Hair shape is separate while hair colour and beard paint follow the face atlas.

All fits retain V2 rest matrices and 21 joints. Width, hip volume, waist, chest projection and shoulder spacing change in the Blender cuts. Feminine and masculine variations are dressed derivatives of the same CC0 anatomy. The final height multiplier scales the visual rig around the feet. Mira remains at reference scale with the ordinary 1.70 m standing and 1.24 m crouched capsule, 1.58 m eye height, forward eye offset of 21 cm and the existing hand and foot solvers. The tool case remains on the head anchor and feeds a nearer two-hand target. Her first-person mask excludes the head, hair and loose facings. Neri keeps her 1.60 m companion capsule and parcel animation. Other walkers remain visual. New playable heights would need clearance, camera and reach checks before assignment.

## Detail and timing

![Mira in high, medium and low detail](media/population/levels.png)

Mira uses 22,518, 8,482 and 3,291 triangles from left to right. Blender reduces individual weighted parts with extra allowance for trim. Godot automatic mesh reduction is disabled for this bank. The shared catalog holds 63 parts per level plus cached materials. Only chosen nodes live on each actor. Distance switches mesh and skin resources on the same posed skeleton. Outward thresholds are 5.5 and 13 metres, inward 11 and 4.5. Mira remains close detail. Distant hands omit the Grip morph. A fourth reduction was deferred because fingers, cuffs and fringe already lose definition at level 2.

Linux Godot 4.7.2 Compatibility on Mesa 25.0.7 llvmpipe, 960 × 600 window at project scale 0.75. These are rendering-only animated figures in a fixed ten-column arrangement under one unshadowed directional light and ambient fill. Each run warms 20 frames and samples 60. The ordinary district also has shadows, geometry, controller and UI costs. The three modes are original workwear, all close, and distance selected. Geometry counts use the viewport primitive monitor. CPU and GPU columns are renderer medians. GPU timing here measures a software backend on the CPU. No gaming GPU comparison is justified.

| Figures | Mode | Primitives | Calls | Atlas MiB | Build ms | Switch ms | Advance µs | CPU ms | GPU ms | Frame ms median / P95 |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | legacy | 852 | 11 | 0 | 0.88 | — | 28 | 5.2 | 4.8 | 7.4 / 10.2 |
| 1 | near | 22,518 | 14 | 3 | 2.43 | — | 43 | 12.2 | 10.8 | 15.3 / 22.8 |
| 1 | distance | 8,482 | 14 | 3 | 0.95 | 0.10 | 42 | 8.7 | 8.0 | 11.1 / 16.0 |
| 10 | legacy | 9,036 | 113 | 0 | 3.16 | — | 115 | 13.2 | 11.1 | 16.0 / 32.7 |
| 10 | near | 213,080 | 122 | 12 | 9.33 | — | 133 | 82.0 | 71.9 | 83.4 / 129.9 |
| 10 | distance | 78,619 | 122 | 12 | 7.77 | 0.90 | 133 | 31.5 | 27.8 | 34.4 / 43.4 |
| 25 | legacy | 22,676 | 283 | 0 | 4.00 | — | 217 | 16.3 | 13.0 | 20.3 / 42.2 |
| 25 | near | 533,146 | 307 | 12 | 24.62 | — | 276 | 133.4 | 109.1 | 141.4 / 202.2 |
| 25 | distance | 196,811 | 307 | 12 | 27.98 | 3.32 | 300 | 58.9 | 50.3 | 62.1 / 92.7 |
| 50 | legacy | 45,424 | 567 | 0 | 13.13 | — | 443 | 28.5 | 21.5 | 32.7 / 49.3 |
| 50 | near | 1,064,716 | 613 | 12 | 31.36 | — | 525 | 233.0 | 188.4 | 236.8 / 289.9 |
| 50 | distance | 324,791 | 613 | 12 | 29.86 | 4.72 | 529 | 76.8 | 63.7 | 81.5 / 100.1 |

Build measures the whole group with warm resources. Switch measures one batch of distance decisions and mesh assignments. Advance measures the group’s manual AnimationPlayer advance, excluding deferred skinning. Texture bytes count distinct bound albedo images including mipmaps, excluding driver overhead. Legacy uses flat materials. Twelve resident atlases remain cached at most. Two threshold hysteresis bands keep the cost off steady frames. At 50 figures, distance selection cuts about 70% of submitted geometry but leaves 613 calls. Shared meshes and materials limit duplication. Full outfit baking would multiply combinations and complicate masking and Grip. Retain the modular approach pending hardware profiling. One sample per configuration, some concurrent cloud activity and software rendering limit comparisons.

## Verification and remaining review

Linux passed formatting, all-target Clippy, 98 Rust tests, 18 headless suites and six native save replays. The Godot day-1000 save matched the common constructor and v3 digest. The v1 and v2 fixtures also passed. After the last UV correction the asset audit, population and workshop transition suites passed again. The audit checks 189 parts, matching inverse bind matrices, normalized weights, joint ranges, UV bounds and decreasing detail. Automated pose samples check finite transforms. Recovery is exercised on Mira.

I inspected the lineups, portraits, detail comparison, street captures and sampled movie frames. Revisions included more space between walkers, a tighter neck, less projecting fringe on the knot, thicker distant trim, narrower knit sleeves, first-person waist coverage and better outdoor face lighting. Some stiff shoulder caps, bright knit side seams, hard temple boundaries, repeated faces, sleeve overlap, skating and imperfect grip remain. Deep bends and all combinations have not had human review. Some pedestrians can cross through one another. The workshop office still leaves companions outside. No new routing, seating or interior systems are included. Human comfort testing, direct comparison with the original Beta Decay screenshots unavailable in this checkout, and hardware performance review remain open.
