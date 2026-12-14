use sim_core::*;

#[test]
fn shift_outcomes_preserve_witness_condition_barrier_and_command_order() {
    let source = Scenario::parse(include_str!("../../../scenarios/salt_house.toml")).unwrap();
    let mut world = World::new(source, 1).unwrap();
    world.bind_local_player().unwrap();
    let actor = world.player_controller().character;
    let def = world.encounter_views(actor).unwrap()[0].definition.clone();
    let submit = |w: &mut World, command| {
        w.submit(
            w.player_controller(),
            Envelope {
                id: w.next_command_id(),
                actor,
                command,
            },
        )
    };
    let encounter = |action, at| Command::Encounter {
        encounter: def.id,
        action,
        at,
    };
    use EncounterAction::*;
    for outsider in [def.witness.unwrap(), PersonId(104)] {
        let before = world.clone();
        let command = Envelope {
            id: world.next_command_id(),
            actor: outsider,
            command: encounter(Begin, def.desk),
        };
        assert!(
            world
                .submit(
                    Controller {
                        character: outsider
                    },
                    command
                )
                .is_err()
        );
        assert_eq!(before, world);
    }
    submit(&mut world, encounter(Begin, def.desk)).unwrap();
    let mut lost = world.clone();
    submit(&mut lost, encounter(Overrun, def.desk)).unwrap();
    assert!(lost.character_condition(actor).unwrap().strain > 0);
    assert_eq!(lost.replay().unwrap(), lost);
    assert!(
        submit(
            &mut world,
            encounter(Repelled, YardPoint { x: 9000, z: 1000 })
        )
        .is_err()
    );
    submit(&mut world, encounter(Repelled, def.desk)).unwrap();
    let intact = world.clone();
    assert!(submit(&mut world, encounter(Escaped, def.station)).is_err());
    for item in [def.inductors.unwrap()[1], ItemId(0)] {
        assert!(
            submit(
                &mut world,
                Command::Furniture {
                    id: def.exit_fixture.clone().unwrap(),
                    action: FurnitureAction::Induction {
                        item,
                        from: def.desk
                    },
                    at: def.station
                }
            )
            .is_err()
        );
    }
    assert_eq!(world, intact);
    submit(
        &mut world,
        Command::Furniture {
            id: def.exit_fixture.clone().unwrap(),
            action: FurnitureAction::Induction {
                item: def.inductors.unwrap()[0],
                from: def.desk,
            },
            at: def.station,
        },
    )
    .unwrap();
    submit(&mut world, encounter(Escaped, def.station)).unwrap();
    assert!(world.character_condition(def.helper).unwrap().strain > 0);
    assert!(
        world
            .events()
            .last()
            .unwrap()
            .participants
            .contains(&def.witness.unwrap())
    );
    let restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world, restored);
    assert_eq!(world, restored.replay().unwrap());
    world.advance(3).unwrap();
    assert!(world.character_condition(def.helper).unwrap().strain > 0);
    assert!(
        world
            .furniture_at(def.location)
            .any(|(fixture, broken)| Some(&fixture.id) == def.exit_fixture.as_ref() && broken)
    );
    assert_eq!(world, world.replay().unwrap());
}
