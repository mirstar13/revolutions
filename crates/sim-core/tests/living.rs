use sim_core::*;

#[test]
fn embedded_manifest_and_levels_are_checked() {
    let world = campaign::velin(42).unwrap();
    assert_eq!(world.campaign().unwrap().version, 3);
    let layout = world.spatial_layout().unwrap();
    let at = layout.workshop_desk.as_ref().unwrap().at;
    assert_eq!(
        layout.room_at(LocationId(2), at).unwrap().id,
        "clinic.street"
    );
    assert_eq!(
        layout.room_on(LocationId(2), 1, at).unwrap().building,
        "workshop"
    );
    assert!(layout.room_on(LocationId(1), 1, at).is_none());
    for (field, bad) in [
        ("/scenario/campaign/version", serde_json::json!(4)),
        ("/scenario/spatial/rooms/1/level", serde_json::json!(0)),
        (
            "/scenario/spatial/connections/0/ends/0/space",
            serde_json::json!("missing"),
        ),
        ("/scenario/exertion", serde_json::Value::Null),
        ("/scenario/social_profiles/version", serde_json::json!(2)),
    ] {
        let mut snapshot = serde_json::to_value(&world).unwrap();
        *snapshot.pointer_mut(field).unwrap() = bad;
        assert!(
            World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err(),
            "{field}"
        );
    }
}
