use sim_core::*;

fn start() -> World {
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap()
        .with_district(
            DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap(),
        )
        .unwrap();
    World::new(scenario, 42).unwrap()
}

fn submit(world: &mut World, actor: u32, command: Command) -> Result<Receipt> {
    let character = PersonId(actor);
    world.submit(
        Controller { character },
        Envelope {
            id: world.next_command_id(),
            actor: character,
            command,
        },
    )
}

fn district_action(
    world: &mut World,
    actor: u32,
    action: DistrictAction,
    at: YardPoint,
) -> Result<Receipt> {
    submit(world, actor, Command::District { action, at })
}

fn view(world: &World) -> SnapshotView {
    world.snapshot(ViewContext::Actor(PersonId(1))).unwrap()
}

fn collect(world: &mut World, route: YardRoute) {
    let snapshot = view(world);
    let district = snapshot.district.unwrap().layout;
    let yard = snapshot.yard.unwrap().layout;
    district_action(world, 1, DistrictAction::AskClinic, district.intake).unwrap();
    match route {
        YardRoute::Console => {
            submit(
                world,
                1,
                Command::Yard {
                    action: YardAction::ConsoleShutdown,
                    at: yard.console,
                },
            )
            .unwrap();
        }
        YardRoute::Pulse => {
            for _ in 0..yard.integrity {
                submit(
                    world,
                    1,
                    Command::Yard {
                        action: YardAction::PulseAutomaton,
                        at: yard.automaton,
                    },
                )
                .unwrap();
            }
        }
    }
    submit(
        world,
        1,
        Command::Yard {
            action: YardAction::OpenGate,
            at: yard.gate,
        },
    )
    .unwrap();
    submit(
        world,
        1,
        Command::Yard {
            action: YardAction::TakeCartridge,
            at: yard.cartridge_rack.unwrap(),
        },
    )
    .unwrap();
    submit(
        world,
        1,
        Command::Yard {
            action: YardAction::RestoreRelay,
            at: yard.relay,
        },
    )
    .unwrap();
    district_action(world, 1, DistrictAction::TakeParcel, district.loading_bay).unwrap();
}

#[test]
fn both_yard_routes_supply_the_same_clinic_and_replay_after_reload() {
    for route in [YardRoute::Console, YardRoute::Pulse] {
        let mut world = start();
        let initial_stock = world.institutions()[&InstitutionId(2)].stock;
        let layout = view(&world).district.unwrap().layout;
        assert!(!view(&world).district.unwrap().service_ready);
        collect(&mut world, route);
        assert_eq!(view(&world).yard.unwrap().route, Some(route));
        assert_eq!(
            world.institutions()[&InstitutionId(2)].stock,
            initial_stock - layout.parcel_units
        );
        assert_eq!(world.institutions()[&InstitutionId(1)].stock, 0);
        let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
        assert_eq!(view(&world).district.unwrap().carrying, layout.parcel_units);
        district_action(&mut world, 1, DistrictAction::DeliverParcel, layout.intake).unwrap();
        let district = view(&world).district.unwrap();
        assert_eq!(district.carrying, 0);
        assert_eq!(district.clinic_stock, layout.parcel_units);
        assert!(district.service_ready);
        assert!(matches!(district.relief, Some(Relief::HandDelivery)));
        let welfare = world.locations()[&LocationId(2)].welfare;
        world.advance(1).unwrap();
        assert!(world.locations()[&LocationId(2)].welfare > welfare);
        assert_eq!(world.replay().unwrap(), world);
    }
}

#[test]
fn courier_runs_without_the_player_and_preserves_a_late_parcel() {
    for carrying in [false, true] {
        let mut world = start();
        let layout = view(&world).district.unwrap().layout;
        if carrying {
            collect(&mut world, YardRoute::Console);
        }
        world.advance(layout.courier_day - 1).unwrap();
        assert!(world.shipments().is_empty());
        assert!(!view(&world).district.unwrap().service_ready);
        world.advance(1).unwrap();
        assert_eq!(world.shipments().len(), 1);
        assert!(view(&world).district.unwrap().relief.is_none());
        world.advance(1).unwrap();
        assert!(matches!(
            view(&world).district.unwrap().relief,
            Some(Relief::Courier)
        ));
        assert!(view(&world).district.unwrap().service_ready);
        if carrying {
            let before = view(&world).district.unwrap();
            assert_eq!(before.carrying, layout.parcel_units);
            district_action(&mut world, 1, DistrictAction::DeliverParcel, layout.intake).unwrap();
            let after = view(&world).district.unwrap();
            assert_eq!(
                after.clinic_stock,
                before.clinic_stock + layout.parcel_units
            );
            assert!(matches!(after.relief, Some(Relief::Courier)));
        }
        assert_eq!(
            world
                .events()
                .iter()
                .filter(|e| e.kind == EventKind::OpportunityResolved)
                .count(),
            1
        );
        assert_eq!(world.replay().unwrap(), world);
    }
}

#[test]
fn rejects_bypass_wrong_site_remote_and_duplicate_transfers_atomically() {
    let mut world = start();
    let snapshot = view(&world);
    let layout = snapshot.district.unwrap().layout;
    let yard = snapshot.yard.unwrap().layout;
    let before = world.clone();
    assert!(district_action(&mut world, 2, DistrictAction::AskClinic, layout.intake).is_err());
    assert!(district_action(&mut world, 1, DistrictAction::AskClinic, yard.entrance).is_err());
    assert!(district_action(&mut world, 1, DistrictAction::DeliverParcel, layout.intake).is_err());
    assert_eq!(world, before);
    let mut briefed = world.clone();
    district_action(&mut briefed, 1, DistrictAction::AskClinic, layout.intake).unwrap();
    let before = briefed.clone();
    assert!(
        district_action(
            &mut briefed,
            1,
            DistrictAction::TakeParcel,
            layout.loading_bay
        )
        .is_err()
    );
    assert_eq!(briefed, before);
    collect(&mut world, YardRoute::Console);
    let before = world.clone();
    assert!(
        district_action(
            &mut world,
            1,
            DistrictAction::TakeParcel,
            layout.loading_bay
        )
        .is_err()
    );
    assert!(district_action(&mut world, 3, DistrictAction::DeliverParcel, layout.intake).is_err());
    assert!(
        district_action(
            &mut world,
            1,
            DistrictAction::DeliverParcel,
            layout.loading_bay
        )
        .is_err()
    );
    assert_eq!(world, before);
    district_action(&mut world, 1, DistrictAction::DeliverParcel, layout.intake).unwrap();
    let before = world.clone();
    assert!(district_action(&mut world, 1, DistrictAction::DeliverParcel, layout.intake).is_err());
    assert_eq!(world, before);
}
