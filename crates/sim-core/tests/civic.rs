use sim_core::*;

fn start() -> World {
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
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
        .with_workshop(
            WorkshopLayout::parse(include_str!("../../../scenarios/workshop_shift.toml")).unwrap(),
        )
        .unwrap()
        .with_civic(
            CivicContent::parse(include_str!("../../../scenarios/civic_plaza.toml")).unwrap(),
        )
        .unwrap();
    World::new(scenario, 42).unwrap()
}

fn run(world: &mut World, actor: u32, command: Command) -> Result<Receipt> {
    let id = PersonId(actor);
    world.submit(
        Controller { character: id },
        Envelope {
            id: world.next_command_id(),
            actor: id,
            command,
        },
    )
}

fn civic(world: &mut World, actor: u32, action: CivicAction, at: YardPoint) -> Result<Receipt> {
    run(world, actor, Command::Civic { action, at })
}

fn view(world: &World) -> SnapshotView {
    world.snapshot(ViewContext::Actor(PersonId(1))).unwrap()
}

fn work(world: &mut World) {
    let work = view(world).workshop.unwrap().layout;
    for (action, at) in [
        (WorkshopAction::ClaimShift, work.desk),
        (WorkshopAction::PackBatch, work.bench),
        (WorkshopAction::CompleteShift, work.desk),
    ] {
        run(world, 1, Command::Workshop { action, at }).unwrap();
    }
}

#[test]
fn three_registries_preserve_independent_affiliations_and_validate_proximity() {
    let mut world = start();
    let layout = view(&world).civic.unwrap().layout;
    let before = world.clone();
    assert!(
        civic(
            &mut world,
            1,
            CivicAction::Join {
                organization: OrgId(2)
            },
            layout.desks[0].at
        )
        .is_err()
    );
    assert_eq!(world, before);
    for desk in &layout.desks {
        civic(
            &mut world,
            1,
            CivicAction::Join {
                organization: desk.organization,
            },
            desk.at,
        )
        .unwrap();
    }
    assert_eq!(world.people()[&PersonId(1)].memberships.len(), 3);
    civic(
        &mut world,
        1,
        CivicAction::Leave {
            organization: OrgId(2),
        },
        layout.desks[1].at,
    )
    .unwrap();
    assert!(world.people()[&PersonId(1)].memberships.contains(&OrgId(3)));
    assert!(!world.people()[&PersonId(1)].memberships.contains(&OrgId(2)));
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn civic_service_unlocks_a_role_that_can_release_actual_reserve_stock() {
    let mut world = start();
    let hall = view(&world).civic.unwrap();
    let terminal = hall.layout.terminal;
    let circle = hall.circle;
    assert_eq!(hall.status, CivicStatus::JoinCircle);
    let unchanged = world.clone();
    assert!(civic(&mut world, 1, CivicAction::ReleaseClinicReserve, terminal).is_err());
    assert_eq!(world, unchanged);
    civic(
        &mut world,
        1,
        CivicAction::Join {
            organization: circle,
        },
        hall.layout.desks[2].at,
    )
    .unwrap();
    assert_eq!(view(&world).civic.unwrap().status, CivicStatus::Contribute);
    assert!(civic(&mut world, 1, CivicAction::RequestStewardship, terminal).is_err());
    work(&mut world);
    assert_eq!(view(&world).civic.unwrap().status, CivicStatus::Request);
    civic(&mut world, 1, CivicAction::RequestStewardship, terminal).unwrap();
    assert!(view(&world).civic.unwrap().can_return);
    assert!(
        run(
            &mut world,
            1,
            Command::Leave {
                organization: circle
            }
        )
        .is_err()
    );

    let workshop_stock = world.institutions()[&InstitutionId(2)].stock;
    civic(&mut world, 1, CivicAction::ReleaseClinicReserve, terminal).unwrap();
    let queued = world.clone();
    assert_eq!(
        world.institutions()[&InstitutionId(2)].stock,
        workshop_stock
    );
    assert_eq!(
        world.institutions()[&hall.layout.office].stock,
        hall.treasury_stock - hall.batch
    );
    assert_eq!(world.shipments()[0].source, hall.layout.office);
    assert_eq!(world.shipments()[0].courier, PersonId(4));
    assert_eq!(world.institutions()[&InstitutionId(1)].stock, 0);
    assert!(civic(&mut world, 1, CivicAction::ReleaseClinicReserve, terminal).is_err());
    assert_eq!(world, queued);

    let mut loaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    loaded.advance(1).unwrap();
    assert!(matches!(
        view(&loaded).district.unwrap().relief,
        Some(Relief::CivicReserve)
    ));
    assert!(view(&loaded).district.unwrap().service_ready);
    civic(&mut loaded, 1, CivicAction::ReturnStewardship, terminal).unwrap();
    assert_eq!(view(&loaded).civic.unwrap().steward, hall.layout.convenor);
    assert_eq!(loaded.people()[&PersonId(1)].employment, None);
    assert_eq!(loaded.replay().unwrap(), loaded);
}

#[test]
fn failed_delegation_wrong_issuer_and_autonomous_control_are_independent() {
    let mut world = start();
    let hall = view(&world).civic.unwrap();
    let terminal = hall.layout.terminal;
    assert!(
        run(
            &mut world,
            hall.layout.convenor.0,
            Command::Dispatch {
                source: hall.layout.office,
                destination: InstitutionId(1),
                amount: 1,
            }
        )
        .is_err()
    );
    work(&mut world);
    civic(
        &mut world,
        1,
        CivicAction::Join {
            organization: hall.circle,
        },
        hall.layout.desks[2].at,
    )
    .unwrap();
    civic(&mut world, 1, CivicAction::RequestStewardship, terminal).unwrap();
    assert!(
        civic(
            &mut world,
            hall.layout.convenor.0,
            CivicAction::ReleaseClinicReserve,
            terminal
        )
        .is_err()
    );
    assert!(
        run(
            &mut world,
            hall.layout.convenor.0,
            Command::Leave {
                organization: hall.circle
            }
        )
        .is_err()
    );
    world.advance(10).unwrap();
    let current = view(&world);
    let new_hall = current.civic.unwrap();
    assert_ne!(new_hall.controller_name, hall.controller_name);
    assert_eq!(new_hall.support_basis_points, hall.support_basis_points);
    assert_eq!(new_hall.steward, PersonId(1));
    assert!(matches!(
        current.district.unwrap().relief,
        Some(Relief::Courier)
    ));
    assert_eq!(new_hall.treasury_stock, hall.treasury_stock);
    assert_eq!(world.replay().unwrap(), world);
}
