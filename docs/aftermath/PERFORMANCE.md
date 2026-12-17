# Cost of the Salt House review

[Reproduce](VERIFY.md#measurements) · [Technical report](../M2.7F.md)

Same Linux x86-64 KVM host, AMD EPYC 9V74, four-core CPU quota, Rust 1.100.1, seed 42. The reviewed V6 source archive at `546cb81` and V7 at `c180d67` use the same test commands and no competing build or rendering tasks. The optional statement added in `8a5ad04` is absent from both routes. Follow-up checks use the latter revision. Each pair is **median / nearest-rank P95**. Times are wall clock unless marked CPU. These samples include shared-host variation.

## Strategic simulation

[Release harness](../../crates/sim-core/examples/aftermath_cost.rs) · [All 108 results, microseconds](core.csv)

One warm-up and 21 measured samples per cell, pinned to logical CPU 2. Escape and overrun use accepted commands and the return crossing before advancing. The timer excludes preparing and cloning the fixture. Advance includes the ordinary transaction, simulation and commit checks. Bytes are canonical compact JSON. The separate replay and validation timings overlap because full validation includes input replay.

| Route | Days | Events V6 → V7 | Bytes V6 → V7 | Advance V6 ms | Advance V7 ms |
|---|---:|---:|---:|---:|---:|
| Ordinary | 7 | 175 → 175 | 148,759 → 148,873 | 0.51 / 0.66 | 0.50 / 0.59 |
| Ordinary | 30 | 583 → 583 | 257,344 → 257,458 | 1.66 / 1.92 | 1.71 / 2.12 |
| Ordinary | 1,000 | 14,941 → 14,941 | 4,249,033 → 4,249,147 | 50.53 / 81.32 | 48.02 / 50.49 |
| Escaped | 7 | 181 → 190 | 151,186 → 154,529 | 0.53 / 0.67 | 0.54 / 0.62 |
| Escaped | 30 | 589 → 598 | 259,777 → 263,120 | 1.66 / 1.96 | 1.92 / 2.18 |
| Escaped | 1,000 | 14,947 → 14,956 | 4,251,516 → 4,254,947 | 46.19 / 47.70 | 50.37 / 54.22 |
| Overrun | 7 | 179 → 188 | 150,328 → 153,624 | 0.50 / 0.53 | 0.57 / 0.67 |
| Overrun | 30 | 587 → 596 | 258,917 → 262,213 | 1.75 / 1.91 | 1.75 / 1.90 |
| Overrun | 1,000 | 14,945 → 14,954 | 4,250,634 → 4,254,028 | 50.28 / 54.28 | 48.04 / 55.57 |

The unused rules cost 114 bytes. Each completed shift adds nine events relative to V6, whether the run lasts 7 or 1,000 days. These are two receipts, three interpretations, assignment, decision, publication and the support change. No daily follow-up record accumulates. At 1,000 days the escape file grew by 3,431 bytes and the overrun file by 3,394.

| 1,000 days | Mara snapshot µs | Steward’s Hall history µs | Validate ms | Replay ms | Decode and validate ms |
|---|---:|---:|---:|---:|---:|
| V6 ordinary | 15.76 / 23.60 | 0.075 / 0.079 | 53.23 / 91.77 | 49.88 / 100.35 | 144.32 / 170.23 |
| V7 ordinary | 15.10 / 20.07 | 0.072 / 0.073 | 57.18 / 61.40 | 54.37 / 68.12 | 159.61 / 195.69 |
| V6 escaped | 15.14 / 15.60 | 0.075 / 0.076 | 55.97 / 62.75 | 51.46 / 56.99 | 156.40 / 182.97 |
| V7 escaped | 15.64 / 17.66 | 0.409 / 0.473 | 55.53 / 60.40 | 49.54 / 54.70 | 154.02 / 176.45 |
| V6 overrun | 15.64 / 17.81 | 0.075 / 0.076 | 59.16 / 69.71 | 54.03 / 61.03 | 154.95 / 168.71 |
| V7 overrun | 15.58 / 16.06 | 0.445 / 0.542 | 54.62 / 67.72 | 50.08 / 55.53 | 155.52 / 163.22 |

The actor queries use 32 snapshots or 64 indexed history reads per timed batch, reported per call. Vera's completed Hall query now returns five case events in place of an empty history. The extra fraction of a microsecond was stable across the three history lengths. Mara’s snapshot includes her own report and relationship. Neither query encodes JSON.

## CLI and variability

[CLI process samples and digests](cli.csv) · [Measurement script](measure-cli.py)

The CLI runs `run --campaign velin --seed 42 --days N` in a fresh release process, including startup, world creation, advancement, digest and developer JSON to the null device. Alternate V6 and V7 for 21 samples after warm-up.

| Days | V6 ms | V7 ms |
|---:|---:|---:|
| 7 | 5.03 / 5.28 | 5.10 / 6.09 |
| 30 | 8.70 / 9.92 | 8.72 / 10.02 |
| 1,000 | 188.46 / 236.59 | 191.56 / 324.59 |

### Checks on apparent regressions

The initial seven-day restore median rose from 2.80 to 7.22 ms, longer than the 30-day V7 load. The first V7 launch and 1,000-day CLI P95 were also higher. We kept these observations above and in the raw files. The following comparisons ran after a workspace restart on the same reported processor model and quota. Each comparison alternated editions on the same machine. Compare within each set.

* [Alternating restores](paired.csv) used 41 pairs of saves in one current release process. The 7-day medians were 2.90 and 2.94 ms, the 30-day medians 5.81 and 5.72 ms, and the 1,000-day medians 135.75 and 135.12 ms. The large seven-day difference did not recur.
* [Fresh process starts](startup.csv) used one warm-up and 21 launches per edition. Scene readiness measured 347 / 447 ms in V6 and 336 / 387 ms in V7. The earlier single slower V7 launch did not persist.
* [Long CLI runs](tails.csv) rotated the archived V6 executable, the current V7 executable and the current executable in V6 mode for 41 trials each. Their wall times were 171.23 / 201.21, 175.42 / 223.48 and 168.95 / 216.91 ms, respectively. CPU times tracked wall times. The initial 325 ms P95 did not recur. V7 still took about 6.5 ms more at the median than V6 in the same binary. This includes the full developer export. The ordinary event count was unchanged.

[Diagnostic script](diagnose.py) · [Commands](VERIFY.md#measurements)

## Native district and rendering

[Full-day log](day.txt) · [Unrecorded route statistics](render.json)

Godot 4.7.2, debug extension. Standing at the entrance for 240 simulated seconds in each edition produced 80 accepted resident batches, zero rejected and zero failed activities. Per-batch times were 1.273 / 12.187 ms in V6 and 1.227 / 4.981 ms in V7. These are single days, with noisy tails.

The unchanged incident review used Compatibility OpenGL, Mesa 25.0.7 llvmpipe LLVM 19.1.7, 960 × 600, fixed 60 simulation, VSync off. It measures the original physical encounter and return before the daily review. The case and settlement costs are in the strategic runs above. Both rendered runs accepted 20 resident batches, rejected none and showed matching draw counts and physical activation maxima. No screenshots were taken during timing.

| Segment | Frames each | V6 frame ms | V7 frame ms | Draws, both |
|---|---:|---:|---:|---:|
| Opening | 120 | 27.22 / 39.87 | 29.55 / 49.28 | 239 / 240 |
| Street | 1,098 | 36.67 / 88.59 | 38.74 / 85.63 | 203 / 747 |
| Slip | 123 | 46.56 / 64.50 | 43.47 / 53.82 | 191 / 191 |
| Action | 409 | 53.67 / 74.07 | 51.06 / 63.72 | 207 / 241 |
| Aftermath | 657 | 27.20 / 37.35 | 29.43 / 39.93 | 49 / 95 |
| Return | 1,144 | 55.03 / 83.40 | 56.94 / 77.67 | 461 / 578 |
| Back | 120 | 27.16 / 66.31 | 28.00 / 32.82 | 239 / 242 |

First-frame transitions are separate in the raw results. Single cold loads include shader and cache effects. The fixed simulation rate does not describe achieved frame rate. These are **software-renderer measurements**. Consumer graphics, visual comfort and human acceptance are still open.
