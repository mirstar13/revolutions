use sim_core::*;

fn start() -> World {
    let source = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap()
        .with_district(
            DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap(),
        )
        .unwrap()
        .with_companion(
            CompanionLayout::parse(include_str!("../../../scenarios/clinic_companion.toml"))
                .unwrap(),
        )
        .unwrap();
    World::new(source, 42).unwrap()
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

fn order(
    world: &mut World,
    actor: u32,
    action: CompanionAction,
    at: YardPoint,
    peer: YardPoint,
) -> Result<Receipt> {
    submit(world, actor, Command::Companion { action, at, peer })
}

fn view(world: &World) -> SnapshotView {
    world.snapshot(ViewContext::Actor(PersonId(1))).unwrap()
}

fn collect(world: &mut World) -> YardPoint {
    let view = view(world);
    let district = view.district.unwrap().layout;
    let yard = view.yard.unwrap().layout;
    submit(
        world,
        1,
        Command::District {
            action: DistrictAction::AskClinic,
            at: district.intake,
        },
    )
    .unwrap();
    for (action, at) in [
        (YardAction::ConsoleShutdown, yard.console),
        (YardAction::OpenGate, yard.gate),
        (YardAction::TakeCartridge, yard.cartridge_rack.unwrap()),
        (YardAction::RestoreRelay, yard.relay),
    ] {
        submit(world, 1, Command::Yard { action, at }).unwrap();
    }
    submit(
        world,
        1,
        Command::District {
            action: DistrictAction::TakeParcel,
            at: district.loading_bay,
        },
    )
    .unwrap();
    district.loading_bay
}

#[test]
fn rejects_remote_orders_and_preserves_a_waiting_companion_at_their_anchor() {
    use CompanionAction::*;
    let mut world = start();
    let post = view(&world).companion.unwrap().layout.post;
    let remote = YardPoint { x: 0, z: 700 };
    let before = world.clone();
    assert!(order(&mut world, 1, Invite, remote, post).is_err());
    assert!(order(&mut world, 1, Invite, remote, remote).is_err());
    assert!(order(&mut world, 7, Invite, post, post).is_err());
    assert_eq!(world, before);
    order(&mut world, 1, Invite, post, post).unwrap();
    let waiting = YardPoint { x: 110, z: 1670 };
    order(&mut world, 1, Wait, waiting, waiting).unwrap();
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(
        view(&world).companion.unwrap().order,
        CompanionOrder::Waiting { at: waiting }
    );
    assert!(order(&mut world, 3, Follow, waiting, waiting).is_err());
    assert!(order(&mut world, 1, Follow, remote, remote).is_err());
    order(&mut world, 1, Follow, waiting, waiting).unwrap();
    order(&mut world, 1, Dismiss, waiting, waiting).unwrap();
    assert_eq!(
        view(&world).companion.unwrap().order,
        CompanionOrder::AtPost
    );
    let public = world
        .history(ViewContext::Actor(PersonId(3)), Entity::Person(PersonId(7)))
        .unwrap();
    assert!(
        !public
            .iter()
            .any(|e| matches!(e.kind, EventKind::CompanionOrderChanged { .. }))
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn delegated_parcel_keeps_one_holder_and_is_delivered_once_after_reload() {
    use CompanionAction::*;
    let mut world = start();
    let initial = view(&world);
    let post = initial.companion.unwrap().layout.post;
    let intake = initial.district.unwrap().layout.intake;
    order(&mut world, 1, Invite, post, post).unwrap();
    let bay = collect(&mut world);
    let handoff = order(&mut world, 1, HandParcel, bay, bay).unwrap().event;
    assert!(view(&world).companion.unwrap().carrying);
    assert_eq!(view(&world).district.unwrap().carrying, 0);
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let carried = world.clone();
    assert!(order(&mut world, 1, Dismiss, bay, bay).is_err());
    assert!(order(&mut world, 1, DeliverTogether, intake, bay).is_err());
    assert!(
        submit(
            &mut world,
            1,
            Command::District {
                action: DistrictAction::DeliverParcel,
                at: intake
            }
        )
        .is_err()
    );
    assert_eq!(world, carried);
    let receipt = order(&mut world, 1, DeliverTogether, intake, intake).unwrap();
    let delivered = &world.events()[receipt.event.0 as usize - 1];
    assert_eq!(delivered.participants, [PersonId(1), PersonId(7)]);
    assert_eq!(delivered.causes, [handoff]);
    assert!(matches!(
        view(&world).district.unwrap().relief,
        Some(Relief::HandDelivery)
    ));
    assert_eq!(view(&world).district.unwrap().clinic_stock, 8);
    assert!(!view(&world).companion.unwrap().carrying);
    let memories = view(&world).memories;
    assert_eq!(memories.len(), 1);
    assert_eq!(memories[0].kind, MemoryKind::DeliveredClinicSupplies);
    assert_eq!(memories[0].peer, PersonId(7));
    assert!(order(&mut world, 1, DeliverTogether, intake, intake).is_err());
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn companion_dialogue_requires_contact_and_uses_shared_history_without_writing() {
    let mut world = start();
    let listener = PersonId(1);
    let initial = view(&world);
    let post = initial.companion.unwrap().layout.post;
    let intake = initial.district.unwrap().layout.intake;
    let console = initial.yard.unwrap().layout.console;
    let before = world.clone();
    assert!(world.companion_dialogue(listener, console, post).is_err());
    assert!(
        world
            .companion_dialogue(listener, console, console)
            .is_err()
    );
    let greeting = world.companion_dialogue(listener, post, post).unwrap();
    assert_eq!(greeting.speaker, "Neri Vale");
    assert!(greeting.text.contains("limited service"));
    assert_eq!(world, before);

    order(&mut world, 1, CompanionAction::Invite, post, post).unwrap();
    assert!(world.companion_dialogue(PersonId(3), post, post).is_err());
    assert!(
        world
            .companion_dialogue(listener, console, console)
            .unwrap()
            .text
            .contains("active")
    );
    let bay = collect(&mut world);
    assert!(
        world
            .companion_dialogue(listener, console, console)
            .unwrap()
            .text
            .contains("clear")
    );
    order(&mut world, 1, CompanionAction::HandParcel, bay, bay).unwrap();
    assert!(
        world
            .companion_dialogue(listener, bay, bay)
            .unwrap()
            .text
            .contains("got the parcel")
    );
    order(
        &mut world,
        1,
        CompanionAction::DeliverTogether,
        intake,
        intake,
    )
    .unwrap();
    order(&mut world, 1, CompanionAction::Dismiss, intake, intake).unwrap();

    let saved = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let partner = saved.companion_dialogue(listener, post, post).unwrap();
    let visitor = saved.companion_dialogue(PersonId(3), post, post).unwrap();
    assert!(partner.text.contains("together"));
    assert_eq!(visitor.text, "The clinic intake is open. The sign is lit.");
    assert_eq!(saved, world);
    assert_eq!(saved.replay().unwrap(), saved);
}

#[test]
fn delegated_parcel_can_be_reclaimed_before_dismissal() {
    use CompanionAction::*;
    let mut world = start();
    let post = view(&world).companion.unwrap().layout.post;
    order(&mut world, 1, Invite, post, post).unwrap();
    let bay = collect(&mut world);
    order(&mut world, 1, HandParcel, bay, bay).unwrap();
    order(&mut world, 1, TakeParcelBack, bay, bay).unwrap();
    order(&mut world, 1, Dismiss, bay, bay).unwrap();
    assert_eq!(view(&world).district.unwrap().carrying, 8);
    assert!(!view(&world).companion.unwrap().carrying);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn companion_steps_away_from_clinic_work_and_returns_after_dismissal() {
    use CompanionAction::*;
    let mut world = start();
    let post = view(&world).companion.unwrap().layout.post;
    let intake = view(&world).district.unwrap().layout.intake;
    order(&mut world, 1, Invite, post, post).unwrap();
    collect(&mut world);
    submit(
        &mut world,
        1,
        Command::District {
            action: DistrictAction::DeliverParcel,
            at: intake,
        },
    )
    .unwrap();
    world.advance(1).unwrap();
    let service = |world: &World| {
        world
            .events()
            .iter()
            .find(|e| e.tick == world.tick() && matches!(e.kind, EventKind::Service { .. }))
            .unwrap()
            .participants
            .contains(&PersonId(7))
    };
    assert!(!service(&world));
    order(&mut world, 1, Dismiss, intake, intake).unwrap();
    world.advance(1).unwrap();
    assert!(service(&world));
    assert_eq!(world.replay().unwrap(), world);
}
