use sim_core::*;

const MIRA: PersonId = PersonId(1);
const ORRA: PersonId = PersonId(102);
const MARA: PersonId = PersonId(103);
const QUAY: YardPoint = YardPoint { x: 3300, z: 4250 };
const SLIP: YardPoint = YardPoint { x: 0, z: 750 };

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

fn reject(w: &mut World, command: Command) {
    let before = w.canonical_bytes().unwrap();
    assert!(submit(w, command).is_err());
    assert_eq!(before, w.canonical_bytes().unwrap());
}

fn cross(destination: &str, at: YardPoint) -> Command {
    Command::Cross {
        connection: "quay.slip".into(),
        destination: destination.into(),
        at,
    }
}

#[test]
fn quay_connection_preserves_mira_and_the_previous_edition() {
    let mut old = campaign::velin_v5(42).unwrap();
    reject(&mut old, cross("salt.house", QUAY));
    assert_eq!(old.people().len(), 100);
    let mut w = campaign::velin_v6(42).unwrap();
    assert_eq!(w.campaign().unwrap().version, 6);
    assert_eq!(w.people().len(), 102);
    assert_eq!(w.routines(), old.routines());
    assert_eq!(w.locations()[&LocationId(101)].parent, Some(LocationId(5)));
    for (id, name) in [(ORRA, "Orra Dain"), (MARA, "Mara Tern")] {
        assert_eq!(w.people()[&id].name, name);
        assert!(w.appearance(id).is_some());
        assert_eq!(w.space(id), Some("salt.house"));
    }
    assert_eq!(w.appearance(MIRA), old.appearance(MIRA));
    reject(
        &mut w,
        cross(
            "salt.house",
            YardPoint {
                x: QUAY.x + 146,
                ..QUAY
            },
        ),
    );
    reject(&mut w, cross("clinic.street", SLIP));
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    assert_eq!(w.player_controller().character, MIRA);
    assert_eq!(w.space(MIRA), Some("salt.house"));
    reject(&mut w, cross("salt.house", QUAY));
    reject(&mut w, cross("clinic.street", QUAY));
    let mut restored = World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap();
    assert_eq!(w, restored);
    submit(&mut restored, cross("clinic.street", SLIP)).unwrap();
    assert_eq!(restored.space(MIRA), Some("clinic.street"));
    assert_eq!(restored.replay().unwrap(), restored);
}

#[test]
fn reject_edited_v6_sites_and_roles() {
    let w = campaign::velin_v6(42).unwrap();
    for (path, bad) in [
        (
            "/scenario/spatial/connections/4/ends/0/at/x",
            serde_json::json!(3301),
        ),
        ("/scenario/spatial/rooms/5/level", serde_json::json!(0)),
        ("/scenario/people/100/id", serde_json::json!(1)),
        (
            "/scenario/campaign/routines/buildings/salt.house",
            serde_json::json!(2),
        ),
    ] {
        let mut data = serde_json::to_value(&w).unwrap();
        *data.pointer_mut(path).unwrap() = bad;
        assert!(
            World::from_snapshot(&serde_json::to_vec(&data).unwrap()).is_err(),
            "{path}"
        );
    }
}

const SEAL: YardPoint = YardPoint { x: 0, z: -540 };
const FLOOR: YardPoint = YardPoint { x: 0, z: 120 };
const NOTICE: YardPoint = YardPoint { x: 525, z: 1820 };
fn contact(action: EncounterAction, at: YardPoint) -> Command {
    Command::Encounter {
        encounter: EncounterId(41),
        action,
        at,
    }
}
fn hit(item: u32, from: YardPoint) -> Command {
    Command::Furniture {
        id: "sluice.seal".into(),
        action: FurnitureAction::Induction {
            item: ItemId(item),
            from,
        },
        at: SEAL,
    }
}

#[test]
fn discovery_issue_and_escape() {
    use EncounterAction::*;
    let mut w = campaign::velin_v7(42).unwrap();
    assert!(w.shift_report(MIRA).unwrap().report.is_none());
    assert!(!w.item_is_issued(MIRA, ItemId(211)));
    submit(&mut w, contact(Discover, NOTICE)).unwrap();
    assert_eq!(w.events().last().unwrap().participants, [MIRA]);
    assert!(
        w.history(ViewContext::Actor(ORRA), Entity::Person(MIRA))
            .unwrap()
            .iter()
            .all(|e| !matches!(e.kind, EventKind::EncounterChanged { .. }))
    );
    let report = w.shift_report(MIRA).unwrap();
    assert!(report.report.unwrap().contains("Mara"));
    assert!(w.encounter_views(MIRA).unwrap().is_empty());
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    submit(&mut w, contact(Begin, SLIP)).unwrap();
    assert!(w.item_is_issued(MIRA, ItemId(211)));
    assert!(w.item_is_issued(ORRA, ItemId(212)));
    submit(&mut w, contact(Repelled, FLOOR)).unwrap();
    submit(&mut w, hit(211, FLOOR)).unwrap();
    submit(&mut w, contact(Escaped, SEAL)).unwrap();
    assert!(w.character_condition(ORRA).unwrap().strain > 0);
    assert_eq!(w.shift_report(MIRA).unwrap().phase, Some(Escaped));
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    assert_eq!(w.replay().unwrap(), w);
}

fn round_trip(w: &World) -> World {
    let restored = World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap();
    assert_eq!(&restored, w);
    assert_eq!(restored.replay().unwrap(), restored);
    restored
}

fn take(item: u32, container: u32, at: YardPoint) -> Command {
    Command::Inventory {
        transfer: InventoryTransfer {
            item: ItemId(item),
            container: ContainerId(container),
            action: InventoryAction::Take,
        },
        at,
    }
}

#[test]
fn rejects_remote_duplicate_or_unauthorized_contacts_atomically() {
    use EncounterAction::*;
    let mut w = campaign::velin_v7(42).unwrap();
    for bad in [
        contact(Discover, QUAY),
        contact(Begin, SLIP),
        contact(Repelled, FLOOR),
        take(211, 241, SLIP),
        hit(211, FLOOR),
    ] {
        reject(&mut w, bad);
    }
    submit(&mut w, contact(Discover, NOTICE)).unwrap();
    reject(&mut w, contact(Discover, NOTICE));
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    for bad in [
        contact(Discover, NOTICE),
        contact(Begin, FLOOR),
        contact(Overrun, FLOOR),
        contact(Escaped, SEAL),
        take(211, 241, SLIP),
        hit(211, FLOOR),
    ] {
        reject(&mut w, bad);
    }
    for actor in [ORRA, MARA, PersonId(2)] {
        let before = w.canonical_bytes().unwrap();
        let input = Envelope {
            id: w.next_command_id(),
            actor,
            command: contact(Begin, SLIP),
        };
        assert!(w.submit(Controller { character: actor }, input).is_err());
        assert_eq!(before, w.canonical_bytes().unwrap());
    }
    submit(&mut w, contact(Begin, SLIP)).unwrap();
    for bad in [
        contact(Begin, SLIP),
        contact(Escaped, SEAL),
        contact(Overrun, SLIP),
        contact(Repelled, QUAY),
        hit(212, FLOOR),
        hit(211, YardPoint { x: 751, z: 0 }),
        hit(211, QUAY),
        Command::Furniture {
            id: "sluice.seal".into(),
            action: FurnitureAction::LoadTest,
            at: SEAL,
        },
        Command::Furniture {
            id: "sluice.seal".into(),
            action: FurnitureAction::Induction {
                item: ItemId(211),
                from: FLOOR,
            },
            at: FLOOR,
        },
    ] {
        reject(&mut w, bad);
    }
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    reject(&mut w, contact(Repelled, FLOOR));
    reject(&mut w, hit(211, FLOOR));
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    submit(&mut w, contact(Repelled, FLOOR)).unwrap();
    reject(&mut w, contact(Escaped, SEAL));
    reject(&mut w, contact(Overrun, FLOOR));
    submit(&mut w, hit(211, FLOOR)).unwrap();
    reject(&mut w, hit(211, FLOOR));
    reject(&mut w, contact(Escaped, SLIP));
    submit(&mut w, contact(Escaped, SEAL)).unwrap();
    for bad in [
        contact(Escaped, SEAL),
        contact(Begin, SLIP),
        Command::Furniture {
            id: "sluice.seal".into(),
            action: FurnitureAction::Rebuild,
            at: SEAL,
        },
    ] {
        reject(&mut w, bad);
    }
    round_trip(&w);
}

#[test]
fn cannot_replace_or_fire_through_a_carried_load() {
    use EncounterAction::*;
    let mut w = campaign::velin_v7(42).unwrap();
    let mut in_progress = w.clone();
    submit(&mut in_progress, cross("salt.house", QUAY)).unwrap();
    submit(&mut in_progress, contact(Begin, SLIP)).unwrap();
    submit(&mut in_progress, cross("clinic.street", SLIP)).unwrap();
    for world in [&mut w, &mut in_progress] {
        submit(world, take(1, 1, YardPoint { x: -2680, z: 5100 })).unwrap();
        submit(world, cross("salt.house", QUAY)).unwrap();
        reject(world, contact(Begin, SLIP));
        reject(world, contact(Repelled, FLOOR));
        reject(world, hit(211, FLOOR));
        let snapshot = round_trip(world)
            .snapshot(ViewContext::Actor(MIRA))
            .unwrap();
        assert!(!snapshot.shift.unwrap().hands_free);
        assert_eq!(snapshot.inventory.unwrap().carried.unwrap().id, ItemId(1));
    }
    assert!(!w.item_is_issued(MIRA, ItemId(211)));
    assert!(in_progress.item_is_issued(MIRA, ItemId(211)));
}

#[test]
fn ignore_or_leave_an_unfinished_shift_without_stopping_the_district() {
    use EncounterAction::*;
    use routines::{Frame, INTERVALS};
    let mut ignored = campaign::velin_v7(42).unwrap();
    let mut active = ignored.clone();
    let mut previous = campaign::velin_v5(42).unwrap();
    submit(&mut active, cross("salt.house", QUAY)).unwrap();
    submit(&mut active, contact(Begin, SLIP)).unwrap();
    // An ordinary mounted day. No rostered worker is on this floor.
    for interval in 0..INTERVALS {
        active
            .step_routines(Frame {
                day: 0,
                interval,
                space: "salt.house".into(),
                samples: Default::default(),
            })
            .unwrap();
    }
    assert!(active.routine(PersonId(2)).unwrap().attended);
    assert!(active.routine(PersonId(3)).unwrap().attended);
    active.advance(1).unwrap();
    submit(&mut active, cross("clinic.street", SLIP)).unwrap();
    active.advance(6).unwrap();
    ignored.advance(7).unwrap();
    previous.advance(7).unwrap();
    assert_eq!(active.routines(), ignored.routines());
    assert_eq!(active.institutions(), ignored.institutions());
    assert_eq!(ignored.institutions(), previous.institutions());
    assert!(ignored.shift_report(MIRA).unwrap().report.is_none());
    assert!(
        active
            .events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Produced { .. })
                && e.participants.contains(&PersonId(2)))
    );
    assert!(active.events().iter().any(|e| matches!(
        e.kind,
        EventKind::Service { consumed: 1.., .. }
    ) && e.participants.contains(&PersonId(5))));
    assert!(
        active
            .events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::ShipmentArrived { .. }))
    );
    let mut w = round_trip(&active);
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    assert_eq!(w.shift_report(MIRA).unwrap().phase, Some(Begin));
    reject(&mut w, contact(Begin, SLIP));
    submit(&mut w, hit(211, FLOOR)).unwrap();
    submit(&mut w, contact(Overrun, FLOOR)).unwrap();
    let mut w = round_trip(&w);
    assert!(w.character_condition(MIRA).unwrap().strain > 0);
    assert!(w.snapshot(ViewContext::Actor(MIRA)).unwrap().furniture[0].broken);
    reject(&mut w, contact(Escaped, SEAL));
    reject(&mut w, contact(Begin, SLIP));
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    assert!(
        w.snapshot(ViewContext::Actor(MIRA))
            .unwrap()
            .furniture
            .iter()
            .all(|f| f.id != "sluice.seal")
    );
    round_trip(&w);
}

#[test]
fn overrun_changes_private_condition_and_allows_ordinary_clinic_recovery() {
    use EncounterAction::*;
    let mut w = campaign::velin_v7(42).unwrap();
    w.advance(4).unwrap();
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    submit(&mut w, contact(Begin, SLIP)).unwrap();
    submit(&mut w, contact(Overrun, FLOOR)).unwrap();
    let mut w = round_trip(&w);
    for id in [MIRA, ORRA, MARA, PersonId(7)] {
        let history = w
            .history(ViewContext::Actor(id), Entity::Person(MARA))
            .unwrap();
        let phases: Vec<_> = history
            .iter()
            .filter_map(|e| match e.kind {
                EventKind::EncounterChanged { action, .. } => {
                    assert_eq!(e.participants, [MIRA, ORRA, MARA]);
                    assert_eq!(e.location, LocationId(101));
                    assert!(e.developer_causes.is_none());
                    Some(action)
                }
                _ => None,
            })
            .collect();
        if id == PersonId(7) {
            assert!(phases.is_empty());
            assert!(w.snapshot(ViewContext::Actor(id)).unwrap().shift.is_none());
        } else {
            assert_eq!(phases, [Begin, Overrun]);
        }
        let view = w.snapshot(ViewContext::Actor(id)).unwrap();
        assert_eq!(
            view.people
                .iter()
                .find(|p| p.id == MIRA)
                .unwrap()
                .condition
                .is_some(),
            id == MIRA
        );
    }
    assert_eq!(w.character_condition(ORRA).unwrap().strain, 0);
    assert_eq!(w.character_condition(MIRA).unwrap().strain, 32);
    let aid = Command::ActivityContact {
        action: ActivityContact::FirstAid,
        at: YardPoint { x: 0, z: 2470 },
    };
    reject(&mut w, aid.clone());
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    let before = w.institutions()[&InstitutionId(1)].stock;
    submit(&mut w, aid).unwrap();
    assert_eq!(w.institutions()[&InstitutionId(1)].stock, before - 1);
    assert_eq!(w.character_condition(MIRA).unwrap().strain, 16);
    assert_eq!(w.shift_report(MIRA).unwrap().phase, Some(Overrun));
    round_trip(&w);
}

#[test]
fn neri_waits_at_a_recorded_quay_point_and_rejoins_only_on_order() {
    let neri = PersonId(7);
    let mut w = campaign::velin_v7(42).unwrap();
    let order = |action, at| Command::Companion {
        action,
        at,
        peer: at,
    };
    submit(
        &mut w,
        order(CompanionAction::Invite, YardPoint { x: -590, z: 2220 }),
    )
    .unwrap();
    reject(&mut w, cross("salt.house", QUAY));
    reject(
        &mut w,
        Command::CrossTogether {
            connection: "quay.slip".into(),
            destination: "salt.house".into(),
            at: QUAY,
            peer: QUAY,
        },
    );
    submit(&mut w, order(CompanionAction::Wait, QUAY)).unwrap();
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    reject(&mut w, order(CompanionAction::Follow, QUAY));
    assert_eq!(w.space(neri), Some("clinic.street"));
    let mut w = round_trip(&w);
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    let companion = w
        .snapshot(ViewContext::Actor(MIRA))
        .unwrap()
        .companion
        .unwrap();
    assert_eq!(companion.order, CompanionOrder::Waiting { at: QUAY });
    submit(&mut w, order(CompanionAction::Follow, QUAY)).unwrap();
    assert_eq!(
        w.snapshot(ViewContext::Actor(MIRA))
            .unwrap()
            .companion
            .unwrap()
            .order,
        CompanionOrder::Following
    );
    round_trip(&w);
}

#[test]
fn restores_only_verified_issue_damage_and_participant_records() {
    use EncounterAction::*;
    let mut w = campaign::velin_v7(42).unwrap();
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    submit(&mut w, contact(Begin, SLIP)).unwrap();
    submit(&mut w, hit(211, FLOOR)).unwrap();
    submit(&mut w, contact(Repelled, FLOOR)).unwrap();
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    let mut w = round_trip(&w);
    assert_eq!(
        w.snapshot(ViewContext::Actor(MIRA))
            .unwrap()
            .inventory
            .unwrap()
            .issued
            .len(),
        1
    );
    let history = w
        .history(
            ViewContext::Actor(PersonId(7)),
            Entity::Location(LocationId(101)),
        )
        .unwrap();
    assert!(
        history.is_empty(),
        "a waiting companion cannot see damage inside"
    );
    for id in [MIRA, ORRA, MARA] {
        let records = w
            .history(ViewContext::Actor(id), Entity::Location(LocationId(101)))
            .unwrap();
        assert_eq!(records.len(), 3);
        assert!(matches!(
            records[1].kind,
            EventKind::FurnitureChanged { .. }
        ));
    }
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    assert_eq!(w.encounter_views(MIRA).unwrap()[0].phase, Some(Repelled));
    assert!(w.snapshot(ViewContext::Actor(MIRA)).unwrap().furniture[0].broken);
    submit(&mut w, contact(Escaped, SEAL)).unwrap();
    let data = serde_json::to_value(&w).unwrap();
    let mut leaked = data.clone();
    let damage = leaked["events"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|e| e["kind"].get("FurnitureChanged").is_some())
        .unwrap();
    damage["audience"] = serde_json::json!("Public");
    assert!(World::from_snapshot(&serde_json::to_vec(&leaked).unwrap()).is_err());
    for (path, bad) in [
        ("/inventory/places/211", serde_json::json!({"Issued":102})),
        ("/broken_furniture", serde_json::json!([])),
        (
            "/scenario/encounters/0/shift/safe/x",
            serde_json::json!(-99),
        ),
        ("/scenario/encounters/0/witness", serde_json::json!(7)),
        (
            "/scenario/inventory/items/3/initial_container",
            serde_json::json!(1),
        ),
        (
            "/scenario/furniture/1/space",
            serde_json::json!("clinic.intake"),
        ),
    ] {
        let mut edited = data.clone();
        assert_ne!(edited.pointer(path), Some(&bad));
        *edited.pointer_mut(path).unwrap() = bad;
        assert!(
            World::from_snapshot(&serde_json::to_vec(&edited).unwrap()).is_err(),
            "{path}"
        );
    }
}
