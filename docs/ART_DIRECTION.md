# Art direction

## Visual identity

Beta decay-inspired atmospheric retro industrial near-future, not a clone. Low-poly late PS1/PS2-era silhouettes, low-resolution textures (typically 64–256 px as a starting guideline, not absolute), nearest-neighbor filtering, restrained modern lighting, atmospheric fog, selective shadows/reflections, muted/washed-out palette and expressive animation. Configurable low internal 3D resolution, readable full-resolution UI/text. Subtle optional dithering, grain, affine distortion and vertex snapping (minimal/off by default); CRT treatment mostly for terminals. Avoid excessive wobble, blur and forced visual discomfort. No copyrighted game assets, copied logos or traced locations without permission.

Architecture blends Mediterranean and Eastern European influences: varied dense apartments, industrial facilities, older street patterns, coastal settlements and rural areas. Aging industrial technology, tactile controls, physical screens, modular furniture and recognizable civic architecture. Fixed major landmarks and geography; modular interiors and local variation. Lighting and weather remain consistent with regional climate and time of day. Use original fictional signs and symbols.

## Environmental Presentation System

Rust exposes a read-only location presentation input snapshot derived from objective state for loaded visible environment (not secret political values in player UI). Inputs include controller, public faction identity, community support and morale, legitimacy, prosperity, infrastructure, unrest, physical condition, region identity, weather and time. A versioned data-driven presentation profile converts these to bounded visual/audio signals. Do not equate faction ownership, ideology or wealth with happiness. Support for a controller may produce local colors, banners and gatherings even when material conditions are poor; unpopular government may coexist with material prosperity and cold public atmosphere. Control change alone does not switch all visuals instantly.

| Input | Example manifestations |
|---|---|
| Community morale/support | murals, localized decorations, public activity, accent colors |
| Power/infrastructure | lit windows, functioning street lights and machinery |
| Prosperity | active shops, traffic, repaired storefronts |
| Unrest and insecurity | quieter spaces, visible tension, closed facilities |
| Damage and reconstruction | persistent damaged props, modular building states, scaffolding |
| Cultural identity | local motifs, palettes, materials, music |

Use smoothing and deterministic target selection; transition speed is configurable and based on simulated time or presentation interpolation without changing simulation. Decorative props can be procedurally selected from stable location/event seeds; they must not invent functional inventory or facilities. Environmental state remains meaningful across reload. Demonstrate oppressive, hopeful, deteriorating and recovering profiles; include a counterexample of unpopular territorial controller and high morale or prosperity without implied endorsement. M0: simple material/tint/light/prop changes driven by real simulation state; later spatial volumes, postprocessing, audio and crowd animation.

Velin's exterior profiles are Godot resources in `frontends/godot/assets/district`. The courtyard grades the ambient light warmer and uses light haze. The quay and freight basin share cooler daylight and denser coastal haze. Crossing an area boundary blends toward its profile over 0.65 seconds. Local lights and positional sound carry the visible infrastructure changes. Council-funded lamps power the assembly's hum, and the quay pump light and motor loop follow offline, standby and full service. The relay uses the same positional loop component.

## Diegetic computers and accessibility

Physical terminals, radios, notices, notebooks, maps and portable computers. World-space screen UI, keyboard/mouse interaction, readable typography, fictional industrial OS and app framework. Permissions/knowledge derived from active actor, not visual screen placement. Provide accessible conventional equivalent, legible contrast, text scaling, reduced effects, remappable inputs and first/third person controls. Do not hide essential interaction behind a shader. Initial terminal displays actual faction/institution/claim/history read models; later personnel, finance, property, projects, logistics, fleet and communications. Optional immersive low-HUD mode later.

## Asset pipeline

Blender to glTF 2.0 with defined units, origin, naming, materials, LODs, collision proxies and animation conventions. Asset manifest records original creator, source URL, license, attribution, modification and allowed distribution. Use licensed terrain/elevation, OSM data with ODbL attribution and derived-database obligations assessed, owned or licensed photogrammetry/LiDAR and procedural assets. No scraping proprietary mapping imagery or importing unlicensed scans. Preserve source/derived separation and provenance; transform into stylized fictional geography, not a real-world operational map. Build chunks and simulation location IDs from the same manifest. M0 uses original primitive geometry only.

## Service Yard assets

The district figure uses Godot primitives with feet at the origin and one world unit per metre. Mira's standing height is about 1.7 m. The coat uses an original 8×8 grayscale weave, lossless import, nearest filtering and no mipmaps. Residents instance the same scene and tint the coat. Shoulder and hip pivots allow the pawn to swing limbs independently of the collision capsule. The two original mono PCM cues use rising and falling tones. The project renders 3D at 75% of each window dimension and draws the HUD on a separate canvas.

## M2.6 relay bay and faction presentation

Boots, visible hands and a tool pocket add detail to the shared workwear silhouette. The relay bay uses metre-scale fabricated frames, bulkheads, station shells and mounting panels. Shared triplanar concrete and tread materials tile at fixed world scales with nearest mipmapped sampling. The two 64×64 textures and the mono relay loop are original project assets. The loop is a sum of periodic tones at 22,050 Hz. Separate emissive fixtures and a status sign communicate the amber offline and teal operating states. The automaton’s eye shows its warning and recovery phases, then flashes when Rust accepts a pulse that lowers integrity.

Faction appearance is public scenario data. The yard shows the controller’s official colors and emblem above a separate measure of the largest public support share, including neutral. Civic Plaza registry desks use the same faction data. An organization without a profile keeps its name and uses neutral styling.

## Scripted prop models

Use Sculta for rigid props, furniture, machinery and modular architecture with repeatable dimensions and materials. Use Blender for rigged characters, skeletal animation and organic geometry. Godot consumes the exported glTF scenes. Keep the editable source and export settings with the model. The Godot scene owns placement and collision, and the simulation owns object custody. [Velin model sources](../asset_sources/README.md)

## Salt House character and equipment standard

The Beta Decay references guide proportion, faceted silhouettes and readable texels. Keep Velin faces, tailoring and equipment original. Judge the figures at eye height under broad neutral light before grading the pump floor. A nose needs a bridge and a projecting tip in profile. The jaw should narrow into a separate neck. Paint eyelids, brow ridges, lip separation, beard shadow and age into diffuse UVs. Keep highlights broad enough that lit cheeks retain skin colour.

Ren's short tobacco jacket sits over knitwear. Mara wears a petrol-blue work suit and a canvas bib. Orra's dark uniform has an extended skirt and a high collar. Separate pocket flaps, hems, cuffs and headwear where they affect the outline. Put stitching, shallow creases and abrasion in the atlas. Reserve high contrast for closures and edges that receive wear. Use nearest sampling at close range. Inspect the back of each coat and the inside of a bent elbow.

For firearms, borrow the external design language of worn wood furniture and blued steel, or coated alloy and moulded polymer. Keep models solid, original and readable in side silhouette. Use the same exterior mesh in both cameras. Rust continues to own issued possessions and recorded outcomes.

## Ren V2 review standard

Start from an adult silhouette with room for the pelvis to shift between planted feet. Check a neutral turn before painting. Follow the brow, lids, nostril wings and mouth with edge loops. Read the ear and jaw in profile and check that the nape continues into the collar. Preserve an identifiable face in flat light. Use separate temple paint and actual eye geometry. Keep the angular outline of individual locks while varying their direction and length.

Fit a closed underlayer first. Give the open jacket an inside edge and let the hem and cuffs stand off the layer beneath. Spend geometry on the collar, pocket flaps, elbow compression and ankle break. Check the seated waist, raised armholes and wrists against the actual props. Compare a clean orthographic turn with an ungraded capture from the playable camera. Use [Ren V2](CHARACTER_FOUNDATION_V2.md) for the review process. Resolve the outstanding movement and contact issues before rolling this fitting out to other residents.

## Velin residents

Review the [two neutral rows and the street walk](POPULATION.md) together. Distinguish the three leads from a distance using Mira’s rust jacket and long side locks, Neri’s chalk smock and tied hair, and Ivo’s broad shoulders and saffron bib. Repeat cuts across employers and change the visible knit, sleeve volume, dye and build. Keep freckles, stubble and creases in the atlas. Match the ears, jaw and hands to each portrait. Preserve stepped silhouettes through the largest two reductions. Check the cuffs and brows again under the district sun. Inspect the first-person view down to the belt before approving any new opening or lapel.

## Velin architecture

Keep window sills, worktops, door heads and railings consistent with the body rig. Use warm limewash and shutters over the court, exposed brick at the works and a teal dado at the clinic. Use ochre at selected thresholds, glazed lights for occupied bays and small signs on the structure. Hang cable runs between supports. Keep stairs, counters and primary walking lanes legible at eye height. Inspect both approaches to every door with Mira carrying a case.

The [reference sheet](architecture/modules.jpg) shows the plaster, service fan, guard rail and shop entrance under neutral light. The [campaign review](BUILDINGS.md) pairs the same street viewpoints across revisions. Preserve the 192 px surface tiles and nearest filtering. Future passes should break up repeated lit windows and blank boundary walls and refine contact shadows on furniture.
