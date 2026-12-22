# Revolution — Velin district

An offline Rust simulation and a playable Godot district. Velin connects the Service Yard, Canal Clinic, Civic Hall, East Quay and the Industrial Workers’ Quarter. The district has 102 people, including two assigned to the Salt House intake. The workshop posts paid shifts, Neri Vale can accompany Mira on a clinic delivery, and quarter residents can vote on civic improvements. [Game design](docs/GAME_DESIGN.md) · [Roadmap](docs/ROADMAP.md)

M0 includes 12 persistent people, 3 organizations, 3 nested locations and 2 institutions; autonomous affiliations, staffed production/services, conserved accounts and local stock, scheduled deliveries, an actual delayed shipment with contradictory reports, one independently resolved opportunity, an abstract territorial transition, indexed history, SQLite snapshots and exact replay. The same Rust core runs from CLI and Godot without duplicated GDScript rules.

## Mira Venn · M2.8B.1.1

[Gaze](docs/mira-refinement/gaze.jpg) · [Jacket in play](docs/mira-refinement/clinic.jpg) · [Kestrel](docs/mira-refinement/kestrel.jpg) · [Case](docs/mira-refinement/case.jpg) · [Chase camera](docs/mira-refinement/third.mp4) · [First person](docs/mira-refinement/first.mp4) · [Review and Windows commands](docs/M2.8B1.1.md) · [Rebuild](asset_sources/characters/mira/README.md) · [Previous review](docs/M2.8B1.md)

On `feature/m28b11-mira-refinement`, launch the ordinary v8 campaign with Rust 1.100.1 and Godot 4.7.2 Compatibility. Press **V** and turn toward the clinic. Walk with **WASD**, run with **Shift**, open the door with **E** and crouch with **Ctrl**. To verify on Linux with Godot on PATH and Python with Pillow installed, close the game and run the following from the root.

```sh
python3 asset_sources/characters/population/audit.py
python3 tools/verify-seamless.py --mode quick
bash tools/test-godot.sh population_smoke motion_smoke foundry_smoke salt_house_smoke mira_smoke
godot --path frontends/godot --rendering-method gl_compatibility
```

## Living Velin

[Seamless Velin · M2.8A](docs/M2.8A.md) · [Windows launch](#windows-launch) · [Verification](docs/TESTING.md#seamless-velin) · [Earlier v7 review](docs/M2.7H.md)

Follow the pipes and painted lane to the clinic cross. Listen for rollers near the Works stairs, the fan at reception and kitchen sounds at Workers’ Court. Beyond the market, loading stripes follow the water to Salt House. At the quay pump, zero, one or three lit windows show offline, standby or full service. Return to the Workers’ Assembly after the lamp vote to see what the district funded.

At the Hall use **F** to focus the notice. In the reader and **Tab** journal use **+ / −** to resize, **PgUp / PgDn** or **Home / End** to scroll and **Esc** to return to play. The reader keeps **↑ / ↓** for pages.

[Living physical inhabitants](docs/INHABITANTS.md) · [Watch Oren’s working day](docs/inhabitants/morning.mp4) · [Reproduce the measurements](docs/INHABITANTS.md#windows-measurements)

Four existing residents use the court, workshop and clinic on the same Rust clock that runs the rest of the district. Walk with Oren, see how Ada responds to a shortage, or leave and return during a shift. Mira remains the player. Neri can follow her through doors and up the stairs.

[Population review, walkthrough and costs](docs/POPULATION.md) · [Rebuild the wardrobe](asset_sources/characters/population/README.md) · [Run the population checks](docs/TESTING.md#population-review)

[Building layout and controls](docs/BUILDINGS.md) · [First-person walk](docs/seamless/district-walk-first.mp4) · [Third-person walk](docs/seamless/district-walk-third.mp4) · [Capture notes](docs/M2.8A.md#player-camera-evidence) · [Live timings](docs/M2.8A.md#performance)

New campaigns start in **Velin v8**. Press **S** to back out of the Service Yard, turn with the mouse and walk with **WASD**. **E** operates a nearby sliding door. Walk across the opening, stop in it, or back out. **V** switches cameras. **Tab** opens the journal for saves and loads. Older saves keep their own layout and controls.

* At **Canal Clinic**, slide open the door beneath the red cross. Walk to the reception counter for **E** briefing or delivery and **B** first aid. The treatment room has its own sliding door.
* At **Velin Works**, climb the open stairs on the yard side of the workshop. Take a shift at the upstairs desk with **E**, pack at the far bench with **E**, then return to the desk for wages. **G** cancels a reservation there. Walk back down the same flight.
* Continue past the clinic to Civic Hall and take the west passage to the **Workers’ Quarter**. Enter beneath the Court sign and turn right for Mira’s flat. Use **E** at her locker with a borrowed tool. Walk up the stairs to the second flat. Each bedroom door slides with **E**. Step clear before closing.
* Reach **Salt House** from East Quay beyond the market. Read the **Quay Notice** on the clinic approach with **E**, or go straight to the loading slip.

The matching offline CLI start is `cargo run --locked -p sim-cli -- run --campaign velin --seed 42 --days 0`. Existing custom scenario flags still construct historical fixtures.

## Last Shift in the ordinary campaign

Leave the Service Yard as Mira. The notice stands near the Works stairs. Take the east passage past Civic Hall and follow the quay market to the brick entrance marked **Salt House / Loading Slip**. If Neri is following, let her catch up and use **C** to ask her to wait. Open the sliding door with **E** and walk in. You can turn around and leave without taking the shift.

With free hands, press **E** at the issue desk inside to accept the Kestrel. Use **G** there to stow or draw the existing issue during an unfinished shift. Walking out keeps the issue and the encounter. The Kestrel only works inside Salt House with a free hand. The Yard pulse is available back in the Service Yard with the Kestrel stowed. Orra marks the floor before a discharge. Move clear or interrupt the patrol. Left-click twice on target, allowing time to recover between pulses. Break the intake seal and approach the open rail. Press **E** to call Mara through. **V** switches cameras and **F** handles a loose tool case. An overrun leaves Mara inside and Mira can seek treatment at Canal Clinic. Walk out through the same slip, then ask Neri to follow again with **C**. Use **Tab** to read the outcome, save or load. You can return to work in either ending.

## Back at Civic Hall

Go back to work or use **Tab → Wait a day**. Mara and Orra send their own accounts without Mira’s help. With the usual steward on duty, the journal shows a pending case after two settlements. Walk up to **Civic Hall** in Canal Civic Plaza and press **F** at the board. While the case is pending, **↓** previews Mira’s private account. **Enter** files it with the steward. You can also leave without filing. On the third settlement use **F** and **↑/↓** to compare the finding, local support and assignment. **Esc** returns to the street. Neri can discuss the notice for a week. If Mira is steward she must return the office with **T** before an independent review can continue.

An escape and an overrun produce different findings. Leaving a shift unfinished keeps it available on return. The public notice omits private statements, condition and equipment. [Outcomes, screenshots and history](docs/M2.7F.md) · [Linux and Windows verification](docs/aftermath/VERIFY.md)

The CLI starts v8 with either `--campaign velin` or `--campaign velin-v8`. Use `--campaign velin-v7`, `velin-v6` or `velin-v5` for historical playback.

For a focused Linux check from the repository root with Rust 1.100.1, Python 3 and Godot 4.7.2 on PATH, run

```bash
cargo test --locked -p sim-core --test consequences
cargo test --locked -p sim-cli --test cli district_reviews
cargo build --locked -p sim-cli -p godot-extension
export VELIN_AFTERMATH_DIR="$(mktemp -d)"
bash tools/test-godot.sh consequences_smoke
python3 tools/verify-aftermath.py "$VELIN_AFTERMATH_DIR" --godot godot
```

## Independent Salt House reference · Character Foundation V2

Play as Ren Vale at Velin's tidal intake. The Quay Patrol has sealed Mara Tern inside the pump house. Cross the loading slip, confront the marshal, break the intake rail and call Mara through. If the marshal catches Ren in a discharge, Mara remains behind the barrier. Both outcomes enter the simulation's history.

Ren uses the extended humanoid rig. Mara and Orra retain their original fittings. In third person, use the bracket keys for distance and Page Up or Page Down for height. Press **V** to switch cameras and **F** to lift or set down a nearby tool case. [Character sheets, recording and verification](docs/CHARACTER_FOUNDATION_V2.md)

## Windows launch

The normal launch starts in Velin as Mira. Install Git, Python 3, Rust via rustup, and Visual Studio Build Tools with **Desktop development with C++** and a Windows SDK. Extract the standard x86-64 Godot **4.7.2** archive to `C:\Godot`. From the root of the checkout under review (`feature/m28a-seamless-velin` for M2.8A), use **x64 Developer PowerShell**. Check that `cl.exe` and `link.exe` resolve to MSVC with `Get-Command cl.exe, link.exe`.

```powershell
rustup toolchain install 1.100.1-x86_64-pc-windows-msvc --profile minimal
cargo +1.100.1-x86_64-pc-windows-msvc build --locked -p godot-extension
$godot = 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe'
py -3 tools/prepare-godot.py --godot $godot
& $godot --path frontends/godot
```

For [M2.8A verification, recordings and matched benchmarks](docs/M2.8A.md#windows-powershell), close the game. This check uses new temporary saves and exits nonzero on failure.

```powershell
py -3 tools/verify-seamless.py --mode quick --godot 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe'
if ($LASTEXITCODE -ne 0) { throw 'Seamless walk failed' }
```

For the historical [M2.7H review](docs/M2.7H.md#owner-review), close the game and competing GPU workloads. With the toolchain installed, this command builds and imports from a clean checkout, then runs the incident, district day and doorway probes with Dummy audio. Keep the printed ZIP even on failure. Omit `--integrated` for the previous two routes. Use the normal launch above for listening.

```powershell
py -3 tools/review-atmosphere.py --integrated --godot 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe'
```

For the archived v7 guided morning, close the game and run the first command below. The second gives you control upstairs. The optional inspector needs the debug build and opens with **F1**. **F2** cycles residents.

```powershell
& $godot --path frontends/godot --fixed-fps 20 --script inhabitants_smoke.gd
& $godot --path frontends/godot --script inhabitants_smoke.gd -- --play-morning --inspect-residents
```

For the independent Salt House reference, use the same build and run

```powershell
& $godot --path frontends/godot res://salt_house/last_shift.tscn
```

With a prepared Linux checkout, run `godot --path frontends/godot res://salt_house/last_shift.tscn`. The campaign and Echo Court retain their existing entry points.

**Controls.** WASD moves, Shift runs, Ctrl crouches, Space jumps and the mouse looks. Left-click fires Ren's issued carbine. V switches cameras. E calls Mara through the broken rail from the intake. Esc opens save, load, restart, large captions and reduced effects. F1 shows the current phase, command count and replay result. Shift saves use a dedicated SQLite file in Godot's user data directory.

[Recording and screenshots](docs/CHARACTER_FOUNDATION_V2.md) · [Action specifications](docs/ACTION_DESIGN.md)

## Requirements

Validated on Linux x86_64 with Rust **1.100.1** (pinned in `rust-toolchain.toml`), GCC **14.2.0**, Godot **4.7.2**, godot-rust **0.5.6** (`api-4-7`), and rusqlite **0.43.0** with bundled SQLite. Cargo.lock pins transitive dependencies. Rust/C compiler/linker are required for the CLI and SQLite; Godot/GPU are not. Godot is required only to run the frontend. Initial Cargo downloads need crates.io access; ordinary runtime does not download anything or use API keys.

If you are using a Cloud instance with a prepared `.revolutions-env` directory, activate the installed tools in each shell.

```sh
source /workspace/.revolutions-env/activate.sh
cd /workspace/revolutions
```

Elsewhere, install the pinned Rust toolchain with rustup plus a native C/C++ toolchain. Install Godot 4.7.2 separately if using the demo. No SQLite daemon or development package is needed.

On Linux with the tools on PATH, run the upstairs opening from the repository root.

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --path frontends/godot --script inhabitants_smoke.gd -- --play-morning --inspect-residents
```

For the guided sequence use `godot --path frontends/godot --fixed-fps 20 --script inhabitants_smoke.gd`. This advances one twentieth of a game second per draw. Playback speed depends on the renderer. The [recording](docs/inhabitants/morning.mp4) plays at the intended speed.

The [saved-game inspector](docs/TESTING.md#living-physical-inhabitants) has an **Activities** tab for v5 through v8. Follow the name link to the character's timeline for the last checkpoint, reservation, interrupted work and employment. The in-game inspector adds the current representation and navigation state.

## Run and inspect

All commands below run from the repository root. `run`, `generate`, `resume` and `replay` are explicitly privileged local observer tools; their output contains spoilers. `inspect` and `history` require an actor context or an explicit `--developer` capability.

```sh
cargo run -p sim-cli -- run --scenario scenarios/industrial_district.toml --seed 42 --days 60
cargo run -p sim-cli -- generate --seed 42 --days 30 --out /tmp/velin-30.db
cargo run -p sim-cli -- inspect --save /tmp/velin-30.db --actor 1
cargo run -p sim-cli -- history --save /tmp/velin-30.db --entity person:4 --developer
cargo run -p sim-cli -- history --save /tmp/velin-30.db --entity location:2 --actor 1
cargo run -p sim-cli -- resume --save /tmp/velin-30.db --days 30 --out /tmp/velin-60.db
cargo run -p sim-cli -- replay --save /tmp/velin-60.db
```

Actor 1 is **Mira Venn**, initially neutral. Actor 4, **Ivo Renn**, is the workshop officer/courier. Organizations 1/2/3 are Aster Directorate / Lantern Assembly / Velin Civic Circle. Locations 1/2/3 are the district / clinic building / workshop yard. Institutions 1/2 are the clinic / workshop. Actor views report support by organization ID with a separate neutral share, totaling 10,000 basis points. Entity history also accepts `organization:3` and `institution:1`.

Actor 1 sees one public report, not the private contradictory report or the objective explanation. Actor 4 sees both claims. Only the incident witness (actor 2) and the explicit developer view know the objective cause. All affiliations and institutional inventories in this M0 scenario are public; personal balances are private to the actor. Actor history omits raw event IDs, hidden events, causal IDs and hidden counts. Local Rust introspection and save files are privileged, not a security boundary against a user who owns the machine.

To submit a command with a reproducible command ID, start at day zero:

```sh
cargo run -p sim-cli -- run --days 0 --save /tmp/velin-command.db
cargo run -p sim-cli -- command --save /tmp/velin-command.db --out /tmp/velin-command.db --actor 1 --request '{"id":1,"actor":1,"command":{"Join":{"organization":2}}}'
cargo run -p sim-cli -- replay --save /tmp/velin-command.db
```

A transfer uses `{"Transfer":{"recipient":3,"amount":20}}`; Mira and actor 3 are co-located initially. Command IDs must equal the next global accepted-command ID, including autonomous commands; ordinary clients do not choose actor identity. The Godot adapter allocates IDs and binds its controller to actor 1. Rejected, duplicate, unauthorized and invalid commands do not change state, clock, RNG, allocators or history. Errors exit nonzero; accepted receipts identify the corresponding event. `generate` accepts 30–90 days; a campaign is bounded at 10,000 days.

To observe Velin's authored beliefs, faction platforms and fabrication skill in the CLI, run the social profile fixture and inspect as Mira.

```sh
cargo run --locked -p sim-cli -- run --social-profiles scenarios/velin_social_profiles.toml --seed 42 --days 14 --save /tmp/velin-society.db
cargo run --locked -p sim-cli -- inspect --save /tmp/velin-society.db --actor 1
cargo run --locked -p sim-cli -- replay --save /tmp/velin-society.db
```

Create an offline developer inspector for any save, then open the resulting HTML in a browser. The report includes privileged history and character profiles. Open **Legends** to find a character or organization and browse their timeline. Expand an event to follow its recorded causes. Campaigns with the lending charter also show its holder, deputy, term and current access in the Offices view. Use a new output filename for each export.

```sh
cargo run --locked -p sim-cli -- developer-report --save /tmp/velin-society.db --out velin-report.html
```

For live developer controls, start an observer from a save and open the loopback address it prints. Use **Run**, **Pause** or the advance buttons to observe the same campaign. **Start from seed** starts a fresh in-memory run using the save's scenario. The toolbar shows event counts, journal buffer memory and advance timing.

```sh
cargo run --locked -p sim-cli -- developer-observe --save /tmp/velin-society.db
```

## Launch Foundry 01

Foundry 01 is the independent action sandbox for the permanent development track. Use Godot 4.7.2 and Rust 1.100.1.

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --path frontends/godot res://foundry/foundry_01.tscn
```

Use **WASD** and the mouse, **Shift** to sprint, **Space** to jump and **V** to switch views. Aim at an ordinary prop and click to grip or release it. **Q/R** turns it and the wheel adjusts reach. **E** operates doors, storage pads, the workshop locker and the control terminal. **F1** opens the local developer panel with reset, spawn, pause, single stepping, condition, clothing and diagnostics.

Try carrying the tagged case from the workshop dispatch pad to the hall receipt pad. Press **E** at the step drill inside the hall, switch views, then rest with **E** at the marked courtyard bench. F1 offers practice without recording. Checkpoint and replay cover custody and character exertion. The surrounding props reset with the sandbox. [Action roadmap](docs/ACTION_ROADMAP.md) · [Interactive route and tests](docs/ACTION_TESTING.md)

## Play the Velin district

From the repository root, build the native adapter, prepare the project, and launch Godot 4.7.2.

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --path frontends/godot
```

Run the prepare command after pulling changes so Godot imports any new assets before launch. If Godot is outside PATH, pass its executable path to the script with `--godot`.

On 64-bit Windows, use a native x86-64 Rust toolchain. If Python is installed via the Windows launcher, use `py -3` in place of `python3`. With the default Cargo target directory, Godot loads `target\debug\godot_extension.dll` for the development launch. The extension descriptor also maps the release DLL. OpenGL Compatibility is the project's renderer on both Windows and Linux.

If PowerShell resolves `godot` through an alias or function, register the extension with Python and run the import in that PowerShell session.

```powershell
python3 tools/prepare-godot.py --register-only
godot --headless --path frontends/godot --editor --import
godot --path frontends/godot
```

| Input | Action |
|---|---|
| WASD, mouse | Move and look |
| Shift, Space | Sprint and jump |
| V | Switch first and third person |
| E | Use a nearby station, open the gate, or return to the entrance after a knockdown |
| Enter / Escape at a terminal | Confirm the selected action / leave the terminal |
| Up / Down at a terminal | Switch between the action and status pages |
| E at a sliding door | Open or close the leaf. Cross with normal movement |
| Ctrl | Crouch |
| X in archived campaigns only | Use a historic connection |
| G at Salt House issue desk | Stow or draw an issued Kestrel |
| F at Salt House | Lift or set down a loose case during the shift |
| F near Neri | Talk about local services, the parcel or a shared delivery |
| Left click | Pulse the automaton in the yard or use the issued Kestrel inside Salt House |
| G at the workshop desk | Cancel your current shift |
| C near Neri | Ask her to wait or follow |
| H near Neri | Hand over the clinic parcel or take it back |
| R near Neri on the street | Part ways after taking back any parcel |
| F at Civic Hall | Read a posted Salt House case. Use the arrows for pages and Enter to file a previewed account |
| T at Civic Hall | Return stewardship to the convenor |
| Tab or Escape | Open or close the civic journal |
| + / − | Adjust journal text size |

Start at the yard entrance as Mira Venn. Turn around, follow the open street to **Canal Clinic**, open the door with E and press E at the counter to ask about the shortage. Return to the Service Yard and clear the automaton with three close-range pulses. The amber ring marks the warning. Jump as the wave reaches you, step past the ring, or land a pulse during the warning to interrupt the charge. For the noncombat route, take the left lane to the shutdown console. Press E to focus it, then Enter to release the interlock. Escape backs out. Open the gate. In a fresh campaign, pick up the **relay cartridge** from the rack on the left with E. Use E at the relay controls, then Enter to install it and restore service. The rack also accepts the cartridge back with E. Once service is restored, collect the parcel from the marked workshop loading bay. Carry it back to the clinic. The intake sign changes from limited service to open as soon as the clinic has supplies. The next simulation day uses that stock to serve patients.

In v5 through v8 one district day takes four minutes of unpaused game time. Earlier campaigns keep their 60-second days. **Wait a day** in the journal advances that same clock. A district courier is scheduled to dispatch on day 3 and reaches the clinic on day 4 in the default layout. A courier delivery can resolve the shortage while you explore or carry a parcel. You can still deliver a parcel already in your care, and the original resolution stays in the ledger.

The street can show up to 16 lightweight walkers alongside the autonomous residents, civic steward and companion. Nearby walkers show their name and public activity. Clinic and workshop shifts rotate by day and drive who appears in service and production records. Market and canal walkers use short local paths. The civic journal shows activity totals across the whole roster.

To travel together, meet **Neri Vale** on the left side of the clinic approach and press E. She follows on foot and avoids the active automaton's warning area. Wait for her to catch up once the area is clear. After collecting the clinic parcel, press H next to her to share the load and free Mira to sprint. When you are both near the intake, press E to deliver together. A waiting companion stays at the recorded spot across reloads. Let her catch up before issuing another order. V8 journal saves preserve each person’s position, even on different sides of an opening. Neri can walk through ordinary doors and use both staircases. Escorts must wait outside the loading slip.

For paid work, go up the **Velin Works** stairs and look for the **Shift** sign. Press E to take the posted shift, follow the signs to the **Packing Bench**, then press E to pack the batch. Check out at the desk to receive **6 credits** and add **3 supply units** to the workshop inventory the courier draws from. The workshop completes one paid shift per day and pays from a finite reserve. You can save a shift in progress, or cancel at the desk with G.

Walk around Canal Clinic to reach **Canal Civic Plaza**. The three public registry desks let you join or leave the Aster Directorate, Lantern Assembly and Velin Civic Circle independently. To take office, join the Civic Circle and complete a workshop shift or help deliver the clinic parcel. Request stewardship at the **Civic Hall** terminal. As steward, you can send an **8-unit reserve shipment** when clinic stock is low and no shipment is already on the way. It uses the workshop courier and consumes Civic Hall's own reserve. Press T at the terminal to return stewardship before leaving the Civic Circle. The plaza sign shows territorial control and Civic Circle support independently.

From Civic Plaza, take the east exit to **East Quay**. Collect the spare from the depot and install it at the **Pump House** for full service. For a temporary repair, prepare both marked standby signals, then start standby at the controls. The crew starts standby on day 6 if the pump is still offline. A spare already collected stays with its carrier, and you can upgrade standby to full service later.

In a fresh campaign, take the west exit from Civic Plaza to the **Industrial Workers’ Quarter**. Press E inside **Your Home** to read the assembly notice. A completed paid workshop shift qualifies Mira to vote. At either project table, press E to open its terminal and Enter to confirm your ballot before day 6. Use **Wait a day** in the journal to reach the result. A funded project uses two supply units from the civic reserve and appears in the assembly hall. The vote and the finished project persist in the save.

Quarter residents can press E at the **Tool lending cabinet** outside the assembly to borrow a case. In **Your Home**, press E at the locker to store or retrieve it. E at the lending cabinet returns the case. Carry one case at a time and store one in your locker. Saves preserve which case is in each container or in hand.

Oren's repair counter has a separate case for sale. Use E with an empty carry slot to pay the posted price and take the case. The journal lists the offer while the case is in stock. Paid stock and case custody survive reload.

A workshop shift also qualifies Mira to volunteer at the **Lending Office** near the quarter entrance. Press E at the desk and Enter to confirm. Volunteer before day 3 or during a later vacancy. During your four-day term, use the same terminal to open lending to visitors or restore residents-only access. The **Lending Delegation** desk across the courtyard lets you share that power with a qualified resident. Both the delegation and visitor access end with the term. Visitors can still return cases they borrowed. The journal's **Wait a day** control lets you see an eligible NPC take office after a vacancy.

A qualified resident can also register the **Courtyard Co-op** at the nearby **Cooperative Registry**. Press E and Enter to register, join or leave. Register before day 8 to found it yourself, or let a qualified NPC with matching beliefs found it. Other eligible NPCs can join as days pass. The co-op stays open while anyone belongs to it. Leaving as the last member closes it permanently and keeps its records available in the developer inspector.

Use **Wait a day** to see Oren on the quarter path on day 1 and Ivo on day 2. They spend those days off duty. The same weekly schedule drives the workshop's production roster and the developer inspector's activity view.

Press F near a resident on their courtyard walk to talk. If you ask Ivo to help run lending, speak to him on his next rest day to hear him recall the appointment. The journal's **Shared memories** section also shows recent workshop crews, shared clinic deliveries, and lending appointments involving the character you control. When you need a new lending deputy, the terminal suggests your most recent eligible former deputy first.

The **Market Cistern** displays how much of its three-unit daily demand was met, the stored water and local welfare. Standby meets two units a day. Full repair can meet all three and improve welfare. Let a day pass, or use **Wait a day**, to see service on the market display.

East Quay has coastal haze. Listen near the pump to hear it run slower and quieter on standby. Its work light reaches full brightness when you install the spare. The Workers’ Quarter has warmer courtyard light, and the assembly gains a local hum when residents fund the workshop lamps. Walk back into Civic Plaza to see the exterior lighting blend back to its district profile.

Past the pump house, enter the **Freight Basin** through the opening in the east wall. Use Space to jump the marked gantry gaps, or press E at releases A and B to lower a continuous walkway. Release A is on the quay near the pump house. Release B is on the near bank of the basin. Press E at the east freight lock to open access and leave the deck down for the return. A fall returns you to the near bank. Once freight is open, the market gains one extra welfare point on days it receives water. The quay crew can open access from day 9 if the player leaves it sealed. The basin is available in fresh campaigns.

The Service Yard board shows territorial control and the largest public support share separately. Civic Plaza registry desks use each faction’s emblem and color. In the relay bay, the status sign, lights and machinery sound follow the saved service state. Both yard routes still restore the same relay.

Mira’s affiliations change when you choose to join or leave a faction. The NPC affiliation routine skips your controlled character. A previous save keeps its existing memberships and applies player control from the moment you load it.

Use **Save** and **Load** in the civic journal. The district slot is `user://clinic-district.db`. In v8, a journal load returns Mira to her position and view, including on stairs, with door travel, Neri, held objects, incident warnings and local patrol progress saved alongside the campaign. A headless CLI save without a local pose starts on the recorded side. Historical campaigns keep their own entrance and landing checkpoints. Earlier clinic district saves keep their original roster and rules. Start a fresh campaign to open East Quay and use the newest district features. Older saves retain the map and institutions they began with. To play M1 and use the original `user://service-yard.db` slot, run `godot --path frontends/godot -- --yard-only`.

To observe the courier delivery, quay standby recovery, assembly vote, lending appointments and a resident founding the cooperative from the CLI, run a nine-day campaign.

```sh
cargo run --locked -p sim-cli -- run --yard-layout scenarios/service_yard.toml --district-layout scenarios/clinic_district.toml --neighborhood scenarios/velin_residents.toml --workshop-layout scenarios/workshop_shift.toml --companion-layout scenarios/clinic_companion.toml --civic-plaza scenarios/civic_plaza.toml --waterfront scenarios/east_quay.toml --social-profiles scenarios/velin_social_profiles.toml --quarter scenarios/workers_quarter.toml --inventory scenarios/workers_quarter_inventory.toml --lending-charter scenarios/workers_quarter_lending.toml --cooperative-charter scenarios/courtyard_cooperative.toml --public-sentiment scenarios/velin_public_sentiment.toml --days 9 --save /tmp/velin-clinic.db
cargo run --locked -p sim-cli -- inspect --save /tmp/velin-clinic.db --actor 1
cargo run --locked -p sim-cli -- replay --save /tmp/velin-clinic.db
```

The local CLI accepts trusted encounter samples in centimetres. Godot submits them from its collision-resolved pawn. Rust checks the actor, site, range and interaction state. The accepted commands record every lasting outcome for replay.

```sh
python3 tools/prepare-godot.py
godot --headless --path frontends/godot --script smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script yard_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script district_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script workshop_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script companion_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script civic_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script quay_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script quarter_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script inventory_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script lending_smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script cooperative_smoke.gd
```

The prepare script registers the extension before running Godot's headless import. Startup registration avoids an abort when Godot 4.7.2 and godot-rust 0.5.6 discover the extension during the import scan. The Linux smoke tests drive movement, input, and clinic deliveries through the real scene. The project owner verified the yard, clinic supply loop, population expansion, workshop shift, companion and civic plaza on Windows. East Quay was verified through the Linux headless playthrough.

## Verify

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```

For core-only development, run `cargo test -p sim-core -p sim-store -p sim-cli`. The Rust workspace uses pinned pre-generated Godot 4.7 bindings. The Foundation workflow builds both native adapters and runs the pinned import, all eleven Godot smoke suites, and SQLite replay for the yard, quay, quarter, inventory, lending office and cooperative on Linux and Windows. After building the extension, run the Linux engine checks with `bash tools/test-godot.sh yard_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke`.

Tests cover [T01–T17](docs/TESTING.md): actual transitions, same-seed state and event equality, changed affiliations under different seeds, external command replay, pending-delivery save/load continuation, permission/lifecycle checks, rollback on rejection, conservation, controller/support/owner independence, contradictory/scoped reports, read-only views, valid history links, corrupt/versioned saves and atomic rollback on an injected SQL failure. No tests are ignored. [M0 status](docs/M0_STATUS.md) records current results and a measured smoke workload.

## Architecture and scope

- `crates/sim-core`: typed domain IDs, validation, transactional commands, deterministic daily phases, claims and indexed queries. No database, engine, filesystem, network or wall-clock dependencies.
- `crates/sim-store`: SQLite metadata, snapshot, ordered event and command indexes; transactional writes and consistent read transactions. Existing unsupported, corrupt and unrelated databases are preserved.
- `tools/sim-cli`: local observer, prehistory generation, inspect/history, save/resume, command and replay workflows.
- `adapters/godot-extension` and `frontends/godot`: character controller, camera modes, yard collisions, native encounters and the civic journal.
- `scenarios/`: versioned Velin district, service yard, resident roster, workshop shift and clinic companion. Definitions and initial instances are separate from mutable runtime state.

One tick is one day. The versioned SplitMix64 state, command/event allocators, pending shipments, world and history are persisted. Collections and tie-breaks are ordered. Canonical schema-v1 compact JSON plus SHA-256 defines the state digest, independently of SQLite file layout. Replay reconstructs the initial fixture and seed, regenerates autonomous actions and applies recorded external commands in order, then compares the entire state and event stream. Linux and Windows CI check a shared 1,000-day strategic digest. [Decisions](docs/DECISIONS.md) · [Verification](docs/TESTING.md#journal-staging)

The district uses permissive multiple faction membership, officer eligibility, delegation, separate supply and water inventories, person-owned accounts and daily schedules. Velin v8 has 102 persistent people, three organizations, five institutions and seven locations. Original low-poly props include the relay cartridge, work lights, workbench, crate and rowhouse doorframe. The map remains smaller than the provisional M2 area target. Interactive Windows playtesting, desktop exports and cross-platform physics still need verification.

The original specifications and [CODEX_MASTER_PROMPT.md](CODEX_MASTER_PROMPT.md) remain the design/assignment references. Changes to implementation details do not erase long-term design commitments.
