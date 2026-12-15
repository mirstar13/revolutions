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

fn submit(w: &mut World, command: Command) -> Result<Receipt> {
    let c = w.player_controller();
    w.submit(
        c,
        Envelope {
            actor: c.character,
            id: w.next_command_id(),
            command,
        },
    )
}

#[test]
fn crossings_validate_contact_and_reconstruct_presence() {
    let mut world = campaign::velin(42).unwrap();
    let actor = world.player_controller().character;
    let cross = |destination: &str, x, z| Command::Cross {
        connection: "workshop.stairs".into(),
        destination: destination.into(),
        at: YardPoint { x, z },
    };
    let before = world.clone();
    assert!(submit(&mut world, cross("workshop.office", 0, 690)).is_err());
    assert!(submit(&mut world, cross("unknown", 420, 1010)).is_err());
    assert_eq!(before, world);
    submit(&mut world, cross("workshop.office", 420, 1010)).unwrap();
    let indoor = world.clone();
    assert!(submit(&mut world, cross("workshop.office", 420, 1010)).is_err());
    assert!(
        submit(
            &mut world,
            Command::Workshop {
                action: WorkshopAction::PackBatch,
                at: YardPoint { x: 890, z: 1880 }
            }
        )
        .is_err()
    );
    assert!(
        submit(
            &mut world,
            Command::ActivityContact {
                action: ActivityContact::FirstAid,
                at: YardPoint { x: 0, z: 2470 }
            }
        )
        .is_err()
    );
    assert_eq!(world, indoor);
    submit(
        &mut world,
        Command::Workshop {
            action: WorkshopAction::ClaimShift,
            at: YardPoint { x: 660, z: 1250 },
        },
    )
    .unwrap();
    world.advance(2).unwrap();
    let mut bad = serde_json::to_value(&world).unwrap();
    bad["interiors"] = serde_json::json!({});
    assert!(World::from_snapshot(&serde_json::to_vec(&bad).unwrap()).is_err());
    let mut loaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world, loaded);
    assert_eq!(loaded.space(actor), Some("workshop.office"));
    submit(&mut loaded, cross("clinic.street", 660, 1410)).unwrap();
    assert_eq!(loaded.space(actor), Some("clinic.street"));
    assert_eq!(loaded.replay().unwrap(), loaded);
}
