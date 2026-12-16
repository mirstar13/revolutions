use serde_json::Value;
use sim_core::{Result, ViewContext, World};
use std::{fs::OpenOptions, io::Write, path::Path};

pub(crate) fn render(world: &World) -> Result<String> {
    let mut data = serde_json::json!({
        "snapshot": world.snapshot(ViewContext::Developer)?,
        "events": world.events(),
        "legends": world.developer_legends(),
        "digest": world.digest()?,
    });
    // Keep individual plans in the privileged report only. A save has no
    // mounted Godot scene, so local tier and path status are not inferred.
    if let Some(clock) = world.routines() {
        let mut agents = serde_json::Map::new();
        for (&id, activity) in &clock.agents {
            agents.insert(
                id.0.to_string(),
                serde_json::json!({
                    "activity": activity,
                    "goal": world.goal(id)?,
                    "offstage_cm": activity.offstage_cm(),
                    "case": world.held_case(id),
                }),
            );
        }
        data["residents"] = serde_json::json!({
            "interval": clock.interval, "intervals": sim_core::routines::INTERVALS, "agents": agents
        });
    }
    preserve_large_integers(&mut data);
    // JSON in a script data node must not be able to close the node from campaign text.
    Ok(include_str!("inspector/page.html")
        .replace(
            "/* INSPECTOR_STYLES */",
            include_str!("inspector/style.css"),
        )
        .replace("// INSPECTOR_SCRIPT", include_str!("inspector/table.js"))
        .replace(
            "<!-- CAMPAIGN_DATA -->",
            &data.to_string().replace('<', "\\u003c"),
        ))
}

pub fn write(world: &World, out: &Path) -> Result<()> {
    let page = render(world)?;
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(out)
        .map_err(|error| format!("create developer report at {}: {error}", out.display()))?;
    file.write_all(page.as_bytes())
        .map_err(|error| format!("write developer report at {}: {error}", out.display()))
}

fn preserve_large_integers(value: &mut Value) {
    // Balances and inventories use u64 in the core. Keep the full decimal form for display.
    const MAX_SAFE_INTEGER: u64 = (1 << 53) - 1;
    match value {
        Value::Number(number) if number.as_u64().is_some_and(|n| n > MAX_SAFE_INTEGER) => {
            *value = Value::String(number.to_string());
        }
        Value::Array(values) => values.iter_mut().for_each(preserve_large_integers),
        Value::Object(fields) => fields.values_mut().for_each(preserve_large_integers),
        _ => {}
    }
}
