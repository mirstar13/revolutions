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

fn walk(link: &str, before: [i32; 3], after: [i32; 3]) -> Command {
    Command::Passage(Passage {
        connection: link.into(),
        before,
        after,
        follower: false,
    })
}

#[test]
fn the_pavement_below_a_flight_is_not_its_landing_or_desk() {
    let mut w = campaign::velin(42).unwrap();
    let claim = Command::Workshop {
        action: WorkshopAction::ClaimShift,
        at: YardPoint { x: 660, z: 1130 },
    };
    reject(&mut w, claim.clone());
    reject(
        &mut w,
        walk("workshop.stairs", [425, 0, 1106], [425, 0, 1094]),
    );
    reject(
        &mut w,
        walk("court.stairs", [-2820, 316, 3746], [-2820, 320, 3734]),
    );
    send(
        &mut w,
        walk("workshop.stairs", [425, 316, 1106], [425, 320, 1094]),
    )
    .unwrap();
    send(&mut w, claim).unwrap();
    send(
        &mut w,
        walk("workshop.stairs", [425, 320, 1094], [425, 316, 1106]),
    )
    .unwrap();
    send(
        &mut w,
        walk("court.entry", [-2820, 0, 4466], [-2820, 0, 4454]),
    )
    .unwrap();
    reject(
        &mut w,
        walk("court.stairs", [-2820, 0, 3746], [-2820, 0, 3734]),
    );
    send(
        &mut w,
        walk("court.stairs", [-2820, 316, 3746], [-2820, 320, 3734]),
    )
    .unwrap();
    reject(
        &mut w,
        walk("court.entry", [-2820, 0, 4454], [-2820, 0, 4466]),
    );
    send(
        &mut w,
        walk("court.stairs", [-2820, 320, 3734], [-2820, 316, 3746]),
    )
    .unwrap();
    send(
        &mut w,
        walk("court.entry", [-2820, 0, 4454], [-2820, 0, 4466]),
    )
    .unwrap();
    assert_eq!(w.space(PersonId(1)), Some("clinic.street"));
    assert_eq!(w, w.replay().unwrap());
}

#[test]
fn the_slip_needs_an_explicit_wait_and_the_inside_desk_needs_a_separate_issue() {
    let mut w = campaign::velin(42).unwrap();
    let mira = PersonId(1);
    let at = YardPoint { x: 3300, z: 4169 };
    let order = |action, at| Command::Companion {
        action,
        at,
        peer: at,
    };
    let enter = walk("quay.slip", [3300, 0, 4118], [3300, 0, 4102]);
    let exit = walk("quay.slip", [3300, 0, 4102], [3300, 0, 4118]);
    let issue = |z| Command::Encounter {
        encounter: EncounterId(41),
        action: EncounterAction::Begin,
        at: YardPoint { x: 0, z },
    };
    assert!(w.encounter_views(mira).unwrap().is_empty());
    assert!(w.shift_scenery(PersonId(4)).is_none());
    assert!(w.shift_report(mira).unwrap().report.is_none());
    send(
        &mut w,
        order(CompanionAction::Invite, YardPoint { x: -590, z: 2220 }),
    )
    .unwrap();
    reject(&mut w, enter.clone());
    send(&mut w, order(CompanionAction::Wait, at)).unwrap();
    reject(&mut w, issue(750));
    send(&mut w, enter.clone()).unwrap();
    assert_eq!(w.space(PersonId(7)), Some("clinic.street"));
    assert_eq!(w.shift_report(mira).unwrap().phase, None);
    reject(&mut w, issue(1300));
    reject(&mut w, order(CompanionAction::Follow, at));
    send(&mut w, issue(750)).unwrap();
    send(&mut w, exit.clone()).unwrap();
    assert_eq!(
        w.shift_report(mira).unwrap().phase,
        Some(EncounterAction::Begin)
    );
    send(&mut w, enter).unwrap();
    reject(&mut w, issue(750));
    send(&mut w, exit).unwrap();
    send(&mut w, order(CompanionAction::Follow, at)).unwrap();
    assert_eq!(w, w.replay().unwrap());
}

#[test]
fn a_follower_can_lag_and_wait_but_cannot_be_called_through_a_wall() {
    let mut w = campaign::velin(42).unwrap();
    let mira = PersonId(1);
    let neri = PersonId(7);
    let contact = |action, at| Command::Companion {
        action,
        at,
        peer: at,
    };
    let post = YardPoint { x: -590, z: 2220 };
    let reception = YardPoint { x: 0, z: 2580 };
    let follower = |enter| {
        let (a, b) = ([-275, 0, 2590], [-275, 0, 2610]);
        Command::Passage(Passage {
            connection: "clinic.entry".into(),
            before: if enter { a } else { b },
            after: if enter { b } else { a },
            follower: true,
        })
    };
    reject(&mut w, follower(true));
    send(&mut w, contact(CompanionAction::Invite, post)).unwrap();
    send(&mut w, clinic([-275, 0, 2590], [-275, 0, 2610])).unwrap();
    assert_eq!(w.space(mira), Some("clinic.intake"));
    assert_eq!(w.space(neri), Some("clinic.street"));
    reject(&mut w, contact(CompanionAction::Wait, reception));
    assert!(w.companion_dialogue(mira, reception, reception).is_err());
    send(&mut w, follower(true)).unwrap();
    reject(&mut w, follower(true));
    assert!(w.companion_dialogue(mira, reception, reception).is_ok());
    send(&mut w, contact(CompanionAction::Wait, reception)).unwrap();
    reject(&mut w, follower(false));
    send(&mut w, clinic([-275, 0, 2610], [-275, 0, 2590])).unwrap();
    reject(&mut w, contact(CompanionAction::Follow, reception));
    assert_eq!(w.space(neri), Some("clinic.intake"));
    assert_eq!(w, w.replay().unwrap());
    // An order arriving after the recorded follower sweep does not
    // retroactively authorize that sweep, even with valid final presence.
    let mut snapshot: serde_json::Value =
        serde_json::from_slice(&w.canonical_bytes().unwrap()).unwrap();
    let commands = snapshot["accepted"].as_array_mut().unwrap();
    commands.swap(3, 4);
    for (i, c) in commands.iter_mut().enumerate() {
        c["envelope"]["id"] = (i + 1).into();
    }
    assert!(World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err());
}

#[test]
fn narrow_band_sidestep_still_requires_both_feet_inside_the_aperture() {
    let mut w = campaign::velin(42).unwrap();
    reject(&mut w, clinic([-375, 0, 2597], [-200, 0, 2603]));
    reject(&mut w, clinic([-350, 0, 2570], [-200, 0, 2620]));
    send(&mut w, clinic([-345, 0, 2597], [-205, 0, 2604])).unwrap();
    assert_eq!(w, w.replay().unwrap());
}
