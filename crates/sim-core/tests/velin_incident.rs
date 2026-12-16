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
    let mut w = campaign::velin(42).unwrap();
    assert!(w.shift_report(MIRA).unwrap().unwrap().report.is_none());
    assert!(!w.item_is_issued(MIRA, ItemId(211)));
    submit(&mut w, contact(Discover, NOTICE)).unwrap();
    let report = w.shift_report(MIRA).unwrap().unwrap();
    assert!(report.report.unwrap().contains("Mara"));
    assert!(report.local.is_none());
    submit(&mut w, cross("salt.house", QUAY)).unwrap();
    submit(&mut w, contact(Begin, SLIP)).unwrap();
    assert!(w.item_is_issued(MIRA, ItemId(211)));
    assert!(w.item_is_issued(ORRA, ItemId(212)));
    submit(&mut w, contact(Repelled, FLOOR)).unwrap();
    submit(&mut w, hit(211, FLOOR)).unwrap();
    submit(&mut w, contact(Escaped, SEAL)).unwrap();
    assert!(w.character_condition(ORRA).unwrap().strain > 0);
    assert_eq!(w.shift_report(MIRA).unwrap().unwrap().phase, Some(Escaped));
    submit(&mut w, cross("clinic.street", SLIP)).unwrap();
    assert_eq!(w.replay().unwrap(), w);
}
