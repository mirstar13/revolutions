use sim_core::*;

#[test]
fn signals_require_issued_equipment_matching_round_and_bounded_contacts() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml"))
        .unwrap()
        .with_inventory(
            InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
                .unwrap(),
        )
        .unwrap();
    let mut world = World::new(source, 1).unwrap();
    world.bind_local_player().unwrap();
    let player = world.player_controller().character;
    let def = world
        .encounter_views(player)
        .unwrap()
        .into_iter()
        .find(|r| r.definition.signal.is_some())
        .unwrap()
        .definition
        .clone();
    let send = |w: &mut World, action, at| {
        w.submit(
            w.player_controller(),
            Envelope {
                id: w.next_command_id(),
                actor: player,
                command: Command::Encounter {
                    encounter: def.id,
                    action,
                    at,
                },
            },
        )
    };
    let round = |w: &World| {
        w.encounter_views(player)
            .unwrap()
            .into_iter()
            .find_map(|r| r.score)
            .unwrap()
            .round
    };
    send(&mut world, EncounterAction::Begin, def.desk).unwrap();
    let first = round(&world);
    let tag = |round, beat, recipient, emitter| EncounterAction::Tag {
        round,
        beat,
        recipient,
        emitter,
    };
    let before = world.clone();
    for invalid in [
        tag(first, 2, def.helper, ItemId(151)),
        tag(first, 1, PersonId(105), ItemId(151)),
        tag(first, 1, def.helper, ItemId(101)),
        tag(first, 1, player, ItemId(151)),
    ] {
        assert!(send(&mut world, invalid, def.station).is_err());
    }
    assert!(
        send(
            &mut world,
            tag(first, 1, def.helper, ItemId(151)),
            YardPoint { x: 0, z: 0 }
        )
        .is_err()
    );
    assert_eq!(before, world);
    for beat in 1..=3 {
        send(
            &mut world,
            tag(first, beat, def.helper, ItemId(151)),
            def.station,
        )
        .unwrap();
    }
    assert!(
        send(
            &mut world,
            tag(first, 4, def.helper, ItemId(152)),
            def.station
        )
        .is_err()
    );
    assert!(world.character_condition(def.helper).unwrap().fatigue > 0);
    send(&mut world, EncounterAction::Begin, def.desk).unwrap();
    let second = round(&world);
    assert_ne!(first, second);
    assert!(
        send(
            &mut world,
            tag(first, 1, def.helper, ItemId(151)),
            def.station
        )
        .is_err()
    );
    for beat in 1..=3 {
        send(
            &mut world,
            tag(second, beat, player, ItemId(153)),
            def.station,
        )
        .unwrap();
    }
    assert!(world.character_condition(player).unwrap().incapacitated());
    let restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world, restored.replay().unwrap());
}

#[test]
fn team_round_has_an_issued_partner_and_private_three_person_history() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml"))
        .unwrap()
        .with_inventory(
            InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
                .unwrap(),
        )
        .unwrap();
    let mut world = World::new(source, 1).unwrap();
    let player = world.player_controller().character;
    let def = world
        .encounter_views(player)
        .unwrap()
        .into_iter()
        .find(|r| r.definition.signal.is_some())
        .unwrap()
        .definition
        .clone();
    let partner = def.signal.unwrap().partner.unwrap();
    let play = |world: &mut World, action, at| {
        world.submit(
            world.player_controller(),
            Envelope {
                id: world.next_command_id(),
                actor: player,
                command: Command::Encounter {
                    encounter: def.id,
                    action,
                    at,
                },
            },
        )
    };
    let score = |w: &World| {
        w.encounter_views(player)
            .unwrap()
            .into_iter()
            .find_map(|r| r.score)
            .unwrap()
    };
    play(&mut world, EncounterAction::Begin, def.desk).unwrap();
    let tag = |round, beat| EncounterAction::Tag {
        round,
        beat,
        emitter: partner.emitter,
        recipient: def.helper,
    };
    let solo = score(&world).round;
    assert!(play(&mut world, tag(solo, 1), def.station).is_err());
    play(&mut world, EncounterAction::Abandon, def.desk).unwrap();
    play(&mut world, EncounterAction::BeginRelay, def.desk).unwrap();
    let round = score(&world).round;
    for beat in 1..=3 {
        play(&mut world, tag(round, beat), def.station).unwrap();
    }
    let result = score(&world);
    assert_eq!(result.disabled_receiver, Some(def.helper));
    assert_eq!(result.partner_hits, 3);
    let event = world.events().last().unwrap();
    assert_eq!(event.participants, [player, def.helper, partner.person]);
    assert!(event.audience.allows(partner.person));
    assert!(!event.audience.allows(PersonId(105)));
    let restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(restored.replay().unwrap(), world);
}
