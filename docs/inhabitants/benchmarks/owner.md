# Owner hardware figures

Transcribed from the M2.7D brief. The owner could not supply `revolutions-benchmarks.zip` in this session. The source archive, full sample distributions and original raw logs are unavailable. The tested commit was not recorded. Do not assign these figures to a specific revision.

The machine used an AMD Ryzen 7 7735HS, an NVIDIA GeForce RTX 4050 Laptop GPU and Godot 4.7.2 with OpenGL Compatibility. Times below are milliseconds. A dash means no value was supplied.

| Scene | Median | P95 | Draw calls |
|---|---:|---:|---:|
| Velin exterior | 16.38 | 21.29 | 998 |
| Workshop | 10.82 | 13.56 | — |
| Clinic | 11.36 | 15.63 | — |
| Residence | 10.84 | 16.73 | — |
| 25 animated figures, distance LOD | 19.47 | — | — |
| 50 animated figures, distance LOD | 30.17 | — | ~613 |
| 50 animated figures, high detail | 38.62 | — | ~613 |
| Foundry with 64 extra animated rigs | — | — | 2,169 |

Distance LOD reduced submitted geometry by approximately 69.5% and hardware frame time by approximately 21.9% in the 50-figure comparison. Advancing animation for 50 characters measured approximately 0.665 ms. These are rendering and animation workloads. They do not measure autonomous gameplay.

At about 10,000 synthetic people and 80,150 historical events the owner reported these independently measured medians.

| Operation | ms |
|---|---:|
| Accepted transaction | 35.81 |
| Committed-state validation | 25.12 |
| Journal verification within validation | 19.74 |
| Mutable staging | 2.56 |
| Command application | 0.0074 |

Journal verification is included in validation. Independent medians must not be added.
