use sim_core::*;

fn scenario() -> Scenario {
    Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap()
        .with_district(
            DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap(),
        )
        .unwrap()
        .with_neighborhood(
            NeighborhoodContent::parse(include_str!("../../../scenarios/velin_residents.toml"))
                .unwrap(),
        )
        .unwrap()
        .with_civic(
            CivicContent::parse(include_str!("../../../scenarios/civic_plaza.toml")).unwrap(),
        )
        .unwrap()
        .with_waterfront(
            WaterfrontContent::parse(include_str!("../../../scenarios/east_quay.toml")).unwrap(),
        )
        .unwrap()
}

fn start() -> World {
    World::new(scenario(), 42).unwrap()
}

fn run(world: &mut World, actor: u32, command: Command) -> Result<Receipt> {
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

fn repair(world: &mut World, actor: u32, action: QuayAction, at: YardPoint) -> Result<Receipt> {
    run(world, actor, Command::Quay { action, at })
}

fn view(world: &World) -> WaterfrontView {
    world
        .snapshot(ViewContext::Actor(PersonId(1)))
        .unwrap()
        .waterfront
        .unwrap()
}

#[test]
fn full_repair_consumes_one_spare_and_balances_water_across_both_institutions() {
    use QuayAction::*;
    let mut world = start();
    let initial = view(&world);
    let at = &initial.layout;
    assert_eq!(initial.mode, PumpMode::Offline);
    assert_eq!(world.resource_totals(), (28, 0, 0));
    repair(&mut world, 1, TakeSpare, at.spares).unwrap();
    assert!(view(&world).carrying_spare);
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert!(view(&world).carrying_spare);
    repair(&mut world, 1, InstallSpare, at.controls).unwrap();
    assert_eq!(view(&world).mode, PumpMode::Full);
    assert!(!view(&world).spare_available);
    world.advance(25).unwrap();
    let result = view(&world);
    assert_eq!(result.last_served, at.market_demand);
    assert!(result.welfare > initial.welfare);
    assert!(result.pump_stock <= at.storage && result.market_stock <= at.storage);
    let (produced, delivered) = world.events().iter().fold((0, 0), |(input, output), e| {
        if let EventKind::QuayWaterDay { pumped, served, .. } = e.kind {
            (input + pumped, output + served)
        } else {
            (input, output)
        }
    });
    assert_eq!(
        initial.pump_stock + initial.market_stock + produced,
        result.pump_stock + result.market_stock + delivered
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn standby_needs_both_local_signals_and_can_be_upgraded_after_partial_service() {
    use QuayAction::*;
    let mut world = start();
    let initial = view(&world);
    let at = &initial.layout;
    let before = world.clone();
    assert!(repair(&mut world, 1, StartStandby, at.controls).is_err());
    assert!(repair(&mut world, 1, SetSignalA, at.signal_b).is_err());
    assert!(repair(&mut world, 1, InstallSpare, at.controls).is_err());
    assert_eq!(world, before);
    repair(&mut world, 1, SetSignalA, at.signal_a).unwrap();
    assert!(repair(&mut world, 1, StartStandby, at.controls).is_err());
    repair(&mut world, 1, SetSignalB, at.signal_b).unwrap();
    repair(&mut world, 1, StartStandby, at.controls).unwrap();
    world.advance(1).unwrap();
    assert_eq!(view(&world).mode, PumpMode::Standby);
    assert_eq!(view(&world).last_served, at.standby_rate);
    assert_eq!(view(&world).welfare, initial.welfare);
    repair(&mut world, 1, TakeSpare, at.spares).unwrap();
    assert!(repair(&mut world, 3, InstallSpare, at.controls).is_err());
    repair(&mut world, 1, ReturnSpare, at.spares).unwrap();
    repair(&mut world, 3, TakeSpare, at.spares).unwrap();
    repair(&mut world, 3, InstallSpare, at.controls).unwrap();
    world.advance(1).unwrap();
    assert_eq!(view(&world).last_served, at.market_demand);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn crew_recovery_preserves_custody_and_rejects_mixing_inventory_types() {
    let mut world = start();
    let initial = view(&world);
    let at = &initial.layout;
    for (actor, source, destination) in [
        (4, InstitutionId(2), at.market_cistern),
        (45, at.pump_house, InstitutionId(1)),
    ] {
        assert!(
            run(
                &mut world,
                actor,
                Command::Dispatch {
                    source,
                    destination,
                    amount: 1
                }
            )
            .is_err()
        );
    }
    repair(&mut world, 1, QuayAction::TakeSpare, at.spares).unwrap();
    world.advance(at.crew_day).unwrap();
    assert_eq!(view(&world).mode, PumpMode::CrewStandby);
    assert_eq!(view(&world).last_served, at.standby_rate);
    assert!(view(&world).carrying_spare);
    assert!(view(&world).welfare < initial.welfare);
    assert!(
        world
            .events()
            .iter()
            .any(|e| e.kind == EventKind::QuayCrewStarted)
    );
    assert_eq!(world.replay().unwrap(), world);
    let mut snapshot: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    snapshot["institutions"]["5"]["stock"] = 1.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err());
}

#[test]
fn freight_routes_reject_remote_opening_and_improve_a_served_market_once() {
    use QuayAction::*;
    for route in [FreightRoute::Gantry, FreightRoute::Walkway] {
        let mut world = start();
        let initial = view(&world);
        let at = &initial.layout;
        let freight = at.freight.as_ref().unwrap();
        let before = world.clone();
        assert!(repair(&mut world, 1, OpenFreight, freight.release_b).is_err());
        assert!(repair(&mut world, 1, SetFreightReleaseA, freight.release_b).is_err());
        assert_eq!(world, before);
        if route == FreightRoute::Walkway {
            repair(&mut world, 1, SetFreightReleaseB, freight.release_b).unwrap();
            world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
            assert!(view(&world).freight.unwrap().release_b);
            repair(&mut world, 1, SetFreightReleaseA, freight.release_a).unwrap();
        }
        repair(&mut world, 1, OpenFreight, freight.east_lock).unwrap();
        let opened = world.clone();
        assert_eq!(view(&world).freight.unwrap().route, Some(route));
        assert!(repair(&mut world, 1, OpenFreight, freight.east_lock).is_err());
        assert!(repair(&mut world, 1, SetFreightReleaseB, freight.release_b).is_err());
        assert_eq!(world, opened);

        world.advance(1).unwrap();
        assert_eq!(view(&world).welfare, initial.welfare - 2);
        repair(&mut world, 1, SetSignalA, at.signal_a).unwrap();
        repair(&mut world, 1, SetSignalB, at.signal_b).unwrap();
        repair(&mut world, 1, StartStandby, at.controls).unwrap();
        world.advance(1).unwrap();
        assert_eq!(view(&world).welfare, initial.welfare - 1);
        assert_eq!(world.replay().unwrap(), world);
    }
}

#[test]
fn freight_crew_works_without_player_and_legacy_waterfront_has_no_basin() {
    let mut world = start();
    let at = view(&world).layout.freight.unwrap();
    world.advance(at.crew_day - 1).unwrap();
    assert_eq!(view(&world).freight.unwrap().route, None);
    world.advance(8).unwrap();
    assert_eq!(
        view(&world).freight.unwrap().route,
        Some(FreightRoute::Crew)
    );
    assert_eq!(
        world
            .events()
            .iter()
            .filter(|e| e.kind == EventKind::QuayFreightCrewOpened)
            .count(),
        1
    );
    assert_eq!(world.replay().unwrap(), world);
    let mut saved: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    saved["waterfront"]["freight"]["route"] = serde_json::json!("Gantry");
    assert!(World::from_snapshot(&serde_json::to_vec(&saved).unwrap()).is_err());

    let mut scenario = scenario();
    scenario.waterfront.as_mut().unwrap().freight = None;
    let mut legacy = World::new(scenario, 42).unwrap();
    let before = legacy.clone();
    assert!(view(&legacy).freight.is_none());
    assert!(repair(&mut legacy, 1, QuayAction::OpenFreight, at.east_lock).is_err());
    assert_eq!(legacy, before);
    legacy.advance(20).unwrap();
    assert_eq!(legacy.replay().unwrap(), legacy);
}
