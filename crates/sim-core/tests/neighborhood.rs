use sim_core::*;
use std::collections::BTreeSet;

fn scenario() -> Scenario {
    Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap()
        .with_district(
            DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap(),
        )
        .unwrap()
}

fn content() -> NeighborhoodContent {
    NeighborhoodContent::parse(include_str!("../../../scenarios/velin_residents.toml")).unwrap()
}

fn view(world: &World) -> NeighborhoodView {
    world
        .snapshot(ViewContext::Actor(PersonId(1)))
        .unwrap()
        .neighborhood
        .unwrap()
}

#[test]
fn accepted_velin_fixture_keeps_its_1000_day_digest() {
    let mut world = World::new(scenario().with_neighborhood(content()).unwrap(), 42).unwrap();
    world.advance(1_000).unwrap();
    assert_eq!(world.events().len(), 16_612);
    // Recorded by the accepted fixture at db2fd0f before changing journal staging.
    assert_eq!(
        world.digest().unwrap(),
        "38cf9fd1daf4bb556068af526804d8c455d4113357971049c776060d02602b9c"
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn roster_and_visible_subset_remain_distinct_through_simulation_and_reload() {
    let mut world = World::new(scenario().with_neighborhood(content()).unwrap(), 42).unwrap();
    let ids = world.people().keys().copied().collect::<BTreeSet<_>>();
    assert_eq!(ids.len(), 100);
    let initial = view(&world);
    assert_eq!(initial.routines.values().sum::<usize>(), 99);
    assert_eq!(initial.street.len(), 16);
    assert_eq!(
        initial
            .street
            .iter()
            .map(|p| p.id)
            .collect::<BTreeSet<_>>()
            .len(),
        initial.street.len()
    );
    assert!(
        initial
            .street
            .iter()
            .all(|p| ids.contains(&p.id) && p.id != PersonId(1))
    );
    assert!(initial.street.iter().any(|p| p.id.0 > 12));

    world.advance(8).unwrap();
    let changed = view(&world);
    assert_ne!(initial.street, changed.street);
    assert_eq!(ids, world.people().keys().copied().collect());
    let reloaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(changed, view(&reloaded));
    assert_eq!(world, reloaded.replay().unwrap());
    assert!(
        world
            .snapshot(ViewContext::Actor(PersonId(2)))
            .unwrap()
            .neighborhood
            .is_none()
    );
}

#[test]
fn authoritative_work_rotations_feed_service_and_production_records() {
    let mut world = World::new(scenario().with_neighborhood(content()).unwrap(), 42).unwrap();
    let assigned = world
        .people()
        .values()
        .filter(|person| person.shift_offset.is_some())
        .find(|person| person.employment == Some(InstitutionId(2)))
        .unwrap()
        .id;
    let offset = u64::from(world.people()[&assigned].shift_offset.unwrap());
    let mut worked = BTreeSet::new();
    for day in 1..=7 {
        world.advance(1).unwrap();
        let event = world
            .events()
            .iter()
            .find(|e| e.tick == day && matches!(e.kind, EventKind::Produced { .. }))
            .unwrap();
        assert_eq!(
            event.participants.contains(&assigned),
            (day + offset) % 7 < 5
        );
        assert!(event.participants.contains(&PersonId(4)));
        if event.participants.contains(&assigned) {
            worked.insert(day);
        }
        let neighborhood = view(&world);
        assert_eq!(
            neighborhood.routines[&Activity::WorkshopShift],
            event.participants.len()
        );
        let inspection = world.snapshot(ViewContext::Developer).unwrap();
        let worker = inspection
            .people
            .iter()
            .find(|person| person.id == assigned)
            .unwrap();
        assert_eq!(
            worker.scheduled_activity == Some(Activity::WorkshopShift),
            event.participants.contains(&assigned),
        );
        if let Some(service) = world
            .events()
            .iter()
            .find(|e| e.tick == day && matches!(e.kind, EventKind::Service { .. }))
        {
            assert_eq!(
                neighborhood.routines[&Activity::ClinicShift],
                service.participants.len()
            );
        }
    }
    assert_eq!(worked.len(), 5);
}

#[test]
fn optional_population_preserves_legacy_scope_and_rejects_bad_content() {
    let older = World::new(scenario(), 42).unwrap();
    assert_eq!(older.people().len(), 12);
    assert!(
        older
            .snapshot(ViewContext::Developer)
            .unwrap()
            .neighborhood
            .is_none()
    );
    assert_eq!(
        older,
        World::from_snapshot(&older.canonical_bytes().unwrap()).unwrap()
    );

    let mut duplicate = content();
    duplicate.residents[0].id = PersonId(1);
    assert!(
        scenario()
            .with_neighborhood(duplicate)
            .unwrap_err()
            .contains("duplicate")
    );
    let mut invalid_path = content();
    invalid_path.layout.paths[0].slots = 0;
    assert!(scenario().with_neighborhood(invalid_path).is_err());
    let mut invalid_shift = content();
    let resident = invalid_shift
        .residents
        .iter_mut()
        .find(|person| person.shift_offset.is_some())
        .unwrap();
    resident.shift_offset = Some(7);
    assert!(scenario().with_neighborhood(invalid_shift).is_err());
}
