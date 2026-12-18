use sim_core::*;
use std::{
    path::PathBuf,
    sync::atomic::{AtomicU64, Ordering},
};
static NEXT: AtomicU64 = AtomicU64::new(0);
fn path() -> PathBuf {
    std::env::temp_dir().join(format!(
        "revolution-store-{}-{}.db",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ))
}
fn world() -> World {
    World::new(
        Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).unwrap(),
        42,
    )
    .unwrap()
}
#[test]
fn t02_t15_sqlite_continuation_replay_and_repeatable_save() {
    let path = path();
    let mut uninterrupted = world();
    uninterrupted.advance(1).unwrap();
    sim_store::save(&path, &uninterrupted).unwrap();
    let mut resumed = sim_store::load(&path).unwrap();
    uninterrupted.advance(59).unwrap();
    resumed.advance(59).unwrap();
    assert_eq!(resumed, uninterrupted);
    sim_store::save(&path, &resumed).unwrap();
    sim_store::save(&path, &resumed).unwrap();
    assert_eq!(
        sim_store::load(&path).unwrap().replay().unwrap(),
        uninterrupted
    );
    std::fs::remove_file(path).unwrap();
}
#[test]
fn t15_bad_versions_corrupt_history_and_partial_transactions_are_rejected() {
    let path = path();
    let mut w = world();
    w.advance(3).unwrap();
    sim_store::save(&path, &w).unwrap();
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("PRAGMA user_version=999").unwrap();
    assert!(sim_store::load(&path).unwrap_err().contains("unsupported"));
    let before = std::fs::read(&path).unwrap();
    assert!(sim_store::save(&path, &w).is_err());
    assert_eq!(std::fs::read(&path).unwrap(), before);
    db.execute_batch("PRAGMA user_version=1; CREATE TRIGGER deny_insert BEFORE INSERT ON events BEGIN SELECT RAISE(ABORT, 'injected failure'); END;").unwrap();
    let original = w.clone();
    w.advance(2).unwrap();
    assert!(sim_store::save(&path, &w).is_err());
    assert_eq!(sim_store::load(&path).unwrap(), original); // snapshot and indexes rolled back together
    db.execute_batch("DROP TRIGGER deny_insert; DELETE FROM events WHERE id=2;")
        .unwrap();
    assert!(
        sim_store::load(&path)
            .unwrap_err()
            .contains("count mismatch")
    );
    drop(db);
    std::fs::remove_file(path).unwrap();
}
#[test]
fn t15_unrelated_database_and_checksum_corruption_are_not_overwritten() {
    let path = path();
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch(
        "CREATE TABLE user_data (value TEXT); INSERT INTO user_data VALUES ('preserve');",
    )
    .unwrap();
    assert!(
        sim_store::save(&path, &world())
            .unwrap_err()
            .contains("unrecognized")
    );
    drop(db);
    std::fs::remove_file(&path).unwrap();
    sim_store::save(&path, &world()).unwrap();
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute("UPDATE metadata SET digest='invalid'", [])
        .unwrap();
    assert!(sim_store::load(&path).unwrap_err().contains("checksum"));
    drop(db);
    std::fs::remove_file(path).unwrap();
}

#[test]
fn local_state_and_indexes_roll_back_together_on_an_interrupted_write() {
    let path = path();
    let w = campaign::velin(42).unwrap();
    let before = r#"{"version":1,"feet":[0,0,690]}"#;
    sim_store::save_with_presentation(&path, &w, Some(before)).unwrap();
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("CREATE TRIGGER stop_local BEFORE INSERT ON presentation BEGIN SELECT RAISE(ABORT, 'cut power'); END;").unwrap();
    let mut later = w.clone();
    later.advance(1).unwrap();
    assert!(
        sim_store::save_with_presentation(&path, &later, Some("{}"))
            .unwrap_err()
            .contains("cut power")
    );
    let (again, local) = sim_store::load_with_presentation(&path).unwrap();
    assert_eq!(again.replay().unwrap(), w);
    assert_eq!(local.as_deref(), Some(before));
    db.execute_batch("DROP TRIGGER stop_local;").unwrap();
    sim_store::save(&path, &later).unwrap();
    assert_eq!(
        sim_store::load_with_presentation(&path).unwrap(),
        (later, None)
    );
    sim_store::save_with_presentation(&path, &w, Some(before)).unwrap();
    db.execute("UPDATE presentation SET data='{}'", []).unwrap();
    assert!(
        sim_store::load(&path)
            .unwrap_err()
            .contains("local state checksum")
    );
    assert!(sim_store::save(&path, &w).is_err());
    drop(db);
    std::fs::remove_file(path).unwrap();
}
