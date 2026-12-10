use sim_core::*;

fn start() -> (World, WorkshopLayout) {
    start_with_payroll(None)
}

fn start_with_payroll(payroll: Option<u64>) -> (World, WorkshopLayout) {
    let mut layout =
        WorkshopLayout::parse(include_str!("../../../scenarios/workshop_shift.toml")).unwrap();
    if let Some(payroll) = payroll {
        layout.opening_payroll = payroll;
    }
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap()
        .with_district(
            DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap(),
        )
        .unwrap()
        .with_workshop(layout.clone())
        .unwrap();
    (World::new(scenario, 42).unwrap(), layout)
}

fn action(world: &mut World, actor: u32, action: WorkshopAction, at: YardPoint) -> Result<Receipt> {
    let character = PersonId(actor);
    world.submit(
        Controller { character },
        Envelope {
            id: world.next_command_id(),
            actor: character,
            command: Command::Workshop { action, at },
        },
    )
}

fn view(world: &World, actor: u32) -> WorkshopView {
    world
        .snapshot(ViewContext::Actor(PersonId(actor)))
        .unwrap()
        .workshop
        .unwrap()
}

#[test]
fn shift_pays_once_and_adds_real_stock_after_reloading_the_packed_batch() {
    use WorkshopAction::*;
    let (mut world, layout) = start();
    let original_stock = world.institutions()[&InstitutionId(2)].stock;
    let original_balance = world.people()[&PersonId(1)].balance;
    let claim = action(&mut world, 1, ClaimShift, layout.desk)
        .unwrap()
        .event;
    let pack = action(&mut world, 1, PackBatch, layout.bench)
        .unwrap()
        .event;
    assert_eq!(view(&world, 1).status, WorkshopStatus::ReturnToDesk);
    assert_eq!(world.people()[&PersonId(1)].balance, original_balance);
    assert_eq!(
        world.institutions()[&InstitutionId(2)].stock,
        original_stock
    );
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let complete = action(&mut world, 1, CompleteShift, layout.desk)
        .unwrap()
        .event;
    let stats = view(&world, 1);
    assert_eq!(stats.status, WorkshopStatus::ClosedToday);
    assert_eq!(stats.payroll, layout.opening_payroll - layout.wage);
    assert_eq!(
        world.people()[&PersonId(1)].balance,
        original_balance + layout.wage
    );
    assert_eq!(
        world.institutions()[&InstitutionId(2)].stock,
        original_stock + layout.supply_units
    );
    assert_eq!(world.resource_totals().1, layout.supply_units);
    assert_eq!(world.events()[pack.0 as usize - 1].causes, [claim]);
    assert_eq!(world.events()[complete.0 as usize - 1].causes, [pack]);
    let once = world.clone();
    assert!(action(&mut world, 1, CompleteShift, layout.desk).is_err());
    assert!(action(&mut world, 3, ClaimShift, layout.desk).is_err());
    assert_eq!(world, once);
    world.advance(1).unwrap();
    assert_eq!(view(&world, 1).status, WorkshopStatus::Available);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn rejects_contention_remote_work_and_early_checkout_then_releases_cancelled_shift() {
    use WorkshopAction::*;
    let (mut world, layout) = start();
    let initial = world.clone();
    assert!(action(&mut world, 1, ClaimShift, layout.bench).is_err());
    assert!(action(&mut world, 1, PackBatch, layout.bench).is_err());
    assert_eq!(world, initial);
    action(&mut world, 1, ClaimShift, layout.desk).unwrap();
    assert_eq!(view(&world, 3).status, WorkshopStatus::Busy);
    let reserved = world.clone();
    assert!(action(&mut world, 3, ClaimShift, layout.desk).is_err());
    assert!(action(&mut world, 3, CancelShift, layout.desk).is_err());
    assert!(action(&mut world, 1, CompleteShift, layout.desk).is_err());
    assert_eq!(world, reserved);
    action(&mut world, 1, PackBatch, layout.bench).unwrap();
    action(&mut world, 1, CancelShift, layout.desk).unwrap();
    assert_eq!(view(&world, 1).payroll, layout.opening_payroll);
    assert_eq!(world.resource_totals().1, 0);
    action(&mut world, 3, ClaimShift, layout.desk).unwrap();
    assert_eq!(view(&world, 3).status, WorkshopStatus::PackBatch);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn finite_payroll_and_in_progress_orders_survive_day_rollover() {
    use WorkshopAction::*;
    let (mut world, layout) = start_with_payroll(Some(6));
    action(&mut world, 1, ClaimShift, layout.desk).unwrap();
    world.advance(1).unwrap();
    assert_eq!(view(&world, 1).status, WorkshopStatus::PackBatch);
    action(&mut world, 1, PackBatch, layout.bench).unwrap();
    action(&mut world, 1, CompleteShift, layout.desk).unwrap();
    world.advance(1).unwrap();
    assert_eq!(view(&world, 1).status, WorkshopStatus::NoFunds);
    assert!(action(&mut world, 3, ClaimShift, layout.desk).is_err());
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn rejects_restoring_an_already_paid_batch_as_pending_in_a_snapshot() {
    use WorkshopAction::*;
    let (mut world, layout) = start();
    action(&mut world, 1, ClaimShift, layout.desk).unwrap();
    action(&mut world, 1, PackBatch, layout.bench).unwrap();
    let pending: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    action(&mut world, 1, CompleteShift, layout.desk).unwrap();
    let mut paid: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    paid["workshop"]["shift"] = pending["workshop"]["shift"].clone();
    assert!(
        World::from_snapshot(&serde_json::to_vec(&paid).unwrap())
            .unwrap_err()
            .contains("workshop state diverges")
    );
}
