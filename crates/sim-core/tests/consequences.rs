use serde_json::json;
use sim_core::*;
#[path = "support/shift.rs"]
mod shift;
use shift::*;
pub const MIRA: PersonId = PersonId(1);
pub const MARA: PersonId = PersonId(103);
pub const ORRA: PersonId = PersonId(102);
pub const VERA: PersonId = PersonId(33);
pub const NERI: PersonId = PersonId(7);

fn view(w: &World, id: PersonId) -> SnapshotView {
    w.snapshot(ViewContext::Actor(id)).unwrap()
}

fn restore(w: &World) -> World {
    let other = World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap();
    assert_eq!(&other, w);
    assert_eq!(other.replay().unwrap(), other);
    other
}

#[test]
fn private_returns_follow_only_a_witnessed_outcome() {
    for escape in [true, false] {
        let mut w = campaign::velin_v7(42).unwrap();
        assert_eq!(w.campaign().unwrap().version, 7);
        let old = campaign::velin_v6(42).unwrap();
        assert_eq!(w.routines(), old.routines());
        assert_eq!(w.people(), old.people());
        for id in [MARA, ORRA, MIRA] {
            assert_eq!(w.appearance(id), old.appearance(id));
        }
        resolve(&mut w, escape).unwrap();
        let cause = w.events().last().unwrap().id;
        assert!(w.claims().is_empty());
        let mut next = restore(&w);
        w.advance(1).unwrap();
        next.advance(1).unwrap();
        assert_eq!(w, next);
        let records = w.claims();
        assert_eq!(records.len(), 2);
        for (c, id) in records.iter().zip([MARA, ORRA]) {
            assert_eq!((c.source, c.tick), (id, 1));
            assert_eq!(c.audience, Audience::Restricted([id, VERA].into()));
            let receipt = &w.events()[c.about.0 as usize - 1];
            assert_eq!(receipt.causes, [cause]);
            assert_eq!(receipt.participants, [id, VERA]);
            assert_eq!(receipt.audience, c.audience);
            assert_eq!(view(&w, id).reports.len(), 1);
            assert!(view(&w, id).reports[0].developer_about.is_none());
        }
        assert_eq!(records[0].assertion.contains("reached"), escape);
        assert_eq!(records[1].assertion.contains("fell back"), escape);
        assert_eq!(view(&w, VERA).reports.len(), 2);
        assert!(
            w.snapshot(ViewContext::Developer)
                .unwrap()
                .reports
                .iter()
                .all(|c| c.developer_about.is_some() && c.developer_audience.is_some())
        );
        for id in [NERI, MIRA, PersonId(4)] {
            assert!(view(&w, id).reports.is_empty());
            let h = w
                .history(
                    ViewContext::Actor(id),
                    Entity::Institution(InstitutionId(3)),
                )
                .unwrap();
            assert!(
                h.iter()
                    .all(|e| !matches!(e.kind, EventKind::TestimonyReceived { .. })
                        && e.developer_id.is_none()
                        && e.developer_causes.is_none())
            );
        }
        let mut after = restore(&w);
        after.advance(7).unwrap();
        assert_eq!(
            after
                .events()
                .iter()
                .filter(|e| matches!(e.kind, EventKind::TestimonyReceived { .. }))
                .count(),
            2
        );
    }
}

#[test]
fn no_disclosure_for_unfinished_or_legacy_encounters() {
    let mut current = campaign::velin_v7(42).unwrap();
    start(&mut current).unwrap();
    let mut old = campaign::velin_v6(42).unwrap();
    resolve(&mut old, true).unwrap();
    for mut w in [current, old] {
        w.advance(7).unwrap();
        assert!(w.claims().iter().all(|c| !c.subject.contains("Salt House")));
        assert!(
            w.events()
                .iter()
                .all(|e| !matches!(e.kind, EventKind::TestimonyReceived { .. }))
        );
        restore(&w);
    }
}

#[test]
fn rejects_fabrication_reassignment_and_early_disclosure() {
    let mut w = campaign::velin_v7(42).unwrap();
    resolve(&mut w, true).unwrap();
    w.advance(1).unwrap();
    let state = serde_json::to_value(&w).unwrap();
    let receipt = w.claims()[0].about.0 - 1;
    for (path, bad) in [
        ("/scenario/campaign/consequences/version".into(), json!(99)),
        ("/claims/0/assertion".into(), json!("invented")),
        ("/claims/0/source".into(), json!(7)),
        ("/claims/0/audience".into(), json!("Public")),
        ("/claims/0/about".into(), json!(1)),
        ("/claims/1".into(), state["claims"][0].clone()),
        (format!("/events/{receipt}/causes"), json!([])),
        (format!("/events/{receipt}/participants/0"), json!(7)),
        ("/review/received".into(), json!(null)),
    ] {
        let mut edited = state.clone();
        *edited.pointer_mut(&path).unwrap() = bad;
        assert!(
            World::from_snapshot(&serde_json::to_vec(&edited).unwrap()).is_err(),
            "{path}"
        );
    }
}

const HALL: InstitutionId = InstitutionId(3);
const PLAZA: LocationId = LocationId(4);
const DIRECTORATE: OrgId = OrgId(1);

fn resident(w: &World, id: PersonId) -> PersonView {
    view(w, id).people.into_iter().find(|p| p.id == id).unwrap()
}

fn interpretation(w: &World, id: PersonId) -> i8 {
    resident(w, id).profile.unwrap().beliefs.local_autonomy
}

fn assert_economy(w: &World, control: &World) {
    assert_eq!(w.resource_totals(), control.resource_totals());
    assert_eq!(w.institutions(), control.institutions());
    assert_eq!(w.routines(), control.routines());
    assert_eq!(w.people()[&MIRA], control.people()[&MIRA]);
    for (id, location) in w.locations() {
        let baseline = &control.locations()[id];
        assert_eq!(location.controller, baseline.controller);
        assert_eq!(location.welfare, baseline.welfare);
        if *id != PLAZA {
            assert_eq!(location.support, baseline.support);
        }
        assert_eq!(
            location.support.neutral + location.support.factions.values().sum::<u16>(),
            10000
        );
    }
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Produced { .. }))
    );
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Service { .. }))
    );
}

#[test]
fn same_seed_trajectories_have_distinct_directed_memories_and_public_causes() {
    use MemoryKind::*;
    let initial = campaign::velin_v7(42).unwrap();
    let mut control = restore(&initial);
    control.advance(7).unwrap();
    let mut unfinished = initial.clone();
    start(&mut unfinished).unwrap();
    unfinished.advance(7).unwrap();
    let mut unfinished = restore(&unfinished);
    assert_eq!(
        unfinished.shift_report(MIRA).unwrap().phase,
        Some(EncounterAction::Begin)
    );
    for world in [&control, &unfinished] {
        assert!(view(world, MARA).memories.is_empty());
        assert!(view(world, ORRA).memories.is_empty());
        assert!(world.events().iter().all(|e| !matches!(
            e.kind,
            EventKind::ReviewOpened
                | EventKind::FindingPublished { .. }
                | EventKind::IncidentInterpreted { .. }
        )));
        assert_eq!(
            world.locations()[&PLAZA].support,
            initial.locations()[&PLAZA].support
        );
    }
    assert_economy(&unfinished, &control);
    submit(&mut unfinished, contact(EncounterAction::Overrun, FLOOR)).unwrap();
    unfinished.advance(3).unwrap();
    assert!(unfinished.events().iter().any(|e| e.tick == 10
        && matches!(
            e.kind,
            EventKind::FindingPublished {
                finding: Finding::AccessUnresolved
            }
        )));
    for (escape, worker, marshal, finding, debit) in [
        (
            true,
            HelpedToSafety,
            ForcedToRetreat,
            Finding::ExitConfirmed,
            12u16,
        ),
        (
            false,
            AttemptedHelp,
            HeldCurfew,
            Finding::AccessUnresolved,
            24u16,
        ),
    ] {
        let mut w = initial.clone();
        resolve(&mut w, escape).unwrap();
        assert_eq!(w.character_condition(MIRA).unwrap().strain > 0, !escape);
        assert_eq!(
            w.shift_report(MIRA).unwrap().phase,
            Some(if escape {
                EncounterAction::Escaped
            } else {
                EncounterAction::Overrun
            })
        );
        for (person, kind) in [(MARA, worker), (ORRA, marshal)] {
            let memories = view(&w, person).memories;
            assert_eq!(memories.len(), 1);
            assert_eq!((memories[0].peer, memories[0].kind), (MIRA, kind));
            let actor = resident(&w, person);
            assert_eq!(actor.relationships.len(), 1);
            let tie = &actor.relationships[0];
            assert_eq!(tie.peer, MIRA);
            assert_eq!(
                tie.trust,
                if person == ORRA {
                    0
                } else if escape {
                    5
                } else {
                    1
                }
            );
            assert_eq!(
                tie.resentment,
                if person == MARA {
                    0
                } else if escape {
                    4
                } else {
                    2
                }
            );
        }
        let mut continuous = w.clone();
        continuous.advance(7).unwrap();
        for day in 1..=3 {
            w = restore(&w);
            w.advance(1).unwrap();
            assert_eq!(interpretation(&w, MIRA), interpretation(&initial, MIRA));
            assert!(interpretation(&w, MARA) > interpretation(&initial, MARA));
            assert!(interpretation(&w, ORRA) < interpretation(&initial, ORRA));
            assert_eq!(
                interpretation(&w, NERI) > interpretation(&initial, NERI),
                day == 3
            );
            assert!(view(&w, NERI).memories.is_empty());
            let notices = w
                .history(ViewContext::Actor(NERI), Entity::Institution(HALL))
                .unwrap();
            assert_eq!(
                notices
                    .iter()
                    .any(|h| matches!(h.kind, EventKind::ReviewOpened)),
                day >= 2
            );
            assert_eq!(
                notices
                    .iter()
                    .any(|h| h.kind == (EventKind::FindingPublished { finding })),
                day == 3
            );
            if day < 3 {
                assert_eq!(
                    w.locations()[&PLAZA].support,
                    initial.locations()[&PLAZA].support
                );
            }
        }
        let published = w
            .events()
            .iter()
            .find(|e| e.kind == (EventKind::FindingPublished { finding }))
            .unwrap();
        assert_eq!(published.participants, [VERA]);
        assert_eq!(published.organizations, [OrgId(3), DIRECTORATE]);
        assert_eq!(published.audience, Audience::Public);
        let shifts: Vec<_> = w
            .events()
            .iter()
            .filter(|e| {
                e.causes == [published.id] && matches!(e.kind, EventKind::SupportShifted { .. })
            })
            .collect();
        assert_eq!(shifts.len(), 1);
        assert_eq!(
            shifts[0].kind,
            EventKind::SupportShifted {
                organization: DIRECTORATE,
                points: -(debit as i16)
            }
        );
        let public = view(&w, PersonId(4));
        let report = public
            .reports
            .iter()
            .find(|c| c.subject.contains("Salt House"))
            .unwrap();
        assert_eq!((report.tick, report.source), (3, VERA));
        assert_eq!(report.assertion.contains("Exit confirmed"), escape);
        assert!(!report.assertion.contains("Mira"));
        w = restore(&w);
        w.advance(4).unwrap();
        assert_eq!(w, continuous);
        assert_economy(&w, &control);
        let support = &w.locations()[&PLAZA].support;
        let baseline = &control.locations()[&PLAZA].support;
        assert_eq!(
            support.factions[&DIRECTORATE] + debit,
            baseline.factions[&DIRECTORATE]
        );
        assert_eq!(support.neutral, baseline.neutral + debit);
        assert_eq!(support.factions[&OrgId(3)], baseline.factions[&OrgId(3)]);
        assert_eq!(
            w.events()
                .iter()
                .filter(|e| matches!(e.kind, EventKind::FindingPublished { .. }))
                .count(),
            1
        );
        restore(&w);
    }
}

fn acquire_office(w: &mut World) {
    let desk = view(w, MIRA).workshop.unwrap().layout;
    for (action, at) in [
        (WorkshopAction::ClaimShift, desk.desk),
        (WorkshopAction::PackBatch, desk.bench),
        (WorkshopAction::CompleteShift, desk.desk),
    ] {
        submit(w, Command::Workshop { action, at }).unwrap();
    }
    let civic = view(w, MIRA).civic.unwrap();
    let at = civic
        .layout
        .desks
        .iter()
        .find(|d| d.organization == civic.circle)
        .unwrap()
        .at;
    submit(
        w,
        Command::Civic {
            action: CivicAction::Join {
                organization: civic.circle,
            },
            at,
        },
    )
    .unwrap();
    submit(
        w,
        Command::Civic {
            action: CivicAction::RequestStewardship,
            at: civic.layout.terminal,
        },
    )
    .unwrap();
    assert_eq!(w.institutions()[&HALL].officer, MIRA);
}

#[test]
fn participant_steward_cannot_read_or_decide_the_case() {
    for completed in 0..=2 {
        let mut w = campaign::velin_v7(42).unwrap();
        resolve(&mut w, true).unwrap();
        submit(&mut w, cross("clinic.street", SLIP)).unwrap();
        w.advance(completed).unwrap();
        acquire_office(&mut w);
        w.advance(3).unwrap();
        assert!(
            view(&w, MIRA)
                .reports
                .iter()
                .all(|r| !r.subject.contains("Salt House"))
        );
        assert!(
            !w.events()
                .iter()
                .any(|e| matches!(e.kind, EventKind::ReviewDecided { .. }))
        );
        let mut w = restore(&w);
        let at = view(&w, MIRA).civic.unwrap().layout.terminal;
        submit(
            &mut w,
            Command::Civic {
                action: CivicAction::ReturnStewardship,
                at,
            },
        )
        .unwrap();
        w.advance(3 - completed).unwrap();
        let decision = w
            .events()
            .iter()
            .find(|e| matches!(e.kind, EventKind::ReviewDecided { .. }))
            .unwrap();
        assert_eq!(decision.participants, [VERA]);
        assert_eq!(decision.tick, 6);
        restore(&w);
    }
}

#[test]
fn no_private_differences_in_a_bystanders_projection_even_after_receipt() {
    for escape in [true, false] {
        let mut w = campaign::velin_v7(42).unwrap();
        let mut control = w.clone();
        resolve(&mut w, escape).unwrap();
        for day in 0..=1 {
            w.advance(day).unwrap();
            control.advance(day).unwrap();
            for id in [NERI, PersonId(4)] {
                assert_eq!(
                    serde_json::to_value(view(&w, id)).unwrap(),
                    serde_json::to_value(view(&control, id)).unwrap()
                );
                for entity in [
                    Entity::Person(MIRA),
                    Entity::Person(ORRA),
                    Entity::Person(MARA),
                    Entity::Person(VERA),
                    Entity::Institution(HALL),
                    Entity::Location(LocationId(101)),
                    Entity::Location(PLAZA),
                    Entity::Organization(OrgId(3)),
                ] {
                    let ctx = ViewContext::Actor(id);
                    assert_eq!(
                        w.history(ctx, entity.clone()).unwrap(),
                        control.history(ctx, entity).unwrap()
                    );
                }
            }
        }
        w.advance(2).unwrap();
        let bystander = view(&w, PersonId(4));
        for p in bystander.people.iter().filter(|p| p.id != PersonId(4)) {
            assert!(p.condition.is_none() && p.profile.is_none() && p.relationships.is_empty());
        }
        let visible = w
            .history(ViewContext::Actor(PersonId(4)), Entity::Institution(HALL))
            .unwrap();
        for e in visible {
            assert!(!matches!(
                e.kind,
                EventKind::TestimonyReceived { .. }
                    | EventKind::IncidentInterpreted { .. }
                    | EventKind::ReviewDecided { .. }
            ));
            assert!(e.developer_causes.is_none() && e.developer_id.is_none());
            if matches!(
                e.kind,
                EventKind::ReviewOpened | EventKind::FindingPublished { .. }
            ) {
                assert_eq!(e.participants, [VERA]);
            }
        }
        let public = serde_json::to_string(&bystander).unwrap();
        for private in [
            "private testimony",
            "Mira called me",
            "Mira tried to help",
            "Kestrel",
            "developer_",
            "autonomy_evidence",
        ] {
            assert!(!public.contains(private), "{private}");
        }
    }
}

#[test]
fn review_rejects_rewrites_and_repeat_attempts_without_mutation() {
    let mut w = campaign::velin_v7(42).unwrap();
    resolve(&mut w, true).unwrap();
    w.advance(3).unwrap();
    let before = w.canonical_bytes().unwrap();
    assert!(submit(&mut w, contact(EncounterAction::Escaped, SEAL)).is_err());
    assert_eq!(w.canonical_bytes().unwrap(), before);
    let state: serde_json::Value = serde_json::from_slice(&before).unwrap();
    let index = |name: &str| {
        state["events"]
            .as_array()
            .unwrap()
            .iter()
            .position(|e| e["kind"].get(name).is_some())
            .unwrap()
    };
    let published = index("FindingPublished");
    let decided = index("ReviewDecided");
    let opened = w
        .events()
        .iter()
        .position(|e| e.kind == EventKind::ReviewOpened)
        .unwrap();
    let belief = index("IncidentInterpreted");
    let support = w
        .events()
        .iter()
        .position(|e| matches!(e.kind, EventKind::SupportShifted { .. }) && e.location == PLAZA)
        .unwrap();
    let changes = [
        (format!("/events/{opened}/causes"), json!([])),
        (format!("/events/{decided}/participants"), json!([1])),
        (
            format!("/events/{decided}/kind/ReviewDecided/finding"),
            json!("AccessUnresolved"),
        ),
        (format!("/events/{published}/organizations/1"), json!(2)),
        (
            format!("/events/{published}/audience"),
            json!({"Restricted":[33]}),
        ),
        (format!("/events/{support}/causes"), json!([decided + 1])),
        (
            format!("/events/{support}/kind/SupportShifted/points"),
            json!(-24),
        ),
        (
            format!("/events/{belief}/kind/IncidentInterpreted/autonomy_evidence"),
            json!(90),
        ),
        ("/review/opened".into(), json!(1)),
        ("/review/published".into(), json!(null)),
        ("/locations/4/support/0".into(), json!(9999)),
        ("/social_experience/103/peers/1/tie/trust".into(), json!(99)),
        (
            "/social_experience/103/recent/0/kind".into(),
            json!("HeldCurfew"),
        ),
        ("/social_experience/7/autonomy".into(), json!(-80)),
    ];
    for (path, bad) in changes {
        let mut changed = state.clone();
        *changed.pointer_mut(&path).unwrap() = bad;
        assert!(
            World::from_snapshot(&serde_json::to_vec(&changed).unwrap()).is_err(),
            "{path}"
        );
    }
    let mut duplicate = state.clone();
    duplicate["claims"]
        .as_array_mut()
        .unwrap()
        .push(state["claims"][0].clone());
    assert!(World::from_snapshot(&serde_json::to_vec(&duplicate).unwrap()).is_err());
    assert_eq!(w.canonical_bytes().unwrap(), before);
}

#[test]
fn authority_and_support_are_historical_even_after_control_and_membership_change() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mut control = w.clone();
    control.advance(30).unwrap();
    w.advance(9).unwrap();
    resolve(&mut w, false).unwrap();
    w.submit(
        Controller { character: ORRA },
        Envelope {
            id: w.next_command_id(),
            actor: ORRA,
            command: Command::Leave {
                organization: DIRECTORATE,
            },
        },
    )
    .unwrap();
    assert!(!w.people()[&ORRA].memberships.contains(&DIRECTORATE));
    w.advance(21).unwrap();
    assert_economy(&w, &control);
    assert_eq!(w.locations()[&PLAZA].controller, OrgId(2));
    let history = w
        .history(ViewContext::Developer, Entity::Organization(DIRECTORATE))
        .unwrap();
    let notice = history
        .iter()
        .find(|e| matches!(e.kind, EventKind::FindingPublished { .. }))
        .unwrap();
    let change = history
        .iter()
        .find(|e| matches!(e.kind, EventKind::SupportShifted { .. }) && e.location == PLAZA)
        .unwrap();
    assert_eq!(notice.tick, 12);
    assert_eq!(
        change.developer_causes,
        Some(vec![notice.developer_id.unwrap()])
    );
    assert_eq!(change.tick, notice.tick);
    assert_eq!(
        w.locations()[&PLAZA].support.factions[&DIRECTORATE] + 24,
        control.locations()[&PLAZA].support.factions[&DIRECTORATE]
    );
    restore(&w);
}

#[test]
fn normal_affiliation_review_can_reach_a_different_choice_after_testimony() {
    // At this seed Orra is near the Assembly's joining threshold.
    let mut w = campaign::velin_v7(64).unwrap();
    let mut control = w.clone();
    resolve(&mut w, true).unwrap();
    w.advance(6).unwrap();
    control.advance(6).unwrap();
    assert_eq!(
        w.people()[&ORRA].memberships,
        control.people()[&ORRA].memberships
    );
    assert!(interpretation(&w, ORRA) < interpretation(&control, ORRA));
    w.advance(1).unwrap();
    control.advance(1).unwrap();
    assert!(control.people()[&ORRA].memberships.contains(&OrgId(2)));
    assert!(!w.people()[&ORRA].memberships.contains(&OrgId(2)));
    assert_eq!(w.people()[&MIRA], control.people()[&MIRA]);
    restore(&w);
}

#[test]
fn the_board_and_local_companion_relay_only_the_released_account() {
    let post = YardPoint { x: -590, z: 2220 };
    for escape in [true, false] {
        let mut w = campaign::velin_v7(42).unwrap();
        resolve(&mut w, escape).unwrap();
        assert!(w.companion_dialogue(MIRA, post, post).is_err());
        submit(&mut w, cross("clinic.street", SLIP)).unwrap();
        w.advance(1).unwrap();
        assert!(view(&w, MIRA).civic.unwrap().notice.is_none());
        w.advance(1).unwrap();
        let notice = view(&w, MIRA).civic.unwrap().notice.unwrap();
        assert_eq!(notice.assigned_to, "Vera Branik");
        assert_eq!(notice.opened_day, 2);
        assert!(notice.publication.is_none());
        assert!(
            !w.companion_dialogue(MIRA, post, post)
                .unwrap()
                .text
                .contains("Hall notice")
        );
        w.advance(1).unwrap();
        let before = w.canonical_bytes().unwrap();
        for _ in 0..2 {
            let spoken = w.companion_dialogue(MIRA, post, post).unwrap().text;
            assert!(spoken.contains("Hall notice"));
            assert_eq!(spoken.contains("got out"), escape);
            let public = view(&w, NERI)
                .civic
                .unwrap()
                .notice
                .unwrap()
                .publication
                .unwrap();
            assert_eq!(public.day, 3);
            assert_eq!(
                public.current_bp,
                w.locations()[&PLAZA].support.factions[&DIRECTORATE]
            );
            assert_eq!(public.change_bp, if escape { -12 } else { -24 });
            assert!(
                w.claims()
                    .iter()
                    .any(|c| c.assertion == public.text && c.audience == Audience::Public)
            );
        }
        assert_eq!(before, w.canonical_bytes().unwrap());
        let index = w.developer_legends();
        let memory = &index.memories[&MARA][0];
        assert_eq!(memory.peer, MIRA);
        assert!(index.locations[&LocationId(101)].contains(&memory.cause));
        let mut bad = serde_json::to_value(&w).unwrap();
        bad["review"]["response"] = json!(1);
        assert!(World::from_snapshot(&serde_json::to_vec(&bad).unwrap()).is_err());
        w.advance(7).unwrap();
        assert!(
            !w.companion_dialogue(MIRA, post, post)
                .unwrap()
                .text
                .contains("Hall notice")
        );
        assert!(
            view(&w, MIRA)
                .civic
                .unwrap()
                .notice
                .unwrap()
                .publication
                .is_some()
        );
    }
}

#[test]
fn an_optional_firsthand_account_is_private_physical_and_never_a_vote() {
    fn try_file(w: &mut World, actor: PersonId, at: YardPoint) -> Result<Receipt> {
        w.submit(
            Controller { character: actor },
            Envelope {
                actor,
                id: w.next_command_id(),
                command: Command::Civic {
                    action: CivicAction::GiveAccount,
                    at,
                },
            },
        )
    }

    fn reject(w: &mut World, actor: PersonId, at: YardPoint) {
        let before = w.canonical_bytes().unwrap();
        assert!(try_file(w, actor, at).is_err());
        assert_eq!(before, w.canonical_bytes().unwrap());
    }

    for escape in [true, false] {
        let mut w = campaign::velin_v7(42).unwrap();
        let at = view(&w, MIRA).civic.unwrap().layout.terminal;
        reject(&mut w, MIRA, at);
        resolve(&mut w, escape).unwrap();
        let outcome = w.events().last().unwrap().id;
        let mut inside = w.clone();
        inside.advance(2).unwrap();
        reject(&mut inside, MIRA, at);
        submit(&mut w, cross("clinic.street", SLIP)).unwrap();
        w.advance(1).unwrap();
        reject(&mut w, MIRA, at);
        w.advance(1).unwrap();
        let preview = view(&w, MIRA).civic.unwrap().account_offer.unwrap();
        assert_eq!(preview.contains("called"), escape);
        let mut silent = w.clone();
        let bystander = PersonId(4);
        for id in [bystander, MARA, ORRA, VERA] {
            assert!(view(&w, id).civic.unwrap().account_offer.is_none());
            reject(&mut w, id, at);
        }
        reject(&mut w, MIRA, FLOOR);
        try_file(&mut w, MIRA, at).unwrap();
        let e = w.events().last().unwrap();
        assert_eq!(e.participants, [MIRA, VERA]);
        assert_eq!(e.audience, Audience::Restricted([MIRA, VERA].into()));
        let [cause, opened] = e.causes[..] else {
            panic!("missing evidence")
        };
        assert_eq!(cause, outcome);
        assert_eq!(
            w.events()[opened.0 as usize - 1].kind,
            EventKind::ReviewOpened
        );
        let volunteered = e.id;
        let claim = w.claims().last().unwrap();
        assert_eq!(
            (claim.source, claim.assertion.as_str(), claim.about),
            (MIRA, preview, volunteered)
        );
        assert!(view(&w, MIRA).civic.unwrap().account_offer.is_none());
        assert_eq!(view(&w, MIRA).reports.len(), 1);
        assert_eq!(view(&w, VERA).reports.len(), 3);
        reject(&mut w, MIRA, at);
        let mut filed = restore(&w);
        for advance in [0, 1, 4] {
            filed.advance(advance).unwrap();
            silent.advance(advance).unwrap();
            for id in [bystander, MARA, ORRA, NERI] {
                assert_eq!(
                    serde_json::to_value(view(&filed, id)).unwrap(),
                    serde_json::to_value(view(&silent, id)).unwrap()
                );
                let ctx = ViewContext::Actor(id);
                assert_eq!(
                    filed.history(ctx, Entity::Institution(HALL)).unwrap(),
                    silent.history(ctx, Entity::Institution(HALL)).unwrap()
                );
            }
            assert_eq!(filed.institutions(), silent.institutions());
            assert_eq!(filed.locations(), silent.locations());
            assert_eq!(filed.people(), silent.people());
        }
        reject(&mut filed, MIRA, at);
        let decision = filed
            .events()
            .iter()
            .find(|e| matches!(e.kind, EventKind::ReviewDecided { .. }))
            .unwrap();
        assert_eq!(decision.causes, [opened, volunteered]);
        assert_eq!(decision.participants, [VERA]);
        let mut bad = serde_json::to_value(&filed).unwrap();
        bad["events"][volunteered.0 as usize - 1]["kind"]["TestimonyReceived"]["account"] =
            json!("Withdrew");
        assert!(World::from_snapshot(&serde_json::to_vec(&bad).unwrap()).is_err());
        restore(&filed);
    }
    let mut old = campaign::velin_v6(42).unwrap();
    let at = view(&old, MIRA).civic.unwrap().layout.terminal;
    resolve(&mut old, true).unwrap();
    submit(&mut old, cross("clinic.street", SLIP)).unwrap();
    old.advance(2).unwrap();
    reject(&mut old, MIRA, at);
}
