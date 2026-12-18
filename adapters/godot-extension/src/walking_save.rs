//! A camera pose is a local continuation only. It cannot change who is
//! controlled, select a floor, commit a crossing or decide inventory custody.
use serde_json::Value;
use sim_core::{Result, SpatialLayout, World};

fn valid_position(map: &SpatialLayout, room: &str, position: [f64; 3]) -> bool {
    let Some(geometry) = &map.geometry else {
        return false;
    };
    if position.iter().any(|v| !v.is_finite() || v.abs() > 100.0) {
        return false;
    }
    let [x, y, z] = position.map(|v| (v * 100.).round() as i32);
    let exterior = map.exterior.as_deref() == Some(room);
    let mut support = 0;
    let mut found = exterior;
    // The logical side is sticky within the same three-centimetre jamb
    // tolerance as the motion sample. A pose further across is inconsistent.
    for floor in &map.rooms {
        let Some(transform) = geometry.rooms.get(&floor.id) else {
            continue;
        };
        let [ox, oy, oz] = transform.origin;
        let sign = if transform.half_turn { -1 } else { 1 };
        let lx = (x - ox) * sign;
        let lz = (z - oz) * sign;
        if floor.id == room {
            if !(floor.min.x - 3..=floor.max.x + 3).contains(&lx)
                || !(floor.min.z - 3..=floor.max.z + 3).contains(&lz)
            {
                return false;
            }
            support = oy;
            found = true;
        } else if exterior
            && oy == 0
            && (floor.min.x + 3..floor.max.x - 2).contains(&lx)
            && (floor.min.z + 3..floor.max.z - 2).contains(&lz)
        {
            return false;
        }
    }
    for link in &map.connections {
        let a = &geometry.openings[&link.id];
        if a.run == 0 || (x - a.center[0]).abs() * 2 >= a.width {
            continue;
        }
        let down = (a.center[2] - z) * a.normal_z;
        if link.ends[0].space == room && (-3..=a.run).contains(&down) {
            support = a.center[1] * (a.run - down.max(0)) / a.run;
        }
        if link.ends[1].space == room && (3..a.run).contains(&down) {
            return false;
        }
    }
    found && (support - 20..=support + 125).contains(&y)
}

fn vector(data: &Value) -> Result<[f64; 3]> {
    let v: [f64; 3] = serde_json::from_value(data.clone()).map_err(|e| e.to_string())?;
    if v.iter().any(|n| !n.is_finite() || n.abs() > 100_000.) {
        return Err("invalid vector".into());
    }
    Ok(v)
}

fn body(map: &SpatialLayout, data: &Value, room: &str, check_floor: bool) -> Result<()> {
    let foot = vector(&data["feet"])?;
    if data["space"] != room
        || (check_floor && !valid_position(map, room, foot))
        || !data["yaw"].is_number()
    {
        return Err(format!("invalid saved position in {room}"));
    }
    vector(&data["velocity"])?;
    for (id, sample) in data["samples"]
        .as_object()
        .ok_or("missing motion samples")?
    {
        vector(sample)?;
        if !map
            .connections
            .iter()
            .any(|c| c.id == *id && c.ends.iter().any(|e| e.space == room))
        {
            return Err("sample outside saved floor".into());
        }
    }
    Ok(())
}

fn incident(data: &Value) -> Result<()> {
    for name in ["guard", "worker", "at"] {
        vector(&data[name])?;
    }
    for name in ["patrol", "heat", "alert", "stagger", "recovery", "lane"] {
        if !data[name].is_number() {
            return Err("invalid incident clock".into());
        }
    }
    for name in ["warning", "stowed", "walking"] {
        if !data[name].is_boolean() {
            return Err("invalid incident state".into());
        }
    }
    let cases = data["cases"].as_array().ok_or("missing incident props")?;
    if cases.len() != 2 || !matches!(data["held"].as_i64(), Some(-1..=1)) {
        return Err("invalid incident props".into());
    }
    for case in cases {
        for i in 0..3 {
            vector(&case[i])?;
        }
    }
    Ok(())
}

pub(super) fn check(world: &World, data: &str) -> Result<Value> {
    let state: Value = serde_json::from_str(data).map_err(|e| e.to_string())?;
    let map = world.spatial_layout().ok_or("no district")?;
    let actor = world.player_controller().character;
    if state["version"] != 1 || state["actor"] != actor.0 || map.geometry.is_none() {
        return Err("unavailable local save version or actor".into());
    }
    body(
        map,
        &state["player"],
        world.space(actor).ok_or("missing saved floor")?,
        true,
    )?;
    let partner = &state["partner"];
    if let Some(view) = world
        .snapshot(sim_core::ViewContext::Actor(actor))?
        .companion
    {
        let room = world
            .space(view.layout.resident)
            .ok_or("missing partner floor")?;
        body(map, partner, room, true)?;
        vector(&partner["last_step"])?;
        for p in partner["trail"]
            .as_array()
            .ok_or("missing companion trail")?
        {
            vector(p)?;
        }
    } else if !partner.as_object().is_some_and(|p| p.is_empty()) {
        return Err("unexpected companion".into());
    }
    if !state["pitch"]
        .as_f64()
        .is_some_and(|p| (-1.31..=1.0).contains(&p))
        || !state["third"].is_boolean()
        || !state["low"].is_boolean()
        || !state["elapsed"].is_number()
    {
        return Err("invalid presentation state".into());
    }
    // Door indices are part of the versioned local presentation format.
    for (name, count) in [
        ("clinic.intake", 2),
        ("court.1", 2),
        ("court.2", 1),
        ("workshop.office", 0),
        ("salt.house", 1),
    ] {
        let doors = state["doors"][name]
            .as_array()
            .ok_or("missing saved doors")?;
        if doors.len() != count
            || doors.iter().any(|d| {
                !d[0].is_boolean() || !d[1].as_f64().is_some_and(|f| (0.0..=1.0).contains(&f))
            })
        {
            return Err(format!("invalid door state for {name}"));
        }
    }
    let clock = world.routines().ok_or("no resident clock")?;
    for (id, agent) in state["agents"]
        .as_object()
        .ok_or("missing resident poses")?
    {
        let id = sim_core::PersonId(id.parse().map_err(|_| "invalid resident")?);
        let room = &clock
            .agents
            .get(&id)
            .ok_or("unexpected resident")?
            .position
            .space;
        // A scheduled body may already be on the receiving side awaiting
        // its next three-second observation. The approved itinerary wins.
        body(map, agent, room, false)?;
        for field in ["before", "after"] {
            if let Some(point) = agent.get(field) {
                vector(point)?;
            }
        }
    }
    incident(&state["shift"])?;
    Ok(state)
}
