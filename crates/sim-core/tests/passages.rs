use sim_core::*;

fn send(world: &mut World, command: Command) -> Result<Receipt> {
    let c = world.player_controller();
    world.submit(
        c,
        Envelope {
            id: world.next_command_id(),
            actor: c.character,
            command,
        },
    )
}

fn reject(world: &mut World, command: Command) {
    let before = world.canonical_bytes().unwrap();
    assert!(send(world, command).is_err());
    assert_eq!(before, world.canonical_bytes().unwrap());
}

fn clinic(a: [i32; 3], b: [i32; 3]) -> Command {
    Command::Passage(Passage {
        connection: "clinic.entry".into(),
        before: a,
        after: b,
        follower: false,
    })
}

#[test]
fn directional_sweep_validates_floor_span_source_and_replay() {
    let mut w = campaign::velin(42).unwrap();
    assert_eq!(w.campaign().unwrap().version, 8);
    let at = YardPoint { x: 0, z: 2590 };
    reject(
        &mut w,
        Command::Cross {
            connection: "clinic.entry".into(),
            destination: "clinic.intake".into(),
            at: YardPoint { x: -275, z: 2490 },
        },
    );
    reject(
        &mut w,
        Command::District {
            action: DistrictAction::AskClinic,
            at,
        },
    );
    for (a, b) in [
        ([-275, 0, 2610], [-275, 0, 2590]),
        ([-275, 0, 2599], [-275, 0, 2601]),
        ([-275, 320, 2590], [-275, 320, 2610]),
        ([-150, 0, 2590], [-150, 0, 2610]),
        ([-275, 0, 2300], [-275, 0, 2610]),
        ([i32::MIN, 0, 2595], [i32::MAX, 0, 2603]),
    ] {
        reject(&mut w, clinic(a, b));
    }
    let enter = clinic([-290, 0, 2560], [-240, 10, 2620]);
    send(&mut w, enter.clone()).unwrap();
    reject(&mut w, enter);
    assert_eq!(w.space(PersonId(1)), Some("clinic.intake"));
    send(
        &mut w,
        Command::District {
            action: DistrictAction::AskClinic,
            at,
        },
    )
    .unwrap();
    send(&mut w, clinic([-275, 0, 2604], [-275, 0, 2597])).unwrap();
    assert_eq!(w.space(PersonId(1)), Some("clinic.street"));
    assert_eq!(w, w.replay().unwrap());
    let mut previous = campaign::velin_v7(42).unwrap();
    reject(&mut previous, clinic([-275, 0, 2590], [-275, 0, 2610]));
    let mut bad: serde_json::Value = serde_json::from_slice(&w.canonical_bytes().unwrap()).unwrap();
    bad["scenario"]["spatial"]["geometry"]["openings"]["clinic.entry"]["center"][1] = 100.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&bad).unwrap()).is_err());
}
