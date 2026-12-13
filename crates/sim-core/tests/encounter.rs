use sim_core::*;

#[test]
fn separate_crews_and_multiple_resolutions_replay_and_enforce_contact() {
    let scenario = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml"))
        .unwrap()
        .with_inventory(
            InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
                .unwrap(),
        )
        .unwrap();
    let mut world = World::new(scenario, 1).unwrap();
    let actor = PersonId(101);
    let lamp = world.encounter_views(actor).unwrap()[0].definition.clone();
    fn submit(
        w: &mut World,
        actor: PersonId,
        def: &EncounterDefinition,
        action: EncounterAction,
        at: YardPoint,
    ) -> Result<Receipt> {
        w.submit(
            Controller { character: actor },
            Envelope {
                id: w.next_command_id(),
                actor,
                command: Command::Encounter {
                    encounter: def.id,
                    action,
                    at,
                },
            },
        )
    }
    use EncounterAction::*;
    let initial = world.clone();
    assert!(submit(&mut world, actor, &lamp, Begin, lamp.station).is_err());
    let reader = world.encounter_views(actor).unwrap()[1].definition.clone();
    assert!(submit(&mut world, actor, &reader, Begin, reader.desk).is_err());
    assert_eq!(initial, world);
    submit(&mut world, actor, &lamp, Begin, lamp.desk).unwrap();
    assert!(submit(&mut world, PersonId(104), &lamp, Delegate, lamp.desk).is_err());
    submit(&mut world, actor, &lamp, Interrupt, lamp.desk).unwrap();
    let mut abandoned = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    submit(&mut abandoned, actor, &lamp, Abandon, lamp.desk).unwrap();
    assert_eq!(abandoned, abandoned.replay().unwrap());
    submit(&mut world, actor, &lamp, Resume, lamp.desk).unwrap();
    submit(&mut world, actor, &lamp, Assist, lamp.station).unwrap();
    assert!(world.character_condition(actor).unwrap().fatigue > 0);
    assert_eq!(world.encounter_views(PersonId(104)).unwrap()[0].phase, None);
    assert_eq!(world, world.replay().unwrap());
    assert!(submit(&mut world, actor, &lamp, Delegate, lamp.desk).is_err());
}

#[test]
fn routed_delegation_requires_each_helper_contact_and_resumes_from_checkpoint() {
    use EncounterAction::*;
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let mut world = World::new(source, 1).unwrap();
    let actor = PersonId(101);
    let lamp = world.encounter_views(actor).unwrap()[0].definition.clone();
    let send = |w: &mut World, action, at| {
        w.submit(
            Controller { character: actor },
            Envelope {
                id: w.next_command_id(),
                actor,
                command: Command::Encounter {
                    encounter: lamp.id,
                    action,
                    at,
                },
            },
        )
    };
    send(&mut world, Begin, lamp.desk).unwrap();
    send(&mut world, Assign, lamp.desk).unwrap();
    let pending = world.clone();
    assert!(send(&mut world, Delegate, lamp.station).is_err());
    assert!(send(&mut world, Waypoint(1), lamp.route[1]).is_err());
    assert!(send(&mut world, Waypoint(0), lamp.station).is_err());
    assert_eq!(world, pending);
    for (index, point) in lamp.route.iter().copied().enumerate() {
        send(&mut world, Waypoint(index as u8), point).unwrap();
        world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
        let views = world.encounter_views(actor).unwrap();
        assert_eq!(views[0].phase, Some(Assign));
        assert_eq!(views[0].helper_at, point);
        assert_eq!(views[0].next_waypoint, index + 1);
        assert_eq!(views[0].helper_room, Some("court"));
    }
    send(&mut world, Delegate, lamp.station).unwrap();
    assert_eq!(
        world.encounter_views(actor).unwrap()[0].phase,
        Some(Delegate)
    );
    assert_eq!(world.replay().unwrap(), world);
}
