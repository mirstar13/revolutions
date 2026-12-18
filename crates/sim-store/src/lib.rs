//! Transactional SQLite adapter. The simulation core has no SQLite dependency.
use rusqlite::{Connection, params};
use sha2::{Digest, Sha256};
use sim_core::{Result, SCHEMA, World};
use std::path::Path;

pub fn save(path: impl AsRef<Path>, world: &World) -> Result<()> {
    save_with_presentation(path, world, None)
}

// Optional local frontend state has its own checksum, bound to the exact
// strategic snapshot. It is never a replay input or part of World::digest.
fn checksum(digest: &str, data: &str) -> String {
    format!(
        "{:x}",
        Sha256::new()
            .chain_update(digest)
            .chain_update(data)
            .finalize()
    )
}

pub fn save_with_presentation(
    path: impl AsRef<Path>,
    world: &World,
    presentation: Option<&str>,
) -> Result<()> {
    if presentation.is_some_and(|data| data.len() > 65536) {
        return Err("local state too large".into());
    }
    world.validate()?;
    let bytes = world.canonical_bytes()?;
    let digest = world.digest()?;
    let mut db = Connection::open(path.as_ref()).map_err(|e| e.to_string())?;
    let version: i64 = db
        .query_row("PRAGMA user_version", [], |r| r.get(0))
        .map_err(|e| e.to_string())?;
    if version != 0 && version != i64::from(SCHEMA) {
        return Err("unsupported database version; save left unchanged".into());
    }
    let tables: i64 = db
        .query_row(
            "SELECT count(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
            [],
            |r| r.get(0),
        )
        .map_err(|e| e.to_string())?;
    if version == 0 && tables != 0 {
        return Err("refusing to overwrite an unrecognized database".into());
    }
    if version == i64::from(SCHEMA) {
        // Validate existing data before replacing it; unsupported/corrupt saves are preserved.
        load(path.as_ref())?;
    }
    let tx = db.transaction().map_err(|e| e.to_string())?;
    tx.execute_batch("CREATE TABLE IF NOT EXISTS metadata (id INTEGER PRIMARY KEY CHECK(id=1), schema INTEGER NOT NULL, content_hash TEXT NOT NULL, digest TEXT NOT NULL); CREATE TABLE IF NOT EXISTS snapshots (id INTEGER PRIMARY KEY CHECK(id=1), data BLOB NOT NULL); CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY, tick INTEGER NOT NULL, data TEXT NOT NULL); CREATE TABLE IF NOT EXISTS commands (id INTEGER PRIMARY KEY, data TEXT NOT NULL);").map_err(|e|e.to_string())?;
    tx.execute(
        "INSERT OR REPLACE INTO metadata VALUES (1,?1,?2,?3)",
        params![SCHEMA, world.content_digest()?, digest],
    )
    .map_err(|e| e.to_string())?;
    tx.execute(
        "INSERT OR REPLACE INTO snapshots VALUES (1,?1)",
        params![bytes],
    )
    .map_err(|e| e.to_string())?;
    tx.execute("DELETE FROM events", [])
        .map_err(|e| e.to_string())?;
    for event in world.events() {
        tx.execute(
            "INSERT INTO events VALUES (?1,?2,?3)",
            params![
                event.id.0,
                i64::try_from(event.tick).map_err(|_| "tick exceeds SQLite integer range")?,
                serde_json::to_string(event).map_err(|e| e.to_string())?
            ],
        )
        .map_err(|e| e.to_string())?;
    }
    // The full ordered input log (including origin) is inside the versioned snapshot.
    // A JSON extraction retains an independently inspectable SQL command index.
    let value: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes()?).map_err(|e| e.to_string())?;
    tx.execute("DELETE FROM commands", [])
        .map_err(|e| e.to_string())?;
    for (index, command) in value["accepted"]
        .as_array()
        .ok_or("missing accepted log")?
        .iter()
        .enumerate()
    {
        tx.execute(
            "INSERT INTO commands VALUES (?1,?2)",
            params![
                i64::try_from(index + 1)
                    .map_err(|_| "command index exceeds SQLite integer range")?,
                command.to_string()
            ],
        )
        .map_err(|e| e.to_string())?;
    }
    if presentation.is_some() {
        tx.execute_batch("CREATE TABLE IF NOT EXISTS presentation (id INTEGER PRIMARY KEY CHECK(id=1), checksum TEXT NOT NULL, data TEXT NOT NULL);").map_err(|e|e.to_string())?;
    }
    if let Some(data) = presentation {
        tx.execute(
            "INSERT OR REPLACE INTO presentation VALUES (1,?1,?2)",
            params![checksum(&digest, data), data],
        )
        .map_err(|e| e.to_string())?;
    } else if tx
        .table_exists(None, "presentation")
        .map_err(|e| e.to_string())?
    {
        // A subsequent CLI save has no physical continuation.
        tx.execute("DELETE FROM presentation", [])
            .map_err(|e| e.to_string())?;
    }
    tx.pragma_update(None, "user_version", SCHEMA)
        .map_err(|e| e.to_string())?;
    tx.commit().map_err(|e| e.to_string())
}
pub fn load(path: impl AsRef<Path>) -> Result<World> {
    load_with_presentation(path).map(|(world, _)| world)
}

pub fn load_with_presentation(path: impl AsRef<Path>) -> Result<(World, Option<String>)> {
    use rusqlite::OptionalExtension;
    let mut connection =
        Connection::open_with_flags(path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY)
            .map_err(|e| format!("open save: {e}"))?;
    let db = connection.transaction().map_err(|e| e.to_string())?;
    let version: u32 = db
        .query_row("PRAGMA user_version", [], |r| r.get(0))
        .map_err(|e| e.to_string())?;
    if version != SCHEMA {
        return Err("unsupported database version".into());
    }
    let (schema, content, digest): (u32, String, String) = db
        .query_row(
            "SELECT schema,content_hash,digest FROM metadata WHERE id=1",
            [],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
        )
        .map_err(|e| e.to_string())?;
    if schema != SCHEMA {
        return Err("unsupported metadata schema".into());
    }
    let bytes: Vec<u8> = db
        .query_row("SELECT data FROM snapshots WHERE id=1", [], |r| r.get(0))
        .map_err(|e| e.to_string())?;
    let world = World::from_snapshot(&bytes)?;
    if world.digest()? != digest || world.content_digest()? != content {
        return Err("save checksum/content mismatch".into());
    }
    let mut statement = db
        .prepare("SELECT id,tick,data FROM events ORDER BY id")
        .map_err(|e| e.to_string())?;
    let rows = statement
        .query_map([], |r| {
            Ok((
                r.get::<_, u32>(0)?,
                r.get::<_, i64>(1)?,
                r.get::<_, String>(2)?,
            ))
        })
        .map_err(|e| e.to_string())?;
    let indexed: Vec<_> = rows
        .collect::<rusqlite::Result<_>>()
        .map_err(|e| e.to_string())?;
    if indexed.len() != world.events().len() {
        return Err("history index count mismatch".into());
    }
    for ((id, tick, data), event) in indexed.iter().zip(world.events()) {
        if *id != event.id.0
            || u64::try_from(*tick).ok() != Some(event.tick)
            || *data != serde_json::to_string(event).map_err(|e| e.to_string())?
        {
            return Err("history index mismatch".into());
        }
    }
    let mut statement = db
        .prepare("SELECT data FROM commands ORDER BY id")
        .map_err(|e| e.to_string())?;
    let rows = statement
        .query_map([], |r| r.get::<_, String>(0))
        .map_err(|e| e.to_string())?;
    let commands: Vec<String> = rows
        .collect::<rusqlite::Result<_>>()
        .map_err(|e| e.to_string())?;
    let snapshot: serde_json::Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
    if commands
        != snapshot["accepted"]
            .as_array()
            .ok_or("missing command log")?
            .iter()
            .map(|c| c.to_string())
            .collect::<Vec<_>>()
    {
        return Err("command index mismatch".into());
    }
    let local: Option<(String, String)> = if db
        .table_exists(None, "presentation")
        .map_err(|e| e.to_string())?
    {
        db.query_row(
            "SELECT checksum,data FROM presentation WHERE id=1",
            [],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()
        .map_err(|e| e.to_string())?
    } else {
        None
    };
    if let Some((sum, data)) = &local
        && (data.len() > 65536 || *sum != checksum(&digest, data))
    {
        return Err("local state checksum mismatch".into());
    }
    Ok((world, local.map(|(_, data)| data)))
}
