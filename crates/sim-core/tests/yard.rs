use sim_core::*;

fn start() -> World {
    let scenario =
        Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).unwrap();
    let layout = YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap();
    World::new(scenario.with_yard(layout).unwrap(), 42).unwrap()
}

fn act(world: &mut World, actor: u32, action: YardAction, at: YardPoint) -> Result<Receipt> {
    let character = PersonId(actor);
    world.submit(
        Controller { character },
        Envelope {
            id: world.next_command_id(),
            actor: character,
            command: Command::Yard { action, at },
        },
    )
}

fn view(world: &World) -> YardView {
    world
        .snapshot(ViewContext::Actor(PersonId(1)))
        .unwrap()
        .yard
        .unwrap()
}

#[test]
fn console_route_preserves_automaton_and_rejects_gate_bypass_and_repeated_rewards() {
    let mut world = start();
    let layout = view(&world).layout;
    let before = world.canonical_bytes().unwrap();
    for (actor, action, point) in [
        (1, YardAction::OpenGate, YardPoint { x: 0, z: -130 }),
        (1, YardAction::RestoreRelay, layout.relay),
        (1, YardAction::ConsoleShutdown, layout.entrance),
        (2, YardAction::ConsoleShutdown, layout.console),
        (
            1,
            YardAction::PulseAutomaton,
            YardPoint {
                x: i32::MIN,
                z: i32::MAX,
            },
        ),
    ] {
        assert!(act(&mut world, actor, action, point).is_err());
    }
    assert_eq!(world.canonical_bytes().unwrap(), before);
    act(&mut world, 1, YardAction::ConsoleShutdown, layout.console).unwrap();
    assert_eq!(view(&world).route, Some(YardRoute::Console));
    assert_eq!(view(&world).integrity, layout.integrity);
    assert_eq!(view(&world).own_health, Some(3));
    act(&mut world, 1, YardAction::OpenGate, layout.gate).unwrap();
    act(
        &mut world,
        1,
        YardAction::TakeCartridge,
        layout.cartridge_rack.unwrap(),
    )
    .unwrap();
    act(&mut world, 1, YardAction::RestoreRelay, layout.relay).unwrap();
    assert!(view(&world).relay_restored);
    let digest = world.digest().unwrap();
    assert!(act(&mut world, 1, YardAction::RestoreRelay, layout.relay).is_err());
    assert!(act(&mut world, 1, YardAction::PulseAutomaton, layout.automaton).is_err());
    assert_eq!(world.digest().unwrap(), digest);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn pulse_route_knockdown_and_aid_are_ordered_persistent_consequences() {
    let mut world = start();
    let layout = view(&world).layout;
    act(&mut world, 1, YardAction::HazardContact, layout.automaton).unwrap();
    assert_eq!(view(&world).own_health, Some(2));
    act(&mut world, 1, YardAction::UseAid, layout.aid).unwrap();
    assert_eq!(view(&world).own_health, Some(3));
    for _ in 0..3 {
        act(&mut world, 1, YardAction::HazardContact, layout.automaton).unwrap();
    }
    assert_eq!(view(&world).own_health, Some(0));
    world.advance(2).unwrap();
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(view(&world).own_health, Some(0));
    assert!(act(&mut world, 1, YardAction::PulseAutomaton, layout.automaton).is_err());
    let other_history = world
        .history(ViewContext::Actor(PersonId(3)), Entity::Person(PersonId(1)))
        .unwrap();
    assert!(!other_history.iter().any(|e| matches!(
        e.kind,
        EventKind::YardInteraction {
            action: YardAction::HazardContact
        }
    )));
    act(
        &mut world,
        1,
        YardAction::ReturnToEntrance,
        layout.automaton,
    )
    .unwrap();
    for _ in 0..layout.integrity {
        act(&mut world, 1, YardAction::PulseAutomaton, layout.automaton).unwrap();
    }
    assert_eq!(view(&world).route, Some(YardRoute::Pulse));
    act(&mut world, 1, YardAction::OpenGate, layout.gate).unwrap();
    act(
        &mut world,
        1,
        YardAction::TakeCartridge,
        layout.cartridge_rack.unwrap(),
    )
    .unwrap();
    act(&mut world, 1, YardAction::RestoreRelay, layout.relay).unwrap();
    assert!(view(&world).relay_restored);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn invalid_layout_and_tampered_yard_state_are_rejected() {
    let world = start();
    let mut layout = view(&world).layout;
    layout.console = layout.automaton;
    let scenario =
        Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).unwrap();
    assert!(scenario.with_yard(layout).is_err());
    let mut bytes: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    bytes["yard"]["relay_restored"] = true.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&bytes).unwrap()).is_err());
}

#[test]
fn relay_cartridge_has_one_holder_and_restore_requires_local_custody() {
    use YardAction::*;
    let mut world = start();
    let layout = view(&world).layout;
    let rack = layout.cartridge_rack.unwrap();
    let before = world.clone();
    assert!(act(&mut world, 1, TakeCartridge, rack).is_err());
    assert_eq!(world, before);

    act(&mut world, 1, ConsoleShutdown, layout.console).unwrap();
    act(&mut world, 1, OpenGate, layout.gate).unwrap();
    let before = world.clone();
    assert!(act(&mut world, 1, TakeCartridge, layout.relay).is_err());
    assert!(act(&mut world, 1, RestoreRelay, layout.relay).is_err());
    assert_eq!(world, before);
    act(&mut world, 1, TakeCartridge, rack).unwrap();
    assert_eq!(view(&world).cartridge, Some(CartridgeStatus::Carried));
    let before = world.clone();
    assert!(act(&mut world, 1, TakeCartridge, rack).is_err());
    assert!(act(&mut world, 3, ReturnCartridge, rack).is_err());
    assert!(act(&mut world, 3, RestoreRelay, layout.relay).is_err());
    assert_eq!(world, before);
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    act(&mut world, 1, ReturnCartridge, rack).unwrap();
    act(&mut world, 3, TakeCartridge, rack).unwrap();
    assert_eq!(view(&world).cartridge, Some(CartridgeStatus::CheckedOut));
    act(&mut world, 3, RestoreRelay, layout.relay).unwrap();
    assert_eq!(view(&world).cartridge, Some(CartridgeStatus::Installed));
    assert_eq!(world.replay().unwrap(), world);

    let mut snapshot: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    snapshot["yard"]["cartridge_holder"] = 1.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err());
}
