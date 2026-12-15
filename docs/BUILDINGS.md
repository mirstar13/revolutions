# Living Velin · Buildings and interiors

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
* The CLI and native frontend both call campaign::velin. The old bound constructor is campaign::velin_v3. V1 and v2 fixtures and old embedded saves retain their own content. There is no save rewrite. V3 retains the small desk-only office bounds. Start a fresh v4 campaign to use the full route. Foundry and Salt House keep their independent launches.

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
* The campaign has physical approach targets and collision, with no baked NPC navigation mesh, autonomous interior planner or indoor staff choreography. Companions wait outside. Sleeping and seating are prepared sites. Human review of camera comfort, artistic acceptance and hardware performance remains open. M2.7D through H remain future work.
