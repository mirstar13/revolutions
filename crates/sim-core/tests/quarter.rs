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
        .with_workshop(
            WorkshopLayout::parse(include_str!("../../../scenarios/workshop_shift.toml")).unwrap(),
        )
        .unwrap()
        .with_civic(
            CivicContent::parse(include_str!("../../../scenarios/civic_plaza.toml")).unwrap(),
        )
        .unwrap()
        .with_social_profiles(
            SocialProfiles::parse(include_str!(
                "../../../scenarios/velin_social_profiles.toml"
            ))
            .unwrap(),
        )
        .unwrap()
}

fn quarter() -> QuarterContent {
    QuarterContent::parse(include_str!("../../../scenarios/workers_quarter.toml")).unwrap()
}

fn command(world: &mut World, actor: PersonId, action: Command) -> Result<Receipt> {
    world.submit(
        Controller { character: actor },
        Envelope {
            id: world.next_command_id(),
            actor,
            command: action,
        },
    )
}

#[test]
fn player_work_and_local_ballot_change_the_funded_project() {
    let fixture = quarter();
    let lamps = fixture.layout.lamps_station;
    let closes_day = fixture.layout.closes_day;
    let location = fixture.layout.location;
    let scenario = scenario().with_quarter(fixture).unwrap();
    let workshop = scenario.workshop.clone().unwrap();
    let mut world = World::new(scenario, 42).unwrap();
    let mira = PersonId(1);
    let context = ViewContext::Actor(mira);
    world.bind_local_player().unwrap();
    let choices = world.snapshot(context).unwrap().quarter.unwrap();
    assert_eq!(
        choices
            .homes
            .iter()
            .filter_map(|home| home.resident)
            .collect::<Vec<_>>(),
        [mira]
    );
    assert!(!choices.can_vote);
    let ballot = Command::QuarterBallot {
        project: QuarterProject::WorkshopLamps,
        at: lamps,
    };
    let before = world.clone();
    assert!(
        command(&mut world, mira, ballot.clone())
            .unwrap_err()
            .contains("contribute")
    );
    assert_eq!(world, before);

    for (action, at) in [
        (WorkshopAction::ClaimShift, workshop.desk),
        (WorkshopAction::PackBatch, workshop.bench),
        (WorkshopAction::CompleteShift, workshop.desk),
    ] {
        command(&mut world, mira, Command::Workshop { action, at }).unwrap();
    }
    assert!(world.snapshot(context).unwrap().quarter.unwrap().can_vote);
    let before = world.clone();
    assert!(
        command(
            &mut world,
            mira,
            Command::QuarterBallot {
                project: QuarterProject::WorkshopLamps,
                at: workshop.desk
            }
        )
        .is_err()
    );
    assert!(command(&mut world, PersonId(3), ballot.clone()).is_err());
    assert_eq!(world, before);
    command(&mut world, mira, ballot.clone()).unwrap();
    assert!(command(&mut world, mira, ballot.clone()).is_err());

    let mut restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(
        restored
            .snapshot(context)
            .unwrap()
            .quarter
            .unwrap()
            .own_vote,
        Some(QuarterProject::WorkshopLamps)
    );
    restored.advance(closes_day).unwrap();
    let vote = restored.snapshot(context).unwrap().quarter.unwrap();
    assert_eq!((vote.lamps_votes, vote.shelves_votes), (2, 1));
    assert_eq!(
        vote.resolution,
        Some(QuarterResolution::Built(QuarterProject::WorkshopLamps))
    );
    assert_eq!(restored.institutions()[&InstitutionId(3)].stock, 14);
    let public = restored
        .history(ViewContext::Actor(PersonId(3)), Entity::Location(location))
        .unwrap();
    assert_eq!(public.len(), 1);
    assert!(matches!(public[0].kind, EventKind::QuarterClosed { .. }));
    assert!(public[0].developer_causes.is_none());
    assert!(command(&mut restored, mira, ballot).is_err());
    assert_eq!(restored.replay().unwrap(), restored);
}

#[test]
fn observer_vote_uses_charter_and_only_spends_when_funded() {
    for (cost, quorum, result, stock) in [
        (
            2,
            2,
            QuarterResolution::Built(QuarterProject::MeetingShelves),
            14,
        ),
        (2, 3, QuarterResolution::NoQuorum, 16),
        (16, 2, QuarterResolution::ReserveShort, 8),
    ] {
        let mut content = quarter();
        content.layout.quorum = quorum;
        content.layout.cost = cost;
        let closes = content.layout.closes_day;
        let scenario = scenario().with_quarter(content).unwrap();
        let office = scenario.civic.clone().unwrap();
        let mut world = World::new(scenario, 42).unwrap();
        if cost == 16 {
            command(
                &mut world,
                office.convenor,
                Command::Civic {
                    action: CivicAction::ReleaseClinicReserve,
                    at: office.terminal,
                },
            )
            .unwrap();
        }
        world.advance(closes).unwrap();
        let ballot = world
            .snapshot(ViewContext::Developer)
            .unwrap()
            .quarter
            .unwrap();
        assert_eq!((ballot.lamps_votes, ballot.shelves_votes), (1, 1));
        assert_eq!(ballot.resolution, Some(result));
        assert_eq!(world.institutions()[&office.office].stock, stock);
        assert_eq!(world.replay().unwrap(), world);

        let mut snapshot = serde_json::to_value(&world).unwrap();
        let event = snapshot["events"]
            .as_array_mut()
            .unwrap()
            .iter_mut()
            .find(|event| event["kind"]["QuarterClosed"].is_object())
            .unwrap();
        event["kind"]["QuarterClosed"]["lamps_votes"] = 3.into();
        assert!(World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err());
    }
}
