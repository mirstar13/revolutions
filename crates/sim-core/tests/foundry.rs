use sim_core::{
    Command, ContainerId, Controller, Envelope, InventoryAction, InventoryLayout,
    InventoryTransfer, ItemId, ItemPlace, PersonId, Scenario, ViewContext, World,
};

#[test]
fn foundry_case_replays_private_custody_and_retains_its_owner() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let layout =
        InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
            .unwrap();
    let mut invalid = layout.clone();
    invalid.items[0].owner = Some(PersonId(9_999));
    assert!(source.clone().with_inventory(invalid).is_err());

    let actor = PersonId(101);
    let visitor = PersonId(102);
    let item = ItemId(101);
    let (dispatch, receipt) = (layout.containers[0].clone(), layout.containers[1].clone());
    let mut world = World::new(source.with_inventory(layout).unwrap(), 1).unwrap();
    world.bind_local_player().unwrap();
    let before = world.clone();
    let request = |world: &mut World, character, action, container: &sim_core::ContainerLayout| {
        world.submit(
            Controller { character },
            Envelope {
                id: world.next_command_id(),
                actor: character,
                command: Command::Inventory {
                    at: container.at,
                    transfer: InventoryTransfer {
                        action,
                        item,
                        container: container.id,
                    },
                },
            },
        )
    };
    assert!(request(&mut world, visitor, InventoryAction::Take, &dispatch).is_err());
    assert_eq!(world, before);
    let private = world
        .snapshot(ViewContext::Actor(visitor))
        .unwrap()
        .inventory
        .unwrap();
    assert!(
        private
            .containers
            .iter()
            .all(|slot| !slot.accessible && slot.items.is_empty())
    );

    request(&mut world, actor, InventoryAction::Take, &dispatch).unwrap();
    request(&mut world, actor, InventoryAction::Store, &receipt).unwrap();
    let restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let view = restored
        .snapshot(ViewContext::Actor(actor))
        .unwrap()
        .inventory
        .unwrap();
    let case = &view.containers[1].items[0];
    assert_eq!(case.owner, Some(actor));
    assert_eq!(case.place, ItemPlace::Stored(ContainerId(102)));
    assert_eq!(restored.replay().unwrap(), world);
}

#[test]
fn exertion_is_private_location_bound_and_replayed_per_person() {
    use sim_core::{ActivityContact, Entity, EventKind, YardPoint};
    let mut source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let stations = source.exertion.unwrap();
    let (actor, visitor, remote) = (PersonId(101), PersonId(102), PersonId(111));
    source
        .people
        .iter_mut()
        .find(|p| p.id == remote)
        .unwrap()
        .location = sim_core::LocationId(1);
    let mut world = World::new(source, 1).unwrap();
    let send = |world: &mut World, who, action, at| {
        world.submit(
            Controller { character: who },
            Envelope {
                id: world.next_command_id(),
                actor: who,
                command: Command::ActivityContact { action, at },
            },
        )
    };
    let before = world.clone();
    assert!(send(&mut world, remote, ActivityContact::Work, stations.work).is_err());
    assert!(
        send(
            &mut world,
            actor,
            ActivityContact::Work,
            YardPoint {
                x: i32::MAX,
                z: i32::MIN
            }
        )
        .is_err()
    );
    assert!(send(&mut world, actor, ActivityContact::Rest, stations.rest).is_err());
    assert_eq!(before, world);
    send(&mut world, actor, ActivityContact::Work, stations.work).unwrap();
    send(&mut world, visitor, ActivityContact::Work, stations.work).unwrap();
    let loaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world, loaded.replay().unwrap());
    assert!(send(&mut world, actor, ActivityContact::Work, stations.work).is_err());
    assert_eq!(world, loaded);
    send(&mut world, actor, ActivityContact::Rest, stations.rest).unwrap();
    let private = world.snapshot(ViewContext::Actor(visitor)).unwrap();
    let condition = |id| private.people.iter().find(|p| p.id == id).unwrap().winded;
    assert_eq!(condition(visitor), Some(true));
    assert_eq!(condition(actor), None);
    let own = world.snapshot(ViewContext::Actor(actor)).unwrap();
    assert_eq!(
        own.people.iter().find(|p| p.id == actor).unwrap().winded,
        Some(false)
    );
    let observed = world
        .history(ViewContext::Actor(visitor), Entity::Person(actor))
        .unwrap();
    assert!(
        observed
            .iter()
            .all(|e| !matches!(e.kind, EventKind::ExertionChanged { .. }))
    );
    assert_eq!(world.replay().unwrap(), world);
    let mut broken = serde_json::to_value(&world).unwrap();
    broken["accepted"][0]["envelope"]["command"]["ActivityContact"]["at"]["x"] = 0.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&broken).unwrap()).is_err());
}

#[test]
fn bounded_activity_gradually_recovers_and_impairment_requires_aid() {
    use sim_core::ActivityContact::{FirstAid, Landing, Sprint};
    let mut scenario = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let stations = scenario.exertion.unwrap();
    let policy = stations.condition.unwrap();
    let actor = PersonId(103);
    let send = |world: &mut World, action, at| {
        world.submit(
            Controller { character: actor },
            Envelope {
                id: world.next_command_id(),
                actor,
                command: Command::ActivityContact { action, at },
            },
        )
    };
    let mut world = World::new(scenario.clone(), 42).unwrap();
    let initial = world.clone();
    assert!(send(&mut world, Sprint { distance_cm: 8000 }, stations.work).is_err());
    assert_eq!(world, initial);
    send(&mut world, Sprint { distance_cm: 1200 }, stations.work).unwrap();
    for _ in 0..3 {
        send(&mut world, Landing { speed_cm_s: 820 }, stations.work).unwrap();
    }
    let hurt = world.character_condition(actor).unwrap();
    assert!(hurt.impairment && hurt.mobility_percent() < 100);
    assert_eq!(world.character_condition(PersonId(101)).unwrap().fatigue, 0);
    world.advance(2).unwrap();
    let recovering = world.character_condition(actor).unwrap();
    assert!(
        recovering.impairment && recovering.strain < hurt.strain && recovering.stress < hurt.stress
    );
    assert!(send(&mut world, FirstAid, stations.work).is_err());
    send(&mut world, FirstAid, policy.aid).unwrap();
    assert!(!world.character_condition(actor).unwrap().impairment);
    assert_eq!(
        world.replay().unwrap(),
        World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap()
    );
    scenario.exertion.as_mut().unwrap().condition = None;
    let mut legacy = World::new(scenario, 42).unwrap();
    send(&mut legacy, sim_core::ActivityContact::Work, stations.work).unwrap();
    assert!(send(&mut legacy, Sprint { distance_cm: 1200 }, stations.work).is_err());
    assert_eq!(legacy, legacy.replay().unwrap());
    assert!(
        !String::from_utf8(legacy.canonical_bytes().unwrap())
            .unwrap()
            .contains("\"conditions\"")
    );
}

#[test]
fn issued_equipment_is_private_and_retains_organizational_title() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let inventory =
        InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
            .unwrap();
    let world = World::new(source.with_inventory(inventory).unwrap(), 1).unwrap();
    let actor = PersonId(101);
    let issued = world
        .snapshot(ViewContext::Actor(actor))
        .unwrap()
        .inventory
        .unwrap()
        .issued;
    assert_eq!(issued.len(), 2);
    for item in issued {
        assert_eq!(item.organization_owner, Some(sim_core::OrgId(101)));
        assert!(world.item_is_issued(actor, item.id));
        assert!(!world.item_is_issued(PersonId(102), item.id));
    }
    assert_eq!(
        World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap(),
        world
    );
}

#[test]
fn room_boundary_rejects_reaching_through_the_workshop_wall() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let mut inventory =
        InventoryLayout::parse(include_str!("../../../scenarios/foundry_01_inventory.toml"))
            .unwrap();
    inventory.containers[0].at.x = -920;
    let mut world = World::new(source.with_inventory(inventory).unwrap(), 1).unwrap();
    let before = world.clone();
    let actor = world.player_controller();
    let command = Command::Inventory {
        transfer: InventoryTransfer {
            action: InventoryAction::Take,
            item: ItemId(101),
            container: ContainerId(101),
        },
        at: sim_core::YardPoint { x: -895, z: -430 },
    };
    assert!(
        world
            .submit(
                actor,
                Envelope {
                    id: world.next_command_id(),
                    actor: actor.character,
                    command
                }
            )
            .is_err()
    );
    assert_eq!(before, world);
}
