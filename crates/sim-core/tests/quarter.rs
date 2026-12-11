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

#[test]
fn shared_tools_enforce_local_custody_and_survive_replay() {
    let layout = InventoryLayout::parse(include_str!(
        "../../../scenarios/workers_quarter_inventory.toml"
    ))
    .unwrap();
    let lending = &layout.containers[0];
    let home = &layout.containers[1];
    let neighbor = &layout.containers[2];
    let mira = PersonId(1);
    let oren = PersonId(2);
    let outsider = PersonId(3);
    let first = ItemId(1);
    let second = ItemId(2);
    let take = InventoryAction::Take;
    let store = InventoryAction::Store;
    let mut world = World::new(
        scenario()
            .with_quarter(quarter())
            .unwrap()
            .with_inventory(layout.clone())
            .unwrap(),
        42,
    )
    .unwrap();

    let transfer = |item, action, container: &ContainerLayout| Command::Inventory {
        transfer: InventoryTransfer {
            item,
            action,
            container: container.id,
        },
        at: container.at,
    };
    let before = world.clone();
    assert!(command(&mut world, outsider, transfer(first, take, lending)).is_err());
    assert!(
        command(
            &mut world,
            mira,
            Command::Inventory {
                transfer: InventoryTransfer {
                    item: first,
                    action: take,
                    container: lending.id
                },
                at: home.at,
            }
        )
        .is_err()
    );
    assert_eq!(world, before);

    command(&mut world, mira, transfer(first, take, lending)).unwrap();
    let carried = world.clone();
    assert!(command(&mut world, mira, transfer(second, take, lending)).is_err());
    assert!(command(&mut world, oren, transfer(first, take, lending)).is_err());
    assert!(command(&mut world, oren, transfer(first, store, lending)).is_err());
    assert!(command(&mut world, mira, transfer(first, store, neighbor)).is_err());
    assert_eq!(world, carried);

    command(&mut world, mira, transfer(first, store, home)).unwrap();
    assert!(command(&mut world, oren, transfer(first, take, home)).is_err());
    let other_view = world
        .snapshot(ViewContext::Actor(oren))
        .unwrap()
        .inventory
        .unwrap();
    assert!(!other_view.containers[1].accessible);
    assert!(other_view.containers[1].items.is_empty() && other_view.developer_items.is_none());
    assert!(
        world
            .history(ViewContext::Actor(oren), Entity::Location(LocationId(6)))
            .unwrap()
            .is_empty()
    );
    command(&mut world, mira, transfer(second, take, lending)).unwrap();
    let full = world.clone();
    assert!(command(&mut world, mira, transfer(second, store, home)).is_err());
    assert_eq!(world, full);
    command(&mut world, mira, transfer(second, store, lending)).unwrap();
    command(&mut world, mira, transfer(first, take, home)).unwrap();

    let mut restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert!(
        restored
            .snapshot(ViewContext::Actor(mira))
            .unwrap()
            .inventory
            .unwrap()
            .carried
            .is_some_and(|item| item.id == first)
    );
    let mut changed = serde_json::to_value(&restored).unwrap();
    changed["inventory"]["places"]["1"]["Carried"] = 2.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&changed).unwrap()).is_err());
    let mut changed = serde_json::to_value(&restored).unwrap();
    let movement = changed["events"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|event| event["kind"]["InventoryMoved"].is_object())
        .unwrap();
    movement["kind"]["InventoryMoved"]["transfer"]["item"] = 2.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&changed).unwrap()).is_err());
    command(&mut restored, mira, transfer(first, store, lending)).unwrap();
    let observed = restored
        .snapshot(ViewContext::Developer)
        .unwrap()
        .inventory
        .unwrap();
    assert_eq!(
        observed
            .developer_items
            .unwrap()
            .iter()
            .map(|item| item.place)
            .collect::<Vec<_>>(),
        [
            ItemPlace::Stored(lending.id),
            ItemPlace::Stored(lending.id),
            ItemPlace::Stored(ContainerId(5))
        ]
    );
    assert_eq!(restored.replay().unwrap(), restored);
}

#[test]
fn quarter_rest_days_move_residents_between_home_and_work() {
    let mut invalid = quarter();
    invalid.layout.homes[0].rest_days = vec![7];
    assert!(scenario().with_quarter(invalid).is_err());

    let mut world = World::new(scenario().with_quarter(quarter()).unwrap(), 42).unwrap();
    world.bind_local_player().unwrap();
    let context = ViewContext::Actor(PersonId(1));
    for (day, at_home, at_work) in [(1, PersonId(2), PersonId(4)), (2, PersonId(4), PersonId(2))] {
        world.advance(1).unwrap();
        let produced = world
            .events()
            .iter()
            .find(|event| event.tick == day && matches!(event.kind, EventKind::Produced { .. }))
            .unwrap();
        assert!(!produced.participants.contains(&at_home));
        assert!(produced.participants.contains(&at_work));
        let memories = world
            .snapshot(ViewContext::Actor(at_work))
            .unwrap()
            .memories;
        assert_eq!(memories.len(), 6);
        assert!(memories.iter().all(|memory| {
            memory.day == day
                && memory.kind == MemoryKind::WorkshopCrew
                && memory.peer != at_work
                && produced.participants.contains(&memory.peer)
        }));
        let observed = world.snapshot(context).unwrap().neighborhood.unwrap();
        let residents: Vec<_> = observed
            .street
            .iter()
            .filter(|resident| resident.id == at_home)
            .collect();
        assert_eq!(residents.len(), 1);
        assert_eq!(residents[0].activity, Activity::Home);
        assert_eq!(residents[0].start.z, 4520);
        assert!(observed.street.len() <= 16);
    }
    let at_home = PersonId(4);
    command(
        &mut world,
        PersonId(1),
        Command::BindPlayer { character: at_home },
    )
    .unwrap();
    let director = world
        .snapshot(ViewContext::Developer)
        .unwrap()
        .neighborhood
        .unwrap();
    assert!(
        director
            .street
            .iter()
            .all(|resident| resident.id != at_home)
    );
    let loaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(loaded.replay().unwrap(), world);
}

fn charter() -> LendingCharter {
    LendingCharter::parse(include_str!(
        "../../../scenarios/workers_quarter_lending.toml"
    ))
    .unwrap()
}

fn governance_world() -> World {
    let inventory = InventoryLayout::parse(include_str!(
        "../../../scenarios/workers_quarter_inventory.toml"
    ))
    .unwrap();
    let content = scenario()
        .with_quarter(quarter())
        .unwrap()
        .with_inventory(inventory)
        .unwrap()
        .with_lending_charter(charter())
        .unwrap();
    World::new(content, 42).unwrap()
}

fn office_command(world: &mut World, resident: PersonId, action: LendingAction) -> Result<Receipt> {
    let charter = charter();
    let at = match action {
        LendingAction::Delegate { .. } | LendingAction::RevokeDelegate => charter.deputy_station,
        _ => charter.station,
    };
    command(
        world,
        resident,
        Command::LendingOffice {
            office: charter.office,
            action,
            at,
        },
    )
}

#[test]
fn scoped_lending_delegate_can_open_loans_until_the_term_expires() {
    let mut world = governance_world();
    let mira = PersonId(1);
    let ivo = PersonId(4);
    let visitor = PersonId(3);
    world.bind_local_player().unwrap();
    let before = world.clone();
    assert!(office_command(&mut world, mira, LendingAction::Volunteer).is_err());
    assert_eq!(world, before);
    world.advance(1).unwrap();
    let workshop = world
        .snapshot(ViewContext::Actor(mira))
        .unwrap()
        .workshop
        .unwrap()
        .layout;
    for (action, at) in [
        (WorkshopAction::ClaimShift, workshop.desk),
        (WorkshopAction::PackBatch, workshop.bench),
        (WorkshopAction::CompleteShift, workshop.desk),
    ] {
        command(&mut world, mira, Command::Workshop { action, at }).unwrap();
    }
    let charter = charter();
    assert!(
        command(
            &mut world,
            mira,
            Command::LendingOffice {
                office: charter.office,
                action: LendingAction::Volunteer,
                at: charter.deputy_station
            }
        )
        .is_err()
    );
    office_command(&mut world, mira, LendingAction::Volunteer).unwrap();
    assert!(office_command(&mut world, ivo, LendingAction::Volunteer).is_err());
    assert!(office_command(&mut world, visitor, LendingAction::SetPublic { open: true }).is_err());
    assert!(office_command(&mut world, mira, LendingAction::Delegate { to: visitor }).is_err());
    office_command(&mut world, mira, LendingAction::Delegate { to: ivo }).unwrap();
    assert!(office_command(&mut world, ivo, LendingAction::RevokeDelegate).is_err());
    assert!(office_command(&mut world, ivo, LendingAction::Delegate { to: PersonId(2) }).is_err());
    office_command(&mut world, mira, LendingAction::RevokeDelegate).unwrap();
    assert!(office_command(&mut world, ivo, LendingAction::SetPublic { open: true }).is_err());
    office_command(&mut world, mira, LendingAction::Delegate { to: ivo }).unwrap();
    office_command(&mut world, ivo, LendingAction::SetPublic { open: true }).unwrap();

    let cabinet = ContainerId(1);
    let transfer = |action| Command::Inventory {
        transfer: InventoryTransfer {
            action,
            item: ItemId(1),
            container: cabinet,
        },
        at: YardPoint { x: -2680, z: 5100 },
    };
    let visitor_view = world.snapshot(ViewContext::Actor(visitor)).unwrap();
    assert!(visitor_view.memories.is_empty());
    let visitor_inventory = visitor_view.inventory.unwrap();
    assert!(visitor_inventory.containers[0].accessible);
    assert!(!visitor_inventory.containers[1].accessible);
    command(&mut world, visitor, transfer(InventoryAction::Take)).unwrap();

    let mut restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let mira_view = restored.snapshot(ViewContext::Actor(mira)).unwrap();
    assert_eq!(mira_view.memories.len(), 1);
    assert_eq!(mira_view.memories[0].peer, ivo);
    assert_eq!(mira_view.memories[0].kind, MemoryKind::AppointedDeputy);
    assert!(
        restored
            .snapshot(ViewContext::Actor(ivo))
            .unwrap()
            .lending_office
            .unwrap()
            .public_lending
    );
    let courtyard = YardPoint { x: -3230, z: 4520 };
    assert!(
        restored
            .courtyard_dialogue(mira, ivo, courtyard, courtyard)
            .is_err()
    );
    restored.advance(1).unwrap();
    let before_talk = restored.clone();
    let line = restored
        .courtyard_dialogue(mira, ivo, courtyard, courtyard)
        .unwrap();
    assert_eq!(line.speaker, "Ivo Renn");
    assert!(line.text.contains("asked me to help"));
    let away = YardPoint {
        x: courtyard.x,
        z: courtyard.z + 300,
    };
    assert!(
        restored
            .courtyard_dialogue(mira, ivo, away, courtyard)
            .is_err()
    );
    assert!(restored.courtyard_dialogue(mira, ivo, away, away).is_err());
    assert_eq!(restored, before_talk);
    restored.advance(charter.term_days - 1).unwrap();
    let closed = restored.snapshot(ViewContext::Actor(visitor)).unwrap();
    let office = closed.lending_office.unwrap();
    assert!(office.holder_name.is_none() && office.deputy_name.is_none() && !office.public_lending);
    let lending = &closed.inventory.unwrap().containers[0];
    assert!(!lending.accessible && lending.can_store && lending.items.is_empty());
    assert!(office_command(&mut restored, ivo, LendingAction::SetPublic { open: true }).is_err());
    command(&mut restored, visitor, transfer(InventoryAction::Store)).unwrap();
    assert!(command(&mut restored, visitor, transfer(InventoryAction::Take)).is_err());
    assert!(
        restored
            .courtyard_dialogue(mira, ivo, courtyard, courtyard)
            .unwrap()
            .text
            .contains("asked me to help")
    );
    office_command(&mut restored, mira, LendingAction::Volunteer).unwrap();
    assert_eq!(
        restored
            .snapshot(ViewContext::Actor(mira))
            .unwrap()
            .lending_office
            .unwrap()
            .deputy_action,
        Some(LendingAction::Delegate { to: ivo })
    );
    assert_eq!(restored.people()[&mira].employment, None);
    assert_eq!(restored.people()[&ivo].employment, Some(InstitutionId(2)));
    assert_eq!(restored.replay().unwrap(), restored);

    let mut corrupted = serde_json::to_value(&restored).unwrap();
    let opening = corrupted["events"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|event| event["kind"]["LendingOfficeChanged"]["action"]["SetPublic"].is_object())
        .unwrap();
    opening["kind"]["LendingOfficeChanged"]["action"]["SetPublic"]["open"] = false.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&corrupted).unwrap()).is_err());
}

#[test]
fn vacant_lending_office_rotates_among_available_npcs() {
    let mut world = governance_world();
    let charter = charter();
    world.advance(charter.first_auto_day).unwrap();
    let office = |world: &World| {
        world
            .snapshot(ViewContext::Developer)
            .unwrap()
            .lending_office
            .unwrap()
    };
    assert_eq!(office(&world).holder_name.as_deref(), Some("Oren Hale"));
    world.advance(charter.term_days).unwrap();
    assert!(office(&world).holder_name.is_none());
    world.advance(1).unwrap();
    assert_eq!(office(&world).holder_name.as_deref(), Some("Ivo Renn"));
    assert!(!office(&world).public_lending);
    assert_eq!(world.replay().unwrap(), world);
}

fn cooperative_charter() -> CooperativeCharter {
    CooperativeCharter::parse(include_str!(
        "../../../scenarios/courtyard_cooperative.toml"
    ))
    .unwrap()
}

fn cooperative_scenario() -> Scenario {
    scenario().with_quarter(quarter()).unwrap()
}

#[test]
fn cooperative_persists_after_founder_leaves_and_archives_after_last_member() {
    let charter = cooperative_charter();
    let id = charter.organization.id;
    let mira = PersonId(1);
    let ivo = PersonId(4);
    let request = |action| Command::Cooperative {
        action,
        at: charter.station,
    };
    let source = cooperative_scenario()
        .with_cooperative_charter(charter.clone())
        .unwrap();
    let workshop = source.workshop.clone().unwrap();
    let mut world = World::new(source, 42).unwrap();
    world.bind_local_player().unwrap();
    let before = world.clone();
    assert!(command(&mut world, mira, request(CooperativeAction::Found)).is_err());
    assert_eq!(world, before);
    for (action, at) in [
        (WorkshopAction::ClaimShift, workshop.desk),
        (WorkshopAction::PackBatch, workshop.bench),
        (WorkshopAction::CompleteShift, workshop.desk),
    ] {
        command(&mut world, mira, Command::Workshop { action, at }).unwrap();
    }
    assert!(
        command(
            &mut world,
            mira,
            Command::Cooperative {
                action: CooperativeAction::Found,
                at: workshop.desk
            }
        )
        .is_err()
    );
    command(&mut world, mira, request(CooperativeAction::Found)).unwrap();
    let active = world.snapshot(ViewContext::Developer).unwrap();
    assert_eq!(active.organizations.len(), 4);
    assert!(
        active
            .faction_platforms
            .iter()
            .any(|platform| platform.organization == id)
    );
    assert!(
        active
            .locations
            .iter()
            .all(|location| location.controller != id && location.support.factions[&id] == 0)
    );
    assert!(command(&mut world, ivo, Command::Join { organization: id }).is_err());
    world.advance(1).unwrap();
    assert!(world.people()[&ivo].memberships.contains(&id));
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    command(&mut world, mira, request(CooperativeAction::Leave)).unwrap();
    let successor = world
        .snapshot(ViewContext::Actor(mira))
        .unwrap()
        .cooperative
        .unwrap();
    assert_eq!(
        (successor.phase, successor.members, successor.action),
        (CooperativePhase::Active, 1, Some(CooperativeAction::Join))
    );
    command(&mut world, ivo, request(CooperativeAction::Leave)).unwrap();
    assert!(command(&mut world, mira, request(CooperativeAction::Join)).is_err());
    assert!(command(&mut world, mira, request(CooperativeAction::Found)).is_err());
    world.advance(charter.auto_found_day).unwrap();
    let archived = world.snapshot(ViewContext::Developer).unwrap();
    assert_eq!(
        archived.cooperative.unwrap().phase,
        CooperativePhase::Dissolved
    );
    assert!(archived.organizations.iter().any(|org| org.id == id));
    let history = world
        .history(ViewContext::Actor(mira), Entity::Organization(id))
        .unwrap();
    assert_eq!(history.len(), 4);
    assert!(matches!(
        history.last().unwrap().kind,
        EventKind::CooperativeChanged {
            phase: CooperativePhase::Dissolved,
            ..
        }
    ));
    assert_eq!(world.replay().unwrap(), world);
    let mut tampered = serde_json::to_value(&world).unwrap();
    let archived = tampered["events"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|event| event["kind"]["CooperativeChanged"]["phase"] == "Dissolved")
        .unwrap();
    archived["kind"]["CooperativeChanged"]["phase"] = "Active".into();
    assert!(World::from_snapshot(&serde_json::to_vec(&tampered).unwrap()).is_err());
}

#[test]
fn qualified_npc_founds_the_cooperative_without_a_player() {
    let charter = cooperative_charter();
    let mut invalid = charter.clone();
    invalid.organization.id = OrgId(2);
    assert!(
        cooperative_scenario()
            .with_cooperative_charter(invalid)
            .is_err()
    );
    let source = cooperative_scenario()
        .with_cooperative_charter(charter.clone())
        .unwrap();
    let mut world = World::new(source, 42).unwrap();
    world.advance(charter.auto_found_day - 1).unwrap();
    assert_eq!(
        world
            .snapshot(ViewContext::Developer)
            .unwrap()
            .cooperative
            .unwrap()
            .phase,
        CooperativePhase::Proposed
    );
    world.advance(1).unwrap();
    assert!(
        world.people()[&PersonId(4)]
            .memberships
            .contains(&charter.organization.id)
    );
    assert!(
        !world.people()[&PersonId(2)]
            .memberships
            .contains(&charter.organization.id)
    );
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn funded_assembly_project_changes_public_support_with_recorded_evidence() {
    let rules = PublicSentiment::parse(include_str!(
        "../../../scenarios/velin_public_sentiment.toml"
    ))
    .unwrap();
    let fixture = quarter();
    let district = fixture.layout.location;
    let days = fixture.layout.closes_day;
    let source = scenario()
        .with_quarter(fixture)
        .unwrap()
        .with_public_sentiment(rules.clone())
        .unwrap();
    let mut world = World::new(source, 42).unwrap();
    let initial = world.locations()[&district].clone();
    world.advance(days).unwrap();
    let current = &world.locations()[&district];
    let beneficiary = OrgId(3);
    assert_eq!(current.controller, initial.controller);
    assert_eq!(
        current.support.factions[&beneficiary],
        initial.support.factions[&beneficiary] + rules.assembly_funded as u16
    );
    assert_eq!(
        current.support.neutral,
        initial.support.neutral - rules.assembly_funded as u16
    );
    let record = world
        .events()
        .iter()
        .find(|event| {
            event.location == district && matches!(event.kind, EventKind::SupportShifted { .. })
        })
        .unwrap();
    assert!(matches!(
        world.events()[record.causes[0].0 as usize - 1].kind,
        EventKind::QuarterClosed {
            resolution: QuarterResolution::Built(_),
            ..
        }
    ));
    assert_eq!(world.replay().unwrap(), world);
    let mut tampered = serde_json::to_value(&world).unwrap();
    let support = tampered["locations"]["6"]["support"]
        .as_array_mut()
        .unwrap();
    support[2] = (u64::from(current.support.factions[&beneficiary]) + 1).into();
    support[3] = (u64::from(current.support.neutral) - 1).into();
    assert!(World::from_snapshot(&serde_json::to_vec(&tampered).unwrap()).is_err());
}

#[test]
fn repair_counter_sells_finite_stock_and_moves_real_credits() {
    let layout = InventoryLayout::parse(include_str!(
        "../../../scenarios/workers_quarter_inventory.toml"
    ))
    .unwrap();
    let counter = layout
        .containers
        .iter()
        .find(|container| container.sale.is_some())
        .unwrap();
    let sale = counter.sale.unwrap();
    let buyer = PersonId(1);
    let request = |action| Command::Inventory {
        transfer: InventoryTransfer {
            action,
            item: ItemId(3),
            container: counter.id,
        },
        at: counter.at,
    };
    let source = scenario()
        .with_quarter(quarter())
        .unwrap()
        .with_inventory(layout.clone())
        .unwrap();
    let mut poor_source = source.clone();
    poor_source
        .people
        .iter_mut()
        .find(|person| person.id == buyer)
        .unwrap()
        .balance = sale.price - 1;
    let mut poor = World::new(poor_source, 42).unwrap();
    let before = poor.clone();
    assert!(command(&mut poor, buyer, request(InventoryAction::Buy)).is_err());
    assert_eq!(poor, before);

    let mut world = World::new(source, 42).unwrap();
    let buyer_before = world.people()[&buyer].balance;
    let seller_before = world.people()[&sale.merchant].balance;
    assert!(command(&mut world, buyer, request(InventoryAction::Take)).is_err());
    assert!(command(&mut world, sale.merchant, request(InventoryAction::Buy)).is_err());
    command(&mut world, buyer, request(InventoryAction::Buy)).unwrap();
    assert_eq!(world.people()[&buyer].balance, buyer_before - sale.price);
    assert_eq!(
        world.people()[&sale.merchant].balance,
        seller_before + sale.price
    );
    assert!(command(&mut world, buyer, request(InventoryAction::Store)).is_err());
    assert!(command(&mut world, PersonId(3), request(InventoryAction::Buy)).is_err());
    let mut restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    let buyer_view = restored.snapshot(ViewContext::Actor(buyer)).unwrap();
    assert!(
        buyer_view
            .inventory
            .unwrap()
            .carried
            .is_some_and(|item| item.id == ItemId(3))
    );
    assert!(
        buyer_view.memories.iter().any(
            |memory| memory.kind == MemoryKind::BoughtAtCounter && memory.peer == sale.merchant
        )
    );
    assert!(
        restored
            .snapshot(ViewContext::Actor(sale.merchant))
            .unwrap()
            .memories
            .iter()
            .any(|memory| memory.kind == MemoryKind::SoldAtCounter && memory.peer == buyer)
    );
    assert_eq!(restored.replay().unwrap(), world);
    let public = world
        .history(
            ViewContext::Actor(PersonId(3)),
            Entity::Location(LocationId(6)),
        )
        .unwrap();
    assert!(public.is_empty());
    restored.advance(1).unwrap();
    let seller_at = restored
        .snapshot(ViewContext::Actor(buyer))
        .unwrap()
        .neighborhood
        .unwrap()
        .street
        .iter()
        .find(|resident| resident.id == sale.merchant && resident.talk_cm.is_some())
        .unwrap()
        .start;
    let reply = restored
        .courtyard_dialogue(buyer, sale.merchant, seller_at, seller_at)
        .unwrap();
    assert!(reply.text.contains("bought the bench tools"));
}

#[test]
fn legal_title_survives_storage_and_only_sales_transfer_it() {
    let layout = InventoryLayout::parse(include_str!(
        "../../../scenarios/workers_quarter_inventory_v2.toml"
    ))
    .unwrap();
    let mut world = World::new(
        scenario()
            .with_quarter(quarter())
            .unwrap()
            .with_inventory(layout.clone())
            .unwrap(),
        42,
    )
    .unwrap();
    let actor = PersonId(1);
    let transfer = |slot: usize, item, action| Command::Inventory {
        transfer: InventoryTransfer {
            action,
            item: ItemId(item),
            container: layout.containers[slot].id,
        },
        at: layout.containers[slot].at,
    };
    let title = |world: &World, item| {
        let v = world
            .snapshot(ViewContext::Developer)
            .unwrap()
            .inventory
            .unwrap()
            .developer_items
            .unwrap()
            .into_iter()
            .find(|i| i.id == ItemId(item))
            .unwrap();
        (v.owner, v.organization_owner)
    };
    assert_eq!(title(&world, 3), (Some(PersonId(2)), None));
    command(&mut world, actor, transfer(4, 3, InventoryAction::Buy)).unwrap();
    command(&mut world, actor, transfer(1, 3, InventoryAction::Store)).unwrap();
    command(&mut world, actor, transfer(0, 1, InventoryAction::Take)).unwrap();
    assert_eq!(title(&world, 3), (Some(actor), None));
    assert_eq!(title(&world, 1), (None, Some(OrgId(3))));
    assert_eq!(
        World::from_snapshot(&world.canonical_bytes().unwrap())
            .unwrap()
            .replay()
            .unwrap(),
        world
    );
}

#[test]
fn service_outcomes_name_the_operator_at_delivery() {
    let rules = PublicSentiment::parse(include_str!(
        "../../../scenarios/velin_public_sentiment_v2.toml"
    ))
    .unwrap();
    let mut source = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
        .unwrap()
        .with_public_sentiment(rules)
        .unwrap();
    let clinic = source.clinic;
    source
        .institutions
        .iter_mut()
        .find(|i| i.id == clinic)
        .unwrap()
        .stock = 50;
    let operator = source
        .institutions
        .iter()
        .find(|i| i.id == clinic)
        .unwrap()
        .operator;
    let mut world = World::new(source, 42).unwrap();
    world.advance(2).unwrap();
    let event = world
        .events()
        .iter()
        .find(|e| matches!(e.kind, EventKind::Service { .. }))
        .unwrap();
    assert_eq!(event.organizations, [operator]);
    let change = world
        .events()
        .iter()
        .find(|e| {
            e.causes.contains(&event.id) && matches!(e.kind, EventKind::SupportShifted { .. })
        })
        .unwrap();
    assert_eq!(change.organizations, [operator]);
    assert_eq!(world.replay().unwrap(), world);
}

#[test]
fn revoked_delegation_changes_the_former_deputys_view_of_the_holder() {
    let mut source = scenario();
    source.social_profiles.as_mut().unwrap().version = 2;
    let inventory = InventoryLayout::parse(include_str!(
        "../../../scenarios/workers_quarter_inventory.toml"
    ))
    .unwrap();
    let mut world = World::new(
        source
            .with_quarter(quarter())
            .unwrap()
            .with_inventory(inventory)
            .unwrap()
            .with_lending_charter(charter())
            .unwrap(),
        42,
    )
    .unwrap();
    let holder = PersonId(1);
    let deputy = PersonId(4);
    world.bind_local_player().unwrap();
    world.advance(1).unwrap();
    let workshop = world
        .snapshot(ViewContext::Actor(holder))
        .unwrap()
        .workshop
        .unwrap()
        .layout;
    for (action, at) in [
        (WorkshopAction::ClaimShift, workshop.desk),
        (WorkshopAction::PackBatch, workshop.bench),
        (WorkshopAction::CompleteShift, workshop.desk),
    ] {
        command(&mut world, holder, Command::Workshop { action, at }).unwrap();
    }
    office_command(&mut world, holder, LendingAction::Volunteer).unwrap();
    office_command(&mut world, holder, LendingAction::Delegate { to: deputy }).unwrap();
    office_command(&mut world, holder, LendingAction::RevokeDelegate).unwrap();
    let view = world.snapshot(ViewContext::Actor(deputy)).unwrap();
    let tie = view
        .people
        .iter()
        .find(|p| p.id == deputy)
        .unwrap()
        .relationships
        .iter()
        .find(|tie| tie.peer == holder)
        .unwrap();
    assert_eq!(tie.resentment, 5);
    assert!(
        view.memories
            .iter()
            .any(|m| m.peer == holder && m.kind == MemoryKind::LostDelegation)
    );
    assert_eq!(
        World::from_snapshot(&world.canonical_bytes().unwrap())
            .unwrap()
            .replay()
            .unwrap(),
        world
    );
}
