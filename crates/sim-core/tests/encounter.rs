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
