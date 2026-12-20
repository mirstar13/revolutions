use std::{
    path::PathBuf,
    process::{Command, Output},
    sync::atomic::{AtomicU64, Ordering},
};
static NEXT: AtomicU64 = AtomicU64::new(0);
fn fixture() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../scenarios/industrial_district.toml")
}
fn run(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_sim-cli"))
        .args(args)
        .output()
        .unwrap()
}
fn good(args: &[&str]) -> Output {
    let o = run(args);
    assert!(o.status.success(), "{}", String::from_utf8_lossy(&o.stderr));
    o
}

#[test]
fn full_velin_campaign_has_the_same_1000_day_digest() {
    velin_digest(false);
}

#[test]
fn full_v2_velin_campaign_has_the_same_1000_day_digest() {
    velin_digest(true);
}

fn velin_digest(current: bool) {
    let scenario = fixture();
    let content = scenario.parent().unwrap();
    let mut args = vec![
        "run",
        "--scenario",
        scenario.to_str().unwrap(),
        "--seed",
        "42",
        "--days",
        "1000",
    ];
    let fixtures = [
        ("--yard-layout", "service_yard.toml"),
        ("--district-layout", "clinic_district.toml"),
        ("--neighborhood", "velin_residents.toml"),
        ("--workshop-layout", "workshop_shift.toml"),
        ("--companion-layout", "clinic_companion.toml"),
        ("--civic-plaza", "civic_plaza.toml"),
        ("--waterfront", "east_quay.toml"),
        ("--social-profiles", "velin_social_profiles.toml"),
        ("--quarter", "workers_quarter.toml"),
        ("--inventory", "workers_quarter_inventory.toml"),
        ("--lending-charter", "workers_quarter_lending.toml"),
        ("--cooperative-charter", "courtyard_cooperative.toml"),
        ("--public-sentiment", "velin_public_sentiment.toml"),
    ]
    .map(|(flag, file)| {
        let path = if current
            && matches!(
                flag,
                "--social-profiles" | "--inventory" | "--public-sentiment"
            ) {
            content.join(file.replace(".toml", "_v2.toml"))
        } else {
            content.join(file)
        };
        (flag, path)
    });
    for (flag, path) in &fixtures {
        args.extend([*flag, path.to_str().unwrap()]);
    }
    let directory = std::env::temp_dir().join(format!("velin-v2-digest-{}", std::process::id()));
    let save = directory.join("world.db");
    if current {
        std::fs::create_dir_all(&directory).unwrap();
        args.extend(["--save", save.to_str().unwrap()]);
    }
    let output: serde_json::Value = serde_json::from_slice(&good(&args).stdout).unwrap();
    if current {
        let digest = "4b89cd676ee08ad50f2c79030e568058df0e7df43abbbc9a6cec6f667fe8ef67";
        assert_eq!(output["digest"], digest);
        let replay = good(&["replay", "--save", save.to_str().unwrap()]);
        assert!(String::from_utf8_lossy(&replay.stdout).contains(digest));
        std::fs::remove_dir_all(directory).unwrap();
        return;
    }
    assert_eq!(output["events"].as_array().unwrap().len(), 17_451);
    assert_eq!(
        output["digest"],
        "3ce3a52b3f1f47dd0e8796fda4a7f7ad2953bdb78617989a915a086c3626b3ab"
    );
}
#[test]
fn t17_cli_generation_actor_views_resume_replay_and_errors() {
    let root = std::env::temp_dir().join(format!(
        "revolution-cli-{}-{}",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    std::fs::create_dir_all(&root).unwrap();
    let save = root.join("campaign.db");
    let next = root.join("next.db");
    let save = save.to_str().unwrap();
    let next = next.to_str().unwrap();
    let scenario = fixture();
    let scenario = scenario.to_str().unwrap();
    let o = good(&[
        "generate",
        "--scenario",
        scenario,
        "--seed",
        "42",
        "--days",
        "30",
        "--out",
        save,
    ]);
    let generated: serde_json::Value = serde_json::from_slice(&o.stdout).unwrap();
    assert_eq!(generated["state"]["tick"], 30);
    assert!(generated["events"].as_array().unwrap().len() > 60);
    let o = good(&["inspect", "--save", save, "--actor", "1"]);
    let actor: serde_json::Value = serde_json::from_slice(&o.stdout).unwrap();
    assert_eq!(actor["reports"].as_array().unwrap().len(), 1);
    assert!(actor.get("rng").is_none() && actor.get("digest").is_none());
    let o = good(&[
        "history",
        "--save",
        save,
        "--entity",
        "person:4",
        "--developer",
    ]);
    assert!(
        serde_json::from_slice::<serde_json::Value>(&o.stdout)
            .unwrap()
            .as_array()
            .unwrap()
            .len()
            > 3
    );
    good(&["resume", "--save", save, "--days", "30", "--out", next]);
    assert!(
        String::from_utf8(good(&["replay", "--save", next]).stdout)
            .unwrap()
            .contains("Replay matched: tick=60")
    );
    assert!(!run(&["inspect", "--save", save]).status.success());
    assert!(
        !run(&["inspect", "--save", save, "--actor", "1", "--developer"])
            .status
            .success()
    );
    assert!(
        !run(&["inspect", "--save", save, "--actor", "999"])
            .status
            .success()
    );
    assert!(
        !run(&["run", "--scenario", scenario, "--days", "10001"])
            .status
            .success()
    );
    assert!(
        !run(&[
            "generate",
            "--scenario",
            scenario,
            "--days",
            "3",
            "--out",
            next
        ])
        .status
        .success()
    );
    assert!(
        !run(&[
            "history",
            "--save",
            save,
            "--entity",
            "bad:1",
            "--developer"
        ])
        .status
        .success()
    );
    assert!(
        !run(&[
            "history",
            "--save",
            save,
            "--entity",
            "person:999",
            "--developer"
        ])
        .status
        .success()
    );
    std::fs::remove_dir_all(root).unwrap();
}
#[test]
fn t17_cli_valid_and_unauthorized_command_roundtrip() {
    let path = std::env::temp_dir().join(format!("revolution-command-{}.db", std::process::id()));
    let save = path.to_str().unwrap();
    let fixture = fixture();
    good(&[
        "run",
        "--scenario",
        fixture.to_str().unwrap(),
        "--days",
        "0",
        "--save",
        save,
    ]);
    let request = r#"{"id":1,"actor":1,"command":{"Join":{"organization":2}}}"#;
    assert!(
        !run(&[
            "command",
            "--save",
            save,
            "--out",
            save,
            "--actor",
            "2",
            "--request",
            request
        ])
        .status
        .success()
    );
    good(&[
        "command",
        "--save",
        save,
        "--out",
        save,
        "--actor",
        "1",
        "--request",
        request,
    ]);
    assert!(
        !run(&[
            "command",
            "--save",
            save,
            "--out",
            save,
            "--actor",
            "1",
            "--request",
            request
        ])
        .status
        .success()
    );
    good(&["replay", "--save", save]);
    std::fs::remove_file(path).unwrap();
}

fn embedded_report(page: &str) -> serde_json::Value {
    let (_, embedded) = page.split_once("id=\"campaign-data\">").unwrap();
    let (encoded, _) = embedded.split_once("</script>").unwrap();
    serde_json::from_str(encoded).unwrap()
}

#[test]
fn resident_report_exposes_saved_tasks_only_to_the_developer() {
    let dir = std::env::temp_dir().join(format!(
        "resident-report-{}-{}",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    std::fs::create_dir(&dir).unwrap();
    let save = dir.join("opening.db");
    let page = dir.join("opening.html");
    let save = save.to_str().unwrap();
    let page = page.to_str().unwrap();
    good(&["run", "--campaign", "velin", "--days", "0", "--save", save]);
    let original = std::fs::read(save).unwrap();
    good(&["developer-report", "--save", save, "--out", page]);
    let data = embedded_report(&std::fs::read_to_string(page).unwrap());
    let clock = &data["residents"];
    assert_eq!(clock["interval"], 0);
    assert_eq!(clock["intervals"], 80);
    let agents = &clock["agents"];
    assert_eq!(agents.as_object().unwrap().len(), 4);
    assert_eq!(agents["2"]["activity"]["task"]["place"], "Breakfast");
    assert_eq!(agents["2"]["activity"]["position"]["space"], "court.2");
    assert_eq!(agents["3"]["goal"]["connection"], "clinic.entry");
    assert_eq!(agents["3"]["goal"]["destination"]["space"], "clinic.intake");
    assert_eq!(agents["5"]["activity"]["reason"], "NoSupplies");
    let view = good(&["inspect", "--save", save, "--actor", "1"]);
    let public: serde_json::Value = serde_json::from_slice(&view.stdout).unwrap();
    assert!(public.get("residents").is_none());
    assert!(!public.to_string().contains("NoSupplies"));
    assert_eq!(std::fs::read(save).unwrap(), original);
    std::fs::remove_dir_all(dir).unwrap();
}

#[test]
fn developer_report_preserves_campaign_text_and_large_quantities() {
    let root = std::env::temp_dir().join(format!(
        "revolution-report-{}-{}",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    std::fs::create_dir_all(&root).unwrap();
    let scenario = root.join("district.toml");
    let save = root.join("campaign.db");
    let report = root.join("report.html");
    let fixture_text = std::fs::read_to_string(fixture()).unwrap();
    let title = "Velin </script><script>window.campaignTextRan = true</script>";
    let scenario_text = fixture_text
        .replace("name = \"Velin district\"", &format!("name = \"{title}\""))
        .replace("stock = 12", "stock = 9007199254740993");
    std::fs::write(&scenario, scenario_text).unwrap();
    let save = save.to_str().unwrap();
    let report = report.to_str().unwrap();
    good(&[
        "run",
        "--scenario",
        scenario.to_str().unwrap(),
        "--days",
        "0",
        "--save",
        save,
    ]);
    good(&[
        "command",
        "--save",
        save,
        "--out",
        save,
        "--actor",
        "1",
        "--request",
        r#"{"id":1,"actor":1,"command":{"Join":{"organization":2}}}"#,
    ]);
    good(&["developer-report", "--save", save, "--out", report]);
    let page = std::fs::read_to_string(report).unwrap();
    let data = embedded_report(&page);
    assert!(data.get("residents").is_none());
    assert_eq!(data["snapshot"]["locations"][0]["name"], title);
    assert_eq!(
        data["snapshot"]["institutions"][1]["stock"],
        "9007199254740993"
    );
    let joined = data["events"]
        .as_array()
        .unwrap()
        .iter()
        .find(|event| event["kind"]["Joined"]["organization"] == 2)
        .unwrap();
    assert_eq!(
        data["legends"]["people"]["1"],
        serde_json::json!([joined["id"]])
    );
    assert_eq!(
        data["legends"]["organizations"]["2"],
        serde_json::json!([joined["id"]])
    );
    assert!(page.contains("href=\"#legends\""));
    assert!(!page.contains(title));
    assert!(
        !run(&["developer-report", "--save", save, "--out", save])
            .status
            .success()
    );
    good(&["replay", "--save", save]);
    std::fs::remove_dir_all(root).unwrap();
}

#[test]
fn registry_report_shows_runtime_charters_offices_and_completed_work() {
    let root = std::env::temp_dir().join(format!(
        "revolutions-registry-{}-{}",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    std::fs::create_dir_all(&root).unwrap();
    let save = root.join("registry.db");
    let page = root.join("report.html");
    let scenario = fixture();
    let charter = scenario.with_file_name("velin_inspection_charter.toml");
    let run = good(&[
        "run",
        "--scenario",
        scenario.to_str().unwrap(),
        "--association-charter",
        charter.to_str().unwrap(),
        "--seed",
        "19",
        "--days",
        "60",
        "--save",
        save.to_str().unwrap(),
    ]);
    let result: serde_json::Value = serde_json::from_slice(&run.stdout).unwrap();
    assert_eq!(
        result["digest"],
        "0716df9993ec18717c4fd10960eb18b065b856ebc882518ba1d109e239049985"
    );
    good(&["replay", "--save", save.to_str().unwrap()]);
    good(&[
        "developer-report",
        "--save",
        save.to_str().unwrap(),
        "--out",
        page.to_str().unwrap(),
    ]);
    let html = std::fs::read_to_string(page).unwrap();
    let data = html
        .split_once("id=\"campaign-data\">")
        .unwrap()
        .1
        .split_once("</script>")
        .unwrap()
        .0;
    let report: serde_json::Value = serde_json::from_str(data).unwrap();
    let charters = report["snapshot"]["associations"].as_array().unwrap();
    assert_eq!(charters.len(), 3);
    for (index, entry) in charters.iter().enumerate() {
        assert_eq!(entry["organization"], 11 + index);
        if index > 0 {
            assert_eq!(entry["template"], 11);
        }
        assert_eq!(entry["inspection"]["certified"], true);
        assert_eq!(entry["inspection"]["visits"], 2);
        assert_eq!(entry["offices"][0]["selection"], "Appointment");
        assert_eq!(entry["offices"][1]["selection"], "Majority");
        assert_ne!(entry["offices"][0]["holder"], entry["offices"][1]["holder"]);
    }
    assert!(html.contains("Stock inspection") && html.contains("Founding template"));
    std::fs::remove_dir_all(root).unwrap();
}

#[test]
fn v3_velin_1000_day_digest() {
    let mut world = sim_core::campaign::velin_v3(42).unwrap();
    world.advance(1000).unwrap();
    assert_eq!(
        world.digest().unwrap(),
        "5fe8a0fca08927a9af6a48a719e439976bbae94aa2a7ec22069be997d4873e03"
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn v4_velin_1000_day_digest() {
    let mut world = sim_core::campaign::velin_v4(42).unwrap();
    world.advance(1000).unwrap();
    assert_eq!(
        world.digest().unwrap(),
        "e827d6588bdae16794fda3fc07f84c9e8a23b601cfe64e9819c062d69105bf96"
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn historical_v5_velin_1000_day_digest() {
    check_millennium(
        "velin-v5",
        "VELIN_V5_MILLENNIUM_SAVE",
        sim_core::campaign::velin_v5(42).unwrap(),
        "d6797d9a6d4b4727897e069970384d31373578150ee4b107b6e493124505c7b3",
    );
}

#[test]
fn seamless_velin_1000_day_digest() {
    check_millennium(
        "velin",
        "VELIN_V8_MILLENNIUM_SAVE",
        sim_core::campaign::velin(42).unwrap(),
        "39c8697006adc672e97893204cbb659eef8d64063ba4c78f47a448fbe337a49c",
    );
}

#[test]
fn historical_v7_velin_1000_day_digest() {
    check_millennium(
        "velin-v7",
        "VELIN_MILLENNIUM_SAVE",
        sim_core::campaign::velin_v7(42).unwrap(),
        "7fb75fa488b9c32b6338d7dcb24ecb0c6bfb58f2eb5dff2224b580b78d3eab1b",
    );
}

#[test]
fn historical_v6_velin_1000_day_digest() {
    check_millennium(
        "velin-v6",
        "VELIN_V6_MILLENNIUM_SAVE",
        sim_core::campaign::velin_v6(42).unwrap(),
        "e1b42efef45dc4cd778b71e624b4845631da9ed9216a5a874e45552fc80ea3cf",
    );
}

fn check_millennium(name: &str, native: &str, mut expected: sim_core::World, digest: &str) {
    let save = std::env::temp_dir().join(format!("{name}-{}.db", std::process::id()));
    let path = save.to_str().unwrap();
    let output: serde_json::Value = serde_json::from_slice(
        &good(&["run", "--campaign", name, "--days", "1000", "--save", path]).stdout,
    )
    .unwrap();
    assert_eq!(output["digest"], digest);
    let restored = sim_store::load(&save).unwrap();
    expected.advance(1000).unwrap();
    assert_eq!(restored, expected);
    if let Some(godot) = std::env::var_os(native) {
        assert_eq!(sim_store::load(godot).unwrap(), expected);
    }
    assert_eq!(restored.replay().unwrap(), expected);
    std::fs::remove_file(save).unwrap();
    assert!(
        !run(&["run", "--campaign", name, "--scenario", "other"])
            .status
            .success()
    );
}

/// Supply the native room test through an ordinary SQLite campaign. No developer
/// mutation or alternate constructor is exposed through the gameplay bridge.
#[test]
fn resident_carrying_a_borrowed_case() {
    use sim_core::{
        ContainerId, Controller, Envelope, InventoryAction, InventoryTransfer, ItemId, PersonId,
        YardPoint,
    };
    let mut world = sim_core::campaign::velin_v7(42).unwrap();
    let actor = PersonId(2);
    world.advance(1).unwrap();
    assert!(world.routine(actor).unwrap().courtyard_day);
    world
        .submit(
            Controller { character: actor },
            Envelope {
                id: world.next_command_id(),
                actor,
                command: sim_core::Command::Inventory {
                    transfer: InventoryTransfer {
                        action: InventoryAction::Take,
                        item: ItemId(1),
                        container: ContainerId(1),
                    },
                    at: YardPoint { x: -2680, z: 5100 },
                },
            },
        )
        .unwrap();
    world.advance(1).unwrap();
    assert_eq!(world.held_case(actor), Some(ItemId(1)));
    assert_eq!(world.player_controller().character, PersonId(1));
    if let Some(file) = std::env::var_os("REVOLUTION_RESIDENT_CASE_SAVE") {
        sim_store::save(PathBuf::from(file), &world).unwrap();
    }
    world.advance(1).unwrap();
    assert_eq!(world.held_case(actor), None);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn resident_clinic_handover() {
    use sim_core::{
        Command, Controller, Envelope, InstitutionId, OrgId, PersonId, YardPoint, routines::Frame,
    };
    let mut world = sim_core::campaign::velin_v7(42).unwrap();
    let apply = |w: &mut sim_core::World, id, command| {
        let actor = PersonId(id);
        w.submit(
            Controller { character: actor },
            Envelope {
                id: w.next_command_id(),
                actor,
                command,
            },
        )
        .unwrap();
    };
    let cross = |connection: &str, destination: &str, x, z| Command::Cross {
        connection: connection.into(),
        destination: destination.into(),
        at: YardPoint { x, z },
    };
    world.advance(1).unwrap();
    // Observe the empty stairwell during Oren's courtyard day. The clinic
    // starts work off screen, before the scripted fixture hands over to Godot.
    apply(&mut world, 1, cross("court.entry", "court.1", -2720, 4540));
    for interval in 0..10 {
        world
            .step_routines(Frame {
                day: 1,
                interval,
                space: "court.1".into(),
                samples: Default::default(),
            })
            .unwrap();
    }
    apply(
        &mut world,
        1,
        cross("court.entry", "clinic.street", -2820, 4500),
    );
    apply(
        &mut world,
        1,
        cross("clinic.entry", "clinic.intake", -275, 2490),
    );
    assert!(world.routine(PersonId(3)).unwrap().performing);
    apply(
        &mut world,
        9,
        Command::Join {
            organization: OrgId(3),
        },
    );
    apply(
        &mut world,
        3,
        Command::Appoint {
            institution: InstitutionId(1),
            successor: PersonId(9),
        },
    );
    if let Some(file) = std::env::var_os("REVOLUTION_RESIDENT_OFFICE_SAVE") {
        sim_store::save(PathBuf::from(file), &world).unwrap();
    }
    assert_eq!(world.replay().unwrap(), world);
}

#[path = "../../../crates/sim-core/tests/support/shift.rs"]
mod shift;

#[test]
fn district_reviews_continue_through_sqlite_and_cli_without_a_local_scene() {
    use sim_core::{EventKind, Finding, campaign};
    let root = std::env::temp_dir().join(format!("after-{}", std::process::id()));
    std::fs::create_dir_all(&root).unwrap();
    for (name, end) in [
        ("escape", Some(true)),
        ("overrun", Some(false)),
        ("ignored", None),
    ] {
        let mut expected = campaign::velin_v7(42).unwrap();
        if let Some(escape) = end {
            shift::resolve(&mut expected, escape).unwrap();
        }
        let mut path = root.join(format!("{name}-0.db"));
        sim_store::save(&path, &expected).unwrap();
        for day in [1, 2, 3, 7] {
            let out = root.join(format!("{name}-{day}.db"));
            let days = day - expected.tick();
            good(&[
                "resume",
                "--save",
                path.to_str().unwrap(),
                "--out",
                out.to_str().unwrap(),
                "--days",
                &days.to_string(),
            ]);
            expected.advance(days).unwrap();
            assert_eq!(sim_store::load(&out).unwrap(), expected);
            good(&["replay", "--save", out.to_str().unwrap()]);
            path = out;
        }
        let cases: Vec<_> = expected
            .events()
            .iter()
            .filter_map(|e| match e.kind {
                EventKind::FindingPublished { finding } => Some(finding),
                _ => None,
            })
            .collect();
        assert_eq!(
            cases,
            end.map(|escaped| if escaped {
                Finding::ExitConfirmed
            } else {
                Finding::AccessUnresolved
            })
            .as_slice()
        );
        let ordinary = good(&["inspect", "--save", path.to_str().unwrap(), "--actor", "4"]);
        let text = String::from_utf8(ordinary.stdout).unwrap();
        assert_eq!(text.contains("Civic Hall finding"), end.is_some());
        assert!(!text.contains("private testimony") && !text.contains("developer_about"));
    }
    std::fs::remove_dir_all(root).unwrap();
}
