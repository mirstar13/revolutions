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
    let (_, embedded) = page.split_once("id=\"campaign-data\">").unwrap();
    let (encoded, _) = embedded.split_once("</script>").unwrap();
    let data: serde_json::Value = serde_json::from_str(encoded).unwrap();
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
