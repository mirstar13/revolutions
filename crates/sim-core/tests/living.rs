use sim_core::*;

#[test]
fn embedded_manifest_and_levels_are_checked() {
    let world = campaign::velin_v3(42).unwrap();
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
    let mut world = campaign::velin_v3(42).unwrap();
    let actor = world.player_controller().character;
    let cross = |destination: &str, x, z| Command::Cross {
        connection: "workshop.stairs".into(),
        destination: destination.into(),
        at: YardPoint { x, z },
    };
    submit(
        &mut world,
        Command::Inventory {
            transfer: InventoryTransfer {
                action: InventoryAction::Take,
                item: ItemId(1),
                container: ContainerId(1),
            },
            at: YardPoint { x: -2680, z: 5100 },
        },
    )
    .unwrap();
    submit(
        &mut world,
        Command::ActivityContact {
            action: ActivityContact::Sprint { distance_cm: 1200 },
            at: YardPoint { x: 0, z: 690 },
        },
    )
    .unwrap();
    let carried = |w: &World| {
        w.snapshot(ViewContext::Actor(actor))
            .unwrap()
            .inventory
            .unwrap()
            .carried
            .unwrap()
            .id
    };
    let before = world.clone();
    assert!(submit(&mut world, cross("workshop.office", 0, 690)).is_err());
    assert!(submit(&mut world, cross("unknown", 420, 1010)).is_err());
    assert_eq!(before, world);
    submit(&mut world, cross("workshop.office", 420, 1010)).unwrap();
    assert_eq!(carried(&world), ItemId(1));
    assert_eq!(
        world.character_condition(actor),
        before.character_condition(actor)
    );
    let indoor = world.clone();
    assert!(
        submit(
            &mut world,
            Command::Transfer {
                recipient: PersonId(3),
                amount: 1
            }
        )
        .is_err()
    );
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
    assert_eq!(carried(&loaded), ItemId(1));
    assert_eq!(loaded.replay().unwrap(), loaded);
}

#[test]
fn pre_manifest_v3_uses_only_embedded_definitions() {
    let current = campaign::velin_v3(42).unwrap();
    let mut snapshot = serde_json::to_value(current).unwrap();
    let scenario = snapshot["scenario"].as_object_mut().unwrap();
    scenario.remove("campaign");
    scenario.remove("spatial");
    let mut legacy = World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).unwrap();
    assert!(legacy.campaign().is_none() && legacy.spatial_layout().is_none());
    assert!(legacy.appearance(PersonId(1)).is_none());
    legacy.advance(30).unwrap();
    assert_eq!(legacy, legacy.replay().unwrap());
    assert!(
        submit(
            &mut legacy,
            Command::Cross {
                connection: "workshop.stairs".into(),
                destination: "workshop.office".into(),
                at: YardPoint { x: 420, z: 1010 }
            }
        )
        .is_err()
    );
}

#[test]
fn court_stair_and_activity_replay() {
    let mut world = campaign::velin_v7(42).unwrap();
    let actor = world.player_controller().character;
    let stairs = || Command::Cross {
        connection: "court.stairs".into(),
        destination: "court.2".into(),
        at: YardPoint { x: -2820, z: 3800 },
    };
    assert!(submit(&mut world, stairs()).is_err());
    submit(
        &mut world,
        Command::Cross {
            connection: "court.entry".into(),
            destination: "court.1".into(),
            at: YardPoint { x: -2720, z: 4540 },
        },
    )
    .unwrap();
    submit(&mut world, stairs()).unwrap();
    let sprint = |x| Command::ActivityContact {
        action: ActivityContact::Sprint { distance_cm: 1200 },
        at: YardPoint { x, z: 4100 },
    };
    assert!(submit(&mut world, sprint(0)).is_err());
    submit(&mut world, sprint(-2620)).unwrap();
    assert!(world.character_condition(actor).unwrap().fatigue > 0);
    assert_eq!(world.space(actor), Some("court.2"));
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn clinic_fixture_rejects_street_contact_at_the_same_coordinates() {
    let mut world = campaign::velin_v7(42).unwrap();
    let test = || Command::Furniture {
        id: "clinic.waiting.bench".into(),
        action: FurnitureAction::LoadTest,
        at: YardPoint { x: -270, z: 2730 },
    };
    let before = world.clone();
    assert!(submit(&mut world, test()).is_err());
    assert_eq!(before, world);
    submit(
        &mut world,
        Command::Cross {
            connection: "clinic.entry".into(),
            destination: "clinic.intake".into(),
            at: YardPoint { x: -275, z: 2490 },
        },
    )
    .unwrap();
    submit(&mut world, test()).unwrap();
    assert_eq!(world.replay().unwrap(), world);
}
