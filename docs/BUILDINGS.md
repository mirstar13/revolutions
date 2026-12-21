# Living Velin · Buildings and interiors

## Walking Velin v8

[Play and verify](M2.8A.md#windows-powershell) · [Player views](M2.8A.md#player-camera-evidence) · [Matched street and intake views](seamless/matched.jpg) · [Both stairways and the slip](seamless/district.jpg) · [Controls](../README.md#play-the-velin-district)

The [v8 placement file](../scenarios/velin_v8.toml) fits all five interiors into the underlying v4 layout with its v6 slip extension. Positions below are district metres. Positive Y is up. Increasing Z leads from the Service Yard towards the Hall. Room coordinates transform by the listed rotation around Y, then translation. The street uses the identity transform. The same transform places geometry, collision, equipment and navigation and converts interactions back to the authored local site.

| Connection | Room origin (X, Y, Z) | Opening centre (X, Y, Z) | Clear span | Entering |
|---|---|---|---|---|
| `clinic.entry` | (0, 0, 55), rotated 180° | (−2.75, 0, 26) | 2.10 m | Towards +Z through the sliding door beside the glazed bay |
| `court.entry` | (0, 0, −1.4) | (−28.2, 0, 44.6) | 2.10 m | Towards −Z from the lending cabinet |
| `court.stairs` | (0, 3.2, −1.4) | (−28.2, 3.2, 37.4) | 2.00 m | From the lower home towards −Z |
| `workshop.stairs` | (0, 3.2, 0) | (4.25, 3.2, 11) | 2.00 m | From the covered forecourt towards −Z |
| `quay.slip` | (33, 0, 28.1) | (33, 0, 41.1) | 2.44 m | Towards −Z from East Quay |

Both stair centres mark the upper landing. Sixteen visible treads span a 4.8 m run and 3.2 m rise. The character capsule uses an inclined support between the landings. The guards keep the sides solid and the upper floor has a cutout the length of the flight. The Works desk, packing bench, intake, treatment room and Court locker live in their respective rooms. The slip issue point is 5.5 m inside. The escort rail stays across the slip while Neri follows.

[Passages](../frontends/godot/court/passages.gd) keeps the last unambiguous feet sample on each side of the opening. The 3 cm band suppresses chatter at the plane. Rust [checks the sweep](../crates/sim-core/src/passage.rs) in integer centimetres against the current floor, lateral clearance, rise, permitted direction, order and command revision. The Rust simulation derives the destination and journals one accepted motion per actor. Godot retains the same bodies, light sources, spatial audio and player cameras. A stale revision can be retried once against a compatible snapshot. A refused movement meets a one-way stop until the actor backs out.

Use **E** to operate a sliding panel, then cross by walking. The leaf and its collider travel together. People and loose cases obstruct closing. A moving panel reopens if someone approaches. The journal saves the panel travel, local actor poses and pending contacts with the validated campaign. Loading is explicit. Historical editions use the implementation documented below.

A journal load restores exact feet, door travel, trails and camera. Advancing a save with `sim-cli resume` creates a new strategic snapshot without those poses. On that explicit load Mira uses the entrance of her saved floor. Neri uses her own saved floor, local waiting point or post. A nearby follower resumes beside Mira. Advancing a save this way cannot recover an old camera angle, a partial door animation or a breadcrumb trail.

The clinic observation bay and [upper Court kitchen](seamless/upper-window.jpg) are glazed openings. The kitchen faces +Z at (−21.9, 4.71, 44.6). Its 2.56 m span starts 44 cm above the floor. The wall, wainscot, jambs and backing leave that area clear. A transparent pane blocks bodies, shots and the chase arm. An ordinary physics ray still hits the glass. The sight test checks that hit, then excludes just the pane to check the rest of the line. The lower kitchen, upper landing, other room panels and skyline windows are still decorative and opaque.

The Yard’s high pipe pairs have a solid envelope out to their clamps. Their steel gate supports and the market’s stone posts stop the chase camera. The pivot moves inward when brushing a street wall and beside the stair guards. The ordinary spring arm retains collision control.

Clicking with the Kestrel drawn on the quay now reports the Salt House restriction. A stowed issue points back to the desk. A held case keeps its grip and **F** sets it down. Walking out preserves the live phase, Orra’s patrol and the same issue. The original fire check still enforces recovery, falls and pause. A pulse is a separate Service Yard input.

## Historical v4 presentation

[Play on Windows](../README.md#windows-launch) · [Walkthrough and controls](../README.md#living-velin) · [Continuous walk, 48.65 seconds](architecture/route.mp4) · [Verification](TESTING.md#connected-buildings)

The movie was captured before the final first-aid hint and indoor notice adjustments. It records an automated walk in the ordinary campaign. Mira earns six credits, takes the Canal Clinic briefing, walks past Civic Hall into the court, visits the lower kitchen, climbs the stairs and opens the upstairs bedroom. Godot Movie Maker recorded 973 frames at a fixed 20 fps. Playback speed is independent of real-time performance. The route uses production movement and interaction input. The stills use a separate review camera except for Mira's own views.

## Street comparison

The left column uses the reviewed M2.7B presentation before the new geometry, with the camera script added and the native v4 manifest already built. Camera positions and targets are identical across each pair. The pedestrians can move between shots.

| Before | Campaign v4 |
|---|---|
| ![Clinic approach before](architecture/before-clinic.jpg) | ![Clinic approach](architecture/clinic.jpg) |
| ![Yard wall before](architecture/before-works.jpg) | ![Works entrance](architecture/works.jpg) |
| ![Court before](architecture/before-homes.jpg) | ![Court addresses](architecture/homes.jpg) |

| Along the route | |
|---|---|
| ![Street population](architecture/population.jpg) | ![Clinic passage](architecture/passage.jpg) |
| ![Mira first person](architecture/first.jpg) | ![Mira third person](architecture/third.jpg) |
| ![Shift desk](architecture/desk.jpg) | ![Press and packing](architecture/press.jpg) |
| ![Reception](architecture/reception.jpg) | ![Treatment](architecture/treatment.jpg) |
| ![Civic Hall](architecture/plaza.jpg) | ![Stair landing](architecture/stair.jpg) |
| ![Lower kitchen](architecture/kitchen.jpg) | ![Upper kitchen](architecture/upper.jpg) |
| ![Sliding leaf](architecture/door.jpg) | ![Bedroom](architecture/bed.jpg) |

## Library and content

![Neutral module review](architecture/modules.jpg)

* [Kit](../frontends/godot/court/kit.gd) uses metres, Y up, X across, +Z frontage, and a 1 cm placement grid. Room roots translate Y only. Boxes and windows use centre origins. Portals and furniture start at floor level. Façades snap by bay width, normally 3 m, with 3.2 m storeys. The court uses 2.55 m bays. Stairs rise 20 cm per 30 cm tread toward −Z with a continuous collision slope, landing and rail guards. Bedroom openings are 1.6 m wide. A sliding body carries its own collider. Trim, pipework and accessories are generally visual only.
* [Street](../frontends/godot/court/street.gd) dresses the original collision layout. [Rooms](../frontends/godot/court/rooms.gd) defines finish, lighting, builder and named walking targets. Keys are scoped by the persistent room ID. Use plan anchors for approach positions and the mounted sites dictionary for furniture centres. Hall, kitchen, bedroom, reception and treatment areas have local keys. The saved occupancy unit is the suite or floor. The 40 m presentation offset does not enter Rust.
* [Manifest](../scenarios/velin_v4.toml) defines the four interior spaces, buildings, levels and bidirectional connections. [Spaces](../frontends/godot/court/spaces.gd) finds the applicable end of each link, mounts a plan after native acceptance, and returns at the matching anchor. On reload, the first authored link supplies the checkpoint. To add a room in future content, retain the previous manifest and validator, define bounds, level and contact pair, register a plan and any elevated landing, then test both directions. New service permissions belong in Rust.
* Both workshop desks and both packing projections share one order. The clinic uses the district service and condition commands. The [waiting bench](../scenarios/clinic_fixtures.toml) persists damage by fixture key. The first two [home records](../scenarios/workers_quarter.toml) associate residents 1 and 2 with the apartments. Their original [containers](../scenarios/workers_quarter_inventory_v2.toml) are 2 and 3. Only the matching locker model moves into the active room. Storage permission, item title, residence, service use and current presence are separate. No new landlord or ownership claim is inferred.
* Both frontends call `campaign::velin`. Historical constructors include `campaign::velin_v4` and `campaign::velin_v3`. V1 and v2 fixtures and old embedded saves retain their own content. There is no save rewrite. V3 retains the small desk-only office bounds. New v5 campaigns include the full route. Foundry and Salt House keep their independent launches.

## Asset record

[Original material study](../asset_sources/court/materials.png) generated with ImageGen for this project. The quadrants are weathered plaster, fired brick, concrete formwork and wood. [Export script](../asset_sources/court/export.sh) crops the source into four 192² runtime textures and runs the [editable Blender extractor model](../asset_sources/court/vent.py). Run `sh asset_sources/court/export.sh` from the root with ImageMagick convert and Blender 4.3.2, then reimport Godot. Materials use world-aligned triplanar mapping at 3.2 m and shared tints. The extractor uses mesh materials. No external texture, character or architectural pack was imported. New source and outputs are project assets with no separate third-party grant. Existing [Sculta models](../asset_sources/README.md), character assets and the relay hum retain their original provenance. Sculta and Ponytail Lite were unavailable in this environment. No new runtime dependency was added.

## Measured workload

Linux x86-64, AMD EPYC 9V74 guest with four CPU equivalents, Xvfb, Mesa 25.0.7 llvmpipe LLVM 19.1.7, Godot 4.7.2 Compatibility OpenGL, debug native extension, 1280 × 800 window, 0.75 3D scale. **Software rendering only.** No gaming GPU result. Campaign population enabled, no extra crowd. Street uses the chase camera. Interior views use the review camera at the desk, reception and stair. Each view warmed for 12 rendered frames, then sampled 60 frame intervals, with the nearest-rank P95. Physics is the median engine physics-process monitor. Draws, submitted primitives and texture allocation are end-of-sample Godot monitors including shadow passes and shared resources.

| View | Draws | Primitives | Texture MiB | Physics ms | Mount ms | Median ms | P95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| Street | 1006 | 288407 | 29.97 | 4.63 | 396.50 | 105.43 | 139.96 |
| Workshop | 114 | 9404 | 30.63 | 1.68 | 8.99 | 32.42 | 38.29 |
| Clinic | 104 | 13206 | 30.63 | 2.75 | 7.78 | 30.40 | 39.55 |
| Court | 110 | 18688 | 30.63 | 1.52 | 11.18 | 33.31 | 40.69 |

Mount measures one synchronous presentation build per view, excluding the native command, deferred release and first draw. Street is initial construction. Salt House batching groups fixed surfaces by material in 17 × 15 m cells. Interactive objects stay separate. The street dressing hides indoors, the gameplay camera far plane shortens to 18 m and old rooms are released. Existing outdoor simulation and population presentation still cost CPU. A single directional shadow map reduced exterior submission from 1,273 draws in an earlier, busier run. Other geometry also changed. No baked occluder pass was added. The short software sample is too slow outdoors for comfort and does not establish a hardware target.

## Open review

* Exterior entries and floor changes use X. Apartment doors and the flight are physical. The workshop uses a marked transfer landing. Rooms within one suite do not each emit a strategic crossing. Reload resets door animation and pose. Rust validates X/Z and space, while the frontend checks landing height.
* Existing public counters and open ground addresses remain available for the original mission routes. These and the connected volumes are alternate presentations of the same services. Window glass is opaque, lit panes are stylized, and several edge buildings, civic desks, yard walls and waterfront props retain simpler geometry. Some trim has no contact response. Walking characters can overlap. The indoor ambience reuses a pitched loop. There is no dedicated machinery recording.
* These captures document v4. In [v5](INHABITANTS.md) residents traverse the same connections, use furniture and operate sliding doors. Neri can follow across thresholds. Camera comfort, art and performance on the owner’s hardware still need review.
