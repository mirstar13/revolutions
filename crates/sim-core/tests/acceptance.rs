use sim_core::*;

fn scenario() -> Scenario {
    Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).expect("fixture")
}
fn world(seed: u64) -> World {
    World::new(scenario(), seed).expect("world")
}
fn submit(w: &mut World, actor: u32, command: Command) -> Result<Receipt> {
    w.submit(
        Controller {
            character: PersonId(actor),
        },
        Envelope {
            id: w.next_command_id(),
            actor: PersonId(actor),
            command,
        },
    )
}
#[test]
fn t01_t03_independent_runs_and_external_replay() {
    let mut a = world(42);
    let mut b = world(42);
    for w in [&mut a, &mut b] {
        w.advance(3).unwrap();
        submit(
            w,
            1,
            Command::Join {
                organization: OrgId(2),
            },
        )
        .unwrap();
        submit(
            w,
            1,
            Command::Transfer {
                recipient: PersonId(3),
                amount: 17,
            },
        )
        .unwrap();
        w.advance(57).unwrap();
    }
    assert_eq!(a.digest().unwrap(), b.digest().unwrap());
    assert_eq!(a.events(), b.events());
    assert_eq!(a, a.replay().unwrap());
}
#[test]
fn t02_snapshot_preserves_pending_shipments_rng_allocators_and_schedule() {
    let mut a = world(42);
    a.advance(1).unwrap();
    assert_eq!(a.shipments().len(), 1);
    let mut b = World::from_snapshot(&a.canonical_bytes().unwrap()).unwrap();
    a.advance(59).unwrap();
    b.advance(59).unwrap();
    assert_eq!(a, b);
}
#[test]
fn t04_different_seeds_change_observable_affiliations_and_preserve_invariants() {
    let mut a = world(42);
    let mut b = world(43);
    a.advance(60).unwrap();
    b.advance(60).unwrap();
    // Compare behavior, not digests containing different seed metadata.
    let affiliations = |w: &World| {
        w.people()
            .values()
            .map(|p| p.memberships.clone())
            .collect::<Vec<_>>()
    };
    assert_ne!(affiliations(&a), affiliations(&b));
    a.validate().unwrap();
    b.validate().unwrap();
}
#[test]
fn t05_invalid_content_and_snapshots_fail_without_partial_changes() {
    let mut s = scenario();
    s.people[0].location = LocationId(999);
    assert!(World::new(s, 42).unwrap_err().contains("reference"));
    let mut s = scenario();
    s.locations[1].parent = Some(LocationId(3));
    s.locations[2].parent = Some(LocationId(2));
    assert!(s.validate().unwrap_err().contains("cycle"));
    let mut s = scenario();
    s.people.push(s.people[0].clone());
    assert!(s.validate().is_err());
    let mut s = scenario();
    s.locations[0].support.neutral = u16::MAX;
    assert!(s.validate().is_err());
    let mut w = world(1);
    let before = w.clone();
    assert!(w.advance(MAX_DAYS + 1).is_err());
    assert_eq!(w, before);
    let mut data: serde_json::Value =
        serde_json::from_slice(&w.canonical_bytes().unwrap()).unwrap();
    data["schema"] = 999.into();
    assert!(
        World::from_snapshot(&serde_json::to_vec(&data).unwrap())
            .unwrap_err()
            .contains("unsupported")
    );
    data["schema"] = 1.into();
    data["people"]["1"]["location"] = 999.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&data).unwrap()).is_err());
}
#[test]
fn t06_t12_t13_autonomous_history_and_real_opportunity_resolution() {
    let mut w = world(42);
    w.advance(60).unwrap();
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Joined { .. }))
    );
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Left { .. }))
    );
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind,EventKind::Service {consumed,..} if consumed>0))
    );
    assert!(matches!(
        w.opportunity(),
        Some(Opportunity::Resolved { .. })
    ));
    let resolutions: Vec<_> = w
        .events()
        .iter()
        .filter(|e| e.kind == EventKind::OpportunityResolved)
        .collect();
    assert_eq!(resolutions.len(), 1);
    assert!(resolutions[0].causes.iter().any(|id| {
        w.events()
            .iter()
            .any(|e| e.id == *id && matches!(e.kind, EventKind::ShipmentArrived { .. }))
    }));
    let timeline = w
        .history(ViewContext::Developer, Entity::Person(PersonId(4)))
        .unwrap();
    assert!(timeline.len() > 3);
    assert!(timeline.windows(2).all(|p| p[0].tick <= p[1].tick));
    for e in w.events() {
        for cause in &e.causes {
            assert!(
                w.events()
                    .iter()
                    .any(|old| old.id == *cause && old.id < e.id)
            );
        }
    }
    w.validate().unwrap();
}
#[test]
fn t07_unauthorized_inactive_and_duplicate_inputs_are_atomic() {
    let mut w = world(42);
    let before = w.clone();
    assert!(
        submit(
            &mut w,
            1,
            Command::Dispatch {
                source: InstitutionId(2),
                destination: InstitutionId(1),
                amount: 2
            }
        )
        .is_err()
    );
    assert_eq!(w, before);
    let envelope = Envelope {
        id: w.next_command_id(),
        actor: PersonId(1),
        command: Command::Join {
            organization: OrgId(2),
        },
    };
    assert!(
        w.submit(
            Controller {
                character: PersonId(2)
            },
            envelope.clone()
        )
        .is_err()
    );
    assert_eq!(w, before);
    w.submit(
        Controller {
            character: PersonId(1),
        },
        envelope.clone(),
    )
    .unwrap();
    let accepted = w.clone();
    assert!(
        w.submit(
            Controller {
                character: PersonId(1)
            },
            envelope
        )
        .is_err()
    );
    assert_eq!(w, accepted);
    let mut s = scenario();
    s.people[0].active = false;
    let mut w = World::new(s, 42).unwrap();
    let before = w.clone();
    assert!(
        submit(
            &mut w,
            1,
            Command::Join {
                organization: OrgId(2)
            }
        )
        .is_err()
    );
    assert_eq!(w, before);
    // Officers transfer their office through a validated command, not direct field mutation.
    let mut w = world(42);
    submit(
        &mut w,
        4,
        Command::Appoint {
            institution: InstitutionId(2),
            successor: PersonId(8),
        },
    )
    .unwrap();
    assert_eq!(w.institutions()[&InstitutionId(2)].officer, PersonId(8));
    let before = w.clone();
    assert!(
        submit(
            &mut w,
            4,
            Command::Dispatch {
                source: InstitutionId(2),
                destination: InstitutionId(1),
                amount: 1
            }
        )
        .is_err()
    );
    assert_eq!(w, before);
}
#[test]
fn t08_t09_control_is_not_support_ownership_or_institution_identity() {
    let mut w = world(42);
    w.advance(9).unwrap();
    let support = w.locations()[&LocationId(2)].support.clone();
    let institution = w.institutions()[&InstitutionId(1)].clone();
    assert_eq!(w.locations()[&LocationId(2)].controller, OrgId(1));
    w.advance(1).unwrap();
    assert_eq!(w.locations()[&LocationId(2)].controller, OrgId(2));
    assert_eq!(w.locations()[&LocationId(2)].support, support);
    let after = &w.institutions()[&InstitutionId(1)];
    assert_eq!(
        (after.id, after.owner, after.operator, after.location),
        (
            institution.id,
            institution.owner,
            institution.operator,
            institution.location
        )
    );
}
#[test]
fn t10_conservation_and_insufficient_funds_or_stock_are_atomic() {
    let mut w = world(42);
    let money: u64 = w.people().values().map(|p| p.balance).sum();
    submit(
        &mut w,
        1,
        Command::Transfer {
            recipient: PersonId(3),
            amount: 20,
        },
    )
    .unwrap();
    assert_eq!(w.people()[&PersonId(1)].balance, 80);
    assert_eq!(w.people()[&PersonId(3)].balance, 120);
    let before = w.clone();
    assert!(
        submit(
            &mut w,
            1,
            Command::Transfer {
                recipient: PersonId(3),
                amount: 81
            }
        )
        .is_err()
    );
    assert_eq!(w, before);
    assert!(
        submit(
            &mut w,
            4,
            Command::Dispatch {
                source: InstitutionId(2),
                destination: InstitutionId(1),
                amount: 13
            }
        )
        .is_err()
    );
    assert_eq!(w, before);
    submit(
        &mut w,
        4,
        Command::Dispatch {
            source: InstitutionId(2),
            destination: InstitutionId(1),
            amount: 5,
        },
    )
    .unwrap();
    assert_eq!(w.institutions()[&InstitutionId(2)].stock, 7);
    assert_eq!(w.institutions()[&InstitutionId(1)].stock, 0); // no teleportation
    assert_eq!(w.shipments()[0].amount, 5);
    w.advance(60).unwrap();
    let (initial, produced, consumed) = w.resource_totals();
    assert_eq!(
        initial + produced,
        consumed
            + w.institutions().values().map(|i| i.stock).sum::<u64>()
            + w.shipments().iter().map(|s| s.amount).sum::<u64>()
    );
    assert_eq!(money, w.people().values().map(|p| p.balance).sum::<u64>());
}
#[test]
fn t11_t14_reports_are_contradictory_scoped_and_queries_are_read_only() {
    let mut w = world(42);
    w.advance(30).unwrap();
    let before = w.clone();
    assert_eq!(w.claims().len(), 2);
    assert_eq!(w.claims()[0].about, w.claims()[1].about);
    assert_ne!(w.claims()[0].assertion, w.claims()[1].assertion);
    let ordinary = w.snapshot(ViewContext::Actor(PersonId(1))).unwrap();
    let courier = w.snapshot(ViewContext::Actor(PersonId(4))).unwrap();
    assert_eq!(ordinary.reports.len(), 1);
    assert_eq!(courier.reports.len(), 2);
    let timeline = w
        .history(
            ViewContext::Actor(PersonId(1)),
            Entity::Location(LocationId(2)),
        )
        .unwrap();
    assert!(
        timeline
            .iter()
            .all(|e| !matches!(e.kind, EventKind::SupplyIncident { .. })
                && e.developer_id.is_none()
                && e.developer_causes.is_none())
    );
    let json = serde_json::to_string(&ordinary).unwrap();
    assert!(!json.contains("misplaced\":") && !json.contains("about") && !json.contains("rng"));
    assert!(
        w.history(ViewContext::Developer, Entity::Person(PersonId(2)))
            .unwrap()
            .iter()
            .any(|e| matches!(e.kind, EventKind::SupplyIncident { .. }))
    );
    for _ in 0..10 {
        w.snapshot(ViewContext::Developer).unwrap();
        w.history(
            ViewContext::Actor(PersonId(1)),
            Entity::Organization(OrgId(3)),
        )
        .unwrap();
    }
    assert_eq!(w, before);
}

#[test]
fn t11_private_objective_reason_is_not_inferable_from_public_read_models() {
    // Before the first membership decision, only the private incident explanation differs.
    let mut a = world(42);
    a.advance(5).unwrap();
    let explanation = |w: &World| {
        w.events()
            .iter()
            .find_map(|e| {
                if let EventKind::SupplyIncident { misplaced } = e.kind {
                    Some(misplaced)
                } else {
                    None
                }
            })
            .unwrap()
    };
    let b = (43..100)
        .find_map(|seed| {
            let mut w = world(seed);
            w.advance(5).unwrap();
            (explanation(&w) != explanation(&a)).then_some(w)
        })
        .expect("a different private explanation");
    let actor = ViewContext::Actor(PersonId(1));
    assert_eq!(
        serde_json::to_value(a.snapshot(actor).unwrap()).unwrap(),
        serde_json::to_value(b.snapshot(actor).unwrap()).unwrap()
    );
    for id in 1..=12 {
        assert_eq!(
            a.history(actor, Entity::Person(PersonId(id))).unwrap(),
            b.history(actor, Entity::Person(PersonId(id))).unwrap()
        );
    }
    for id in 1..=3 {
        assert_eq!(
            a.history(actor, Entity::Location(LocationId(id))).unwrap(),
            b.history(actor, Entity::Location(LocationId(id))).unwrap()
        );
        assert_eq!(
            a.history(actor, Entity::Organization(OrgId(id))).unwrap(),
            b.history(actor, Entity::Organization(OrgId(id))).unwrap()
        );
    }
    for id in 1..=2 {
        assert_eq!(
            a.history(actor, Entity::Institution(InstitutionId(id)))
                .unwrap(),
            b.history(actor, Entity::Institution(InstitutionId(id)))
                .unwrap()
        );
    }
}

#[test]
fn checked_production_overflow_rolls_back_an_entire_advance() {
    let mut s = scenario();
    s.production_per_day = 7;
    s.service_per_day = 1;
    s.shipment_days = 6;
    s.incident_day = 2;
    s.membership_period = 1;
    s.control_day = 1;
    for institution in &mut s.institutions {
        institution.stock = if institution.id == s.factory {
            u64::MAX - 9
        } else {
            0
        };
    }
    let mut w = World::new(s, 42).unwrap();
    let before = w.clone();
    // Day one produces, dispatches and records autonomous commands. Day two
    // adds incident claims before production fails. All journal appends must roll back.
    assert!(w.advance(2).unwrap_err().contains("stock overflow"));
    assert_eq!(w, before);
    w.advance(1).unwrap();
    assert_eq!(w.shipments().len(), 1);
    assert!(w.next_command_id() > 2);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn keyed_support_replays_sparse_factions_and_binds_another_protagonist() {
    for ids in [vec![4, 17], vec![4, 17, 26, 91]] {
        let mut s = scenario();
        let org = |old: OrgId| OrgId(ids[(old.0 as usize - 1) % ids.len()]);
        s.organizations = ids
            .iter()
            .map(|id| Organization {
                id: OrgId(*id),
                name: format!("Registry {id}"),
                appearance: Some(FactionAppearance {
                    color_rgb: [80, 145, *id as u8],
                    emblem: "◇".into(),
                }),
            })
            .collect();
        for p in &mut s.people {
            p.memberships = p.memberships.iter().copied().map(org).collect();
        }
        for site in &mut s.institutions {
            site.owner = org(site.owner);
            site.operator = org(site.operator);
        }
        for l in &mut s.locations {
            l.controller = org(l.controller);
            l.successor = org(l.successor);
            let mut factions = ids
                .iter()
                .map(|id| (OrgId(*id), 0))
                .collect::<std::collections::BTreeMap<_, u16>>();
            for (id, share) in &l.support.factions {
                *factions.get_mut(&org(*id)).unwrap() += share;
            }
            l.support.factions = factions;
        }
        s.neutral_actor = PersonId(2);
        s.people
            .iter_mut()
            .find(|p| p.id == s.neutral_actor)
            .unwrap()
            .memberships
            .clear();
        let mut invalid = s.clone();
        invalid.locations[0].support.factions.insert(OrgId(99), 0);
        assert!(invalid.validate().is_err());
        let mut invalid_style = s.clone();
        invalid_style.organizations[0]
            .appearance
            .as_mut()
            .unwrap()
            .emblem = "too long".into();
        assert!(invalid_style.validate().is_err());
        let mut world = World::new(s, 42).unwrap();
        let view = world.snapshot(ViewContext::Developer).unwrap();
        let style = view
            .organizations
            .iter()
            .find(|org| org.id == OrgId(17))
            .unwrap()
            .appearance
            .as_ref()
            .unwrap();
        assert_eq!(style.color_rgb, [80, 145, 17]);
        let actor = world.player_controller().character;
        assert_eq!(actor, PersonId(2));
        submit(
            &mut world,
            actor.0,
            Command::Join {
                organization: OrgId(17),
            },
        )
        .unwrap();
        world.advance(60).unwrap();
        assert_eq!(
            World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap(),
            world.replay().unwrap()
        );
    }
}

#[test]
fn keyed_scenario_text_and_configured_station_reach() {
    let source = include_str!("../../../scenarios/industrial_district.toml").replace(
        "[2500, 2500, 2500, 2500]",
        "{ factions = { 1 = 2500, 2 = 2500, 3 = 2500 }, neutral = 2500 }",
    );
    let scenario = Scenario::parse(&source)
        .unwrap()
        .with_yard(YardLayout::parse(include_str!("../../../scenarios/service_yard.toml")).unwrap())
        .unwrap();
    let mut district =
        DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml")).unwrap();
    district.contact.radius_cm = 100;
    let intake = district.intake;
    let mut w = World::new(scenario.with_district(district).unwrap(), 42).unwrap();
    let actor = w.player_controller().character.0;
    let ask = |dx| Command::District {
        action: DistrictAction::AskClinic,
        at: YardPoint {
            x: intake.x + dx,
            z: intake.z,
        },
    };
    let before = w.clone();
    assert!(submit(&mut w, actor, ask(101)).is_err());
    assert_eq!(before, w);
    submit(&mut w, actor, ask(100)).unwrap();
    assert_eq!(
        World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap(),
        w.replay().unwrap()
    );
}

#[test]
fn local_control_preserves_player_affiliations_and_releases_the_previous_character() {
    let mut world = world(42);
    // Keep an older campaign's autonomous decisions before the first local binding.
    world.advance(7).unwrap();
    let mut world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world.replay().unwrap(), world);
    let player = world.player_controller().character;
    assert!(!world.people()[&player].memberships.is_empty());
    world.bind_local_player().unwrap();
    let bound = world.clone();
    world.bind_local_player().unwrap();
    assert_eq!(world, bound);
    let before = world.people()[&player].memberships.clone();
    let tick = world.tick();
    world.advance(14).unwrap();
    assert_eq!(world.people()[&player].memberships, before);
    let politics = |event: &&Event| {
        matches!(
            event.kind,
            EventKind::Joined { .. } | EventKind::Left { .. }
        )
    };
    assert!(
        world
            .events()
            .iter()
            .filter(politics)
            .any(|event| event.tick > tick && event.participants != [player])
    );
    assert!(
        !world
            .events()
            .iter()
            .filter(politics)
            .any(|event| event.tick > tick && event.participants == [player])
    );

    let next = PersonId(2);
    let assignment = Command::BindPlayer { character: next };
    let before = world.clone();
    assert!(submit(&mut world, next.0, assignment.clone()).is_err());
    assert!(
        submit(
            &mut world,
            player.0,
            Command::BindPlayer {
                character: PersonId(999)
            }
        )
        .is_err()
    );
    assert_eq!(world, before);
    submit(&mut world, player.0, assignment).unwrap();
    world = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(world.player_controller().character, next);
    let tick = world.tick();
    let before = world.people()[&next].memberships.clone();
    world.advance(7).unwrap();
    assert_eq!(world.people()[&next].memberships, before);
    assert!(
        world
            .events()
            .iter()
            .filter(politics)
            .any(|event| event.tick > tick && event.participants == [player])
    );

    let faction = OrgId(2);
    let player_choice = if before.contains(&faction) {
        Command::Leave {
            organization: faction,
        }
    } else {
        Command::Join {
            organization: faction,
        }
    };
    submit(&mut world, next.0, player_choice).unwrap();
    assert_ne!(world.people()[&next].memberships, before);
    assert_eq!(world.replay().unwrap(), world);

    let mut snapshot: serde_json::Value =
        serde_json::from_slice(&world.canonical_bytes().unwrap()).unwrap();
    snapshot["player_character"] = serde_json::json!(player);
    assert!(World::from_snapshot(&serde_json::to_vec(&snapshot).unwrap()).is_err());
}
