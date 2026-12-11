# Velin model sources

Source files in this directory are the editable originals. Godot loads the exported GLBs from `frontends/godot/assets`. Sculta is an optional authoring tool.

| Model | Source | Engine export | Dimensions (X × Y × Z) | Triangles |
|---|---|---|---|---:|
| Relay cartridge | [Sculta source](industrial/relay_cartridge.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/relay_cartridge.glb) | 0.48 × 0.22 × 0.32 m | 200 |
| Relay work light housing | [Sculta source](industrial/relay_worklight.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/relay_worklight.glb) | 1.54 × 0.201 × 0.28 m | 108 |

## Rebuild a model

From the repository root, with Node.js and npm available, run the pinned exporter.

```sh
npx --yes --package=sculta-3d@0.4.6 sculta eval --strict --scene --out frontends/godot/assets/industrial/models/relay_cartridge.glb asset_sources/industrial/relay_cartridge.sculta
```

For the work light, use `relay_worklight` in both paths. Godot instances the housing over each relay bay light and controls the luminous tube through the relay state.

Add `--render relay-cartridge.png --view iso --size 768` before the source argument for a studio preview. The source models in millimetres. GLB exports in metres and converts to Godot's Y-up orientation. The cartridge origin is centered on its overall bounds. Godot uses the same model on the rack and at the relay. The held view uses half scale to fit the camera composition.

Use the project's usual Godot import and launch commands after rebuilding a model. Commit the source and GLB together. Keep collision and interaction in the owning Godot scene and Rust layouts.

The geometry and materials are original project assets authored in Sculta. The exporter is distributed independently under GPL-3.0-or-later. The project includes the authored source and exported mesh. [Sculta 0.4.6](https://github.com/wrong-nebula/sculta/releases/tag/v0.4.6) · [Sculta license](https://github.com/wrong-nebula/sculta/blob/v0.4.6/LICENSE)
