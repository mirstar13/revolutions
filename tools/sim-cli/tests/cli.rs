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
