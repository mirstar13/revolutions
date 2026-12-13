# Runtime chapters and stock inspection

The optional version-one inspection program attaches to an existing association charter. The parent must meet a membership quorum before an eligible member can found a chapter. Rust calculates the next ID above every original, reserved and registered organization. It checks the ID again at command submission. The last member leaving archives the chapter, preserving its name, history and allocated ID. A lifetime chapter limit and a separate membership capacity apply to each template.

The membership coordinator or their deputy controls admissions. The survey convener may commission an inspection or delegate that specific power to another member. The accounts reviewer certifies a finished inspection. Each program office has its own appointive or majority selection rule, deputy and term. A vacancy clears the outgoing holder's authority. Each office’s electorate is the association's current membership. The observer displays distinct officeholders, delegations, terms and work progress under the organization’s Legends entry.

The simulation starts an inspection when enough stock is present at the charter institution. It selects a local member by fabrication skill, relevant employment and stable identity. One accepted inspection per strategic day records the observed stock. Certification requires all visits. A certified parent with quorum can charter a chapter, which undertakes its own inspection. Stock remains in institutional custody throughout the audit. The current program supports a finite stock inspection objective. It does not model budgets or resource procurement.

## Reproduce the governance fixture

From the repository root, choose a new save filename.

```sh
cargo run --locked -p sim-cli -- run --scenario scenarios/industrial_district.toml --association-charter scenarios/velin_inspection_charter.toml --seed 19 --days 60 --save registry.db
cargo run --locked -p sim-cli -- replay --save registry.db
cargo run --locked -p sim-cli -- developer-observe --save registry.db
```

At day 60, Workshop Survey Association (11) and Receiving Chapters 12 and 13 have each certified two visits. The pinned canonical digest is `0716df9993ec18717c4fd10960eb18b065b856ebc882518ba1d109e239049985`. The CLI regression replays the SQLite file and checks the observer’s embedded JSON, including the appointed convener, elected reviewer and completed work. Core regressions cover duplicate IDs, archival, attempts to bypass an office, delegation and inspection validation.

Legacy charter content omits the program. Its serialized office and command records stay compatible. Settlements currently authorize registry use by logical location and charter eligibility.
