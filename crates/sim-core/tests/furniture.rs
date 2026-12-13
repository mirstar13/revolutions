use sim_core::{Command, Envelope, FurnitureAction, Scenario, World, YardPoint};

#[test]
fn broken_fixture_is_validated_rebuilt_and_replayed_with_stable_identity() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let fixture = source.furniture[0].clone();
    let mut world = World::new(source, 1).unwrap();
    world.bind_local_player().unwrap();
    let submit = |world: &mut World, action, at| {
        let controller = world.player_controller();
        world.submit(
            controller,
            Envelope {
                id: world.next_command_id(),
                actor: controller.character,
                command: Command::Furniture {
                    id: fixture.id.clone(),
                    action,
                    at,
                },
            },
        )
    };
    let before = world.clone();
    assert!(
        submit(
            &mut world,
            FurnitureAction::LoadTest,
            YardPoint { x: 9000, z: 9000 }
        )
        .is_err()
    );
    assert!(
        submit(
            &mut world,
            FurnitureAction::Impact { speed_cm_s: 200 },
            fixture.at
        )
        .is_err()
    );
    assert_eq!(before, world);
    submit(
        &mut world,
        FurnitureAction::Impact { speed_cm_s: 450 },
        fixture.at,
    )
    .unwrap();
    let broken = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert!(broken.furniture_at(fixture.location).next().unwrap().1);
    assert_eq!(broken.replay().unwrap(), broken);
    assert!(submit(&mut world, FurnitureAction::LoadTest, fixture.at).is_err());
    assert_eq!(world, broken);
    submit(&mut world, FurnitureAction::Rebuild, fixture.at).unwrap();
    let (definition, damaged) = world.furniture_at(fixture.location).next().unwrap();
    assert!(!damaged);
    assert_eq!(definition.id, fixture.id);
    assert_eq!(world.replay().unwrap(), world);
    let mut value = serde_json::to_value(&broken).unwrap();
    value["broken_furniture"] = serde_json::json!([]);
    assert!(World::from_snapshot(&serde_json::to_vec(&value).unwrap()).is_err());
}

#[test]
fn material_threshold_is_replayed_from_authored_content() {
    let source = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_furniture(include_str!("../../../scenarios/velin_fixtures.toml"))
        .unwrap();
    let fixture = source.furniture[0].clone();
    let mut world = World::new(source, 1).unwrap();
    world.bind_local_player().unwrap();
    let submit = |world: &mut World, speed| {
        let c = world.player_controller();
        world.submit(
            c,
            Envelope {
                id: world.next_command_id(),
                actor: c.character,
                command: Command::Furniture {
                    id: fixture.id.clone(),
                    at: fixture.at,
                    action: FurnitureAction::Impact { speed_cm_s: speed },
                },
            },
        )
    };
    let before = world.clone();
    assert!(submit(&mut world, 549).is_err());
    assert_eq!(before, world);
    submit(&mut world, 550).unwrap();
    assert_eq!(world.replay().unwrap(), world);
    assert!(world.furniture_at(fixture.location).next().unwrap().1);
}
