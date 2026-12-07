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
