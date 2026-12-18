use sim_core::{routines::*, *};
const OREN: PersonId = PersonId(2);
const SELA: PersonId = PersonId(3);
const ADA: PersonId = PersonId(5);
fn input(w: &mut World, actor: PersonId, command: Command) -> Result<Receipt> {
    w.submit(
        Controller { character: actor },
        Envelope {
            actor,
            command,
            id: w.next_command_id(),
        },
    )
}
fn cross(w: &mut World, name: &str) {
    let source = w.space(PersonId(1)).unwrap();
    let link = w
        .spatial_layout()
        .unwrap()
        .connections
        .iter()
        .find(|c| c.id == name)
        .unwrap();
    let i = usize::from(link.ends[1].space == source);
    let command = Command::Cross {
        connection: name.into(),
        destination: link.ends[1 - i].space.clone(),
        at: link.ends[i].at,
    };
    input(w, PersonId(1), command).unwrap();
}
// Synthetic samples exercise the gateway. inhabitants_smoke.gd drives real bodies.
fn observations(w: &World) -> Frame {
    let space = w.space(PersonId(1)).unwrap().to_string();
    let clock = w.routines().unwrap();
    let samples = clock
        .agents
        .iter()
        .filter_map(|(&id, a)| {
            if space != a.position.space {
                return None;
            }
            let task = a.task?;
            let goal = w.goal(id).unwrap().unwrap();
            let delta = |x: i32| x.clamp(-375, 375);
            let mut at = a.position.at;
            at.x += delta(goal.contact.at.x - at.x);
            at.z += delta(goal.contact.at.z - at.z);
            let status = if at != goal.contact.at {
                Contact::Moving
            } else if let Some(link) = goal.connection {
                Contact::Cross(link.into())
            } else {
                Contact::Arrived
            };
            Some((
                id,
                Sample {
                    place: task.place,
                    status,
                    at,
                },
            ))
        })
        .collect();
    Frame {
        space,
        day: w.tick(),
        interval: clock.interval,
        samples,
    }
}

fn restore(w: &World) -> World {
    let copy = World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap();
    assert_eq!(&copy, w);
    copy
}

#[test]
fn v5_rejects_reinterpreted_routines_and_keeps_its_own_contacts() {
    let original = campaign::velin_v5(42).unwrap();
    let bytes = original.canonical_bytes().unwrap();
    let mut future: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
    // Still inside the room and close enough for contact, but a different rule.
    let x = &mut future["scenario"]["campaign"]["routines"]["places"]["Breakfast"]["at"]["x"];
    assert_eq!(*x, -2350);
    *x = (-2349).into();
    let reject = |raw: &serde_json::Value| {
        World::from_snapshot(&serde_json::to_vec(raw).unwrap()).unwrap_err()
    };
    assert!(reject(&future).contains("routine definition does not match Velin v5"));
    future["scenario"]["campaign"]["version"] = 6.into();
    assert!(reject(&future).contains("incompatible"));
    let mut restored = World::from_snapshot(&bytes).unwrap();
    assert_eq!(
        restored.goal(OREN).unwrap().unwrap().destination.at.x,
        -2350
    );
    restored.advance(1).unwrap();
    assert_eq!(restored.replay().unwrap(), restored);
}

#[test]
fn shift_survives_mounts_suspension_restore_and_one_ledger_settlement() {
    let mut w = campaign::velin_v7(42).unwrap();
    let first = campaign::velin_v7(42).unwrap();
    assert_eq!(first.routines(), w.routines());
    assert_eq!(w.space(OREN), Some("court.2"));
    assert_eq!(w.routine(ADA).unwrap().reason, Reason::NoSupplies);
    assert_eq!(w.routine(SELA).unwrap().reason, Reason::Officer);
    let inventory = serde_json::to_value(&w).unwrap()["inventory"].clone();
    let mut travel = false;
    let mut working = false;
    let mut interruption = false;
    let mut resumed = false;
    for _ in 0..INTERVALS {
        let a = w.routine(OREN).unwrap();
        if !travel && a.position.space == "clinic.street" && a.travel > 0 {
            travel = true;
            w = restore(&w);
        } else if !working
            && a.task
                .is_some_and(|t| t.place == Place::Packing && t.progress >= 1)
        {
            assert!(a.performing);
            working = true;
            w = restore(&w);
            cross(&mut w, "workshop.stairs");
        } else if !interruption && let Some(paused) = a.suspended {
            assert_eq!(paused.progress, 8);
            assert_eq!(a.task.unwrap().place, Place::Break);
            assert!(w.character_condition(OREN).unwrap().fatigue >= 70);
            interruption = true;
            w = restore(&w);
            cross(&mut w, "workshop.stairs");
        } else if !resumed && a.reason == Reason::Resuming {
            assert_eq!(a.task.unwrap().progress, 8);
            assert_eq!(w.character_condition(OREN).unwrap().fatigue, 0);
            resumed = true;
            cross(&mut w, "workshop.stairs");
            w = restore(&w);
            cross(&mut w, "workshop.stairs");
        }
        let frame = observations(&w);
        w.step_routines(frame).unwrap();
    }
    assert!(travel && working && interruption && resumed);
    assert_eq!(w.resource_totals(), first.resource_totals());
    assert!(w.routine(OREN).unwrap().attended);
    w.advance(1).unwrap();
    let production: Vec<_> = w
        .events()
        .iter()
        .filter(|e| matches!(e.kind, EventKind::Produced { .. }))
        .collect();
    assert_eq!(production.len(), 1);
    assert!(production[0].participants.contains(&OREN));
    assert_eq!(
        w.events()
            .iter()
            .filter(|e| matches!(
                e.kind,
                EventKind::Routine {
                    place: Place::Packing,
                    outcome: Outcome::Completed,
                    ..
                }
            ))
            .count(),
        1
    );
    assert_eq!(w.people()[&OREN].balance, first.people()[&OREN].balance);
    assert_eq!(serde_json::to_value(&w).unwrap()["inventory"], inventory);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn history_uses_the_activity_location_even_when_the_employer_is_elsewhere() {
    let mut w = campaign::velin_v7(42).unwrap();
    cross(&mut w, "clinic.entry");
    for _ in 0..INTERVALS {
        w.step_routines(observations(&w)).unwrap();
    }
    assert_eq!(
        w.routine(OREN).unwrap().last,
        Some((Place::Courtyard, Outcome::Completed))
    );
    w.advance(1).unwrap();
    assert!(w.routine(OREN).unwrap().courtyard_day);
    let location = |actor, station| {
        w.events()
            .iter()
            .find(|e| {
                e.participants == [actor]
                    && matches!(e.kind, EventKind::Routine {
                        place,
                        outcome: Outcome::Completed,
                        ..
                    } if place == station)
            })
            .unwrap_or_else(|| panic!("missing completion for {actor:?} at {station:?}"))
            .location
    };
    assert_eq!(w.people()[&OREN].location, LocationId(3));
    assert_eq!(location(OREN, Place::Breakfast), LocationId(6));
    assert_eq!(location(OREN, Place::Break), LocationId(3));
    assert_eq!(location(OREN, Place::Packing), LocationId(3));
    assert_eq!(location(OREN, Place::Bed), LocationId(6));
    assert_eq!(location(OREN, Place::Courtyard), LocationId(6));
    assert_eq!(location(SELA, Place::Reception), LocationId(2));
    assert_eq!(location(SELA, Place::Arcade), LocationId(4));
    assert_eq!(location(PersonId(6), Place::Canal), LocationId(2));
    assert_eq!(restore(&w).replay().unwrap(), w);
    // Both flats have the same X/Z footprint. Editing the recorded floor
    // leaves a valid coordinate and strategic location but must fail replay.
    let mut raw = serde_json::to_value(&w).unwrap();
    let breakfast = raw["events"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|e| e["kind"]["Routine"]["place"] == "Breakfast")
        .unwrap();
    let space = &mut breakfast["kind"]["Routine"]["position"]["space"];
    assert_eq!(space, "court.2");
    *space = "court.1".into();
    assert!(World::from_snapshot(&serde_json::to_vec(&raw).unwrap()).is_err());
}

#[test]
fn overnight_rest_keeps_its_progress_and_reservation_across_settlement() {
    let mut w = campaign::velin_v7(42).unwrap();
    // Stay on the upper floor and let the offstage shift run normally.
    cross(&mut w, "court.entry");
    cross(&mut w, "court.stairs");
    for i in 0..INTERVALS {
        let mut frame = observations(&w);
        if let Some(s) = frame.samples.get_mut(&OREN)
            && s.place == Place::Bed
            && i < INTERVALS - 4
        {
            // A late arrival leaves only three beats before settlement.
            s.status = Contact::Moving;
        }
        w.step_routines(frame).unwrap();
    }
    let a = w.routine(OREN).unwrap();
    let bed = a.task.unwrap();
    assert!(a.performing && bed.place == Place::Bed && bed.progress == 3);
    w.advance(1).unwrap();
    assert_eq!(w.routine(OREN).unwrap().task, Some(bed));
    w = restore(&w);
    for _ in 0..5 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert_eq!(
        w.routine(OREN).unwrap().last,
        Some((Place::Bed, Outcome::Completed))
    );
    assert_eq!(w.character_condition(OREN).unwrap().fatigue, 0);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn bad_crossing_remote_sample_omission_repetition_and_corruption_are_atomic() {
    let mut w = campaign::velin_v7(42).unwrap();
    let before = w.clone();
    for case in 0..5 {
        let mut frame = observations(&w);
        let s = frame.samples.get_mut(&SELA).unwrap();
        match case {
            0 => s.status = Contact::Cross("workshop.stairs".into()),
            1 => s.status = Contact::Cross("clinic.entry".into()),
            2 => {
                frame.samples.remove(&ADA);
            }
            3 => {
                let duplicate = s.clone();
                frame.samples.insert(OREN, duplicate);
            }
            _ => s.at.x = i32::MAX,
        }
        assert!(w.step_routines(frame).is_err());
        assert_eq!(w, before);
    }
    let frame = observations(&w);
    w.step_routines(frame.clone()).unwrap();
    assert!(w.step_routines(frame).is_err());
    let mut raw = serde_json::to_value(&w).unwrap();
    raw["routines"]["agents"]["2"]["attended"] = true.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&raw).unwrap()).is_err());
    assert!(
        campaign::velin_v4(42)
            .unwrap()
            .step_routines(observations(&w))
            .is_err()
    );
}

#[test]
fn blocked_worker_releases_place_and_cannot_claim_attendance() {
    let mut w = campaign::velin_v7(42).unwrap();
    for _ in 0..10 {
        let mut frame = observations(&w);
        if let Some(s) = frame.samples.get_mut(&PersonId(6)) {
            s.status = Contact::Blocked;
        }
        w.step_routines(frame).unwrap();
    }
    let a = w.routine(PersonId(6)).unwrap();
    assert_eq!(a.failures, 2);
    assert!(a.task.is_none());
    assert_eq!(
        a.last,
        Some((Place::Desk, Outcome::Failed(Reason::Blocked)))
    );
    w.advance(1).unwrap();
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Produced { .. })
                && !e.participants.contains(&PersonId(6)))
    );
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn officer_changes_revoke_old_duties_and_reserve_only_one_staff_place() {
    let mut w = campaign::velin_v7(42).unwrap();
    let successor = PersonId(9);
    input(
        &mut w,
        successor,
        Command::Join {
            organization: OrgId(3),
        },
    )
    .unwrap();
    input(
        &mut w,
        SELA,
        Command::Appoint {
            institution: InstitutionId(1),
            successor,
        },
    )
    .unwrap();
    assert_eq!(w.routine(successor).unwrap().reason, Reason::Officer);
    assert_ne!(w.routine(SELA).unwrap().reason, Reason::Officer);
    assert_eq!(
        w.routine(SELA).unwrap().last,
        Some((Place::Waiting, Outcome::Failed(Reason::Occupied)))
    );
    assert_eq!(
        w.routines()
            .unwrap()
            .agents
            .values()
            .filter(|a| a.task.is_some_and(|t| t.place == Place::Reception))
            .count(),
        1
    );
    assert_eq!(w.replay().unwrap(), w);
}
#[test]
fn abstract_skip_uses_the_same_shifts_and_keeps_courtyard_days() {
    let mut w = campaign::velin_v7(42).unwrap();
    w.advance(1).unwrap();
    assert!(
        w.routine(OREN).unwrap().courtyard_day,
        "{:?}",
        w.routine(OREN)
    );
    w.advance(6).unwrap();
    let mut once = campaign::velin_v7(42).unwrap();
    once.advance(7).unwrap();
    assert_eq!(w, once);
    assert!(
        w.events()
            .iter()
            .any(|e| matches!(e.kind, EventKind::Service { .. }) && e.participants.contains(&SELA))
    );
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn companion_needs_order_same_space_and_landing_reach() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mira = PersonId(1);
    let neri = PersonId(7);
    let at = YardPoint { x: 420, z: 1010 };
    let together = |peer| Command::CrossTogether {
        connection: "workshop.stairs".into(),
        destination: "workshop.office".into(),
        at,
        peer,
    };
    assert!(input(&mut w, mira, together(at)).is_err());
    let post = YardPoint { x: -590, z: 2220 };
    input(
        &mut w,
        mira,
        Command::Companion {
            action: CompanionAction::Invite,
            at: post,
            peer: post,
        },
    )
    .unwrap();
    let before = w.clone();
    assert!(input(&mut w, mira, together(post)).is_err());
    assert!(
        input(
            &mut w,
            mira,
            Command::Cross {
                connection: "workshop.stairs".into(),
                destination: "workshop.office".into(),
                at
            }
        )
        .is_err()
    );
    assert_eq!(before, w);
    input(&mut w, mira, together(at)).unwrap();
    let mut w = restore(&w);
    assert_eq!(w.space(neri), Some("workshop.office"));
    let landing = YardPoint { x: 660, z: 1410 };
    input(
        &mut w,
        mira,
        Command::CrossTogether {
            connection: "workshop.stairs".into(),
            destination: "clinic.street".into(),
            at: landing,
            peer: landing,
        },
    )
    .unwrap();
    assert_eq!(w.space(neri), w.space(mira));
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn companion_appointment_moves_the_actual_officer_instead_of_copying_the_volunteer() {
    let mut w = campaign::velin_v7(42).unwrap();
    let neri = PersonId(7);
    let context = ViewContext::Actor(PersonId(1));
    let post = w.snapshot(context).unwrap().companion.unwrap().layout.post;
    input(
        &mut w,
        neri,
        Command::Join {
            organization: OrgId(3),
        },
    )
    .unwrap();
    input(
        &mut w,
        SELA,
        Command::Appoint {
            institution: InstitutionId(1),
            successor: neri,
        },
    )
    .unwrap();
    assert!(w.snapshot(context).unwrap().companion.is_none());
    assert_eq!(w.routine(neri).unwrap().position.at, post);
    assert_eq!(w.routine(neri).unwrap().reason, Reason::Officer);
    assert!(
        input(
            &mut w,
            PersonId(1),
            Command::Companion {
                action: CompanionAction::Invite,
                at: post,
                peer: post
            }
        )
        .is_err()
    );
    for _ in 0..8 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(neri).unwrap().performing);
    assert_eq!(w.space(neri), Some("clinic.intake"));
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn clinic_shift_needs_real_stock_and_records_a_single_daily_consumption() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mira = PersonId(1);
    let view = w.snapshot(ViewContext::Actor(mira)).unwrap();
    let clinic = view.district.unwrap().layout;

    for _ in 0..10 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(ADA).unwrap().performing);
    assert_eq!(w.routine(ADA).unwrap().task.unwrap().place, Place::Waiting);
    collect_supplies(&mut w);
    cross(&mut w, "clinic.entry");
    let deliver = Command::District {
        action: DistrictAction::DeliverParcel,
        at: clinic.intake,
    };
    input(&mut w, mira, deliver.clone()).unwrap();
    assert!(input(&mut w, mira, deliver).is_err());
    let a = w.routine(ADA).unwrap();
    assert_eq!(a.task.unwrap().place, Place::Treatment);
    assert!(!a.performing);
    assert_eq!(
        w.institutions()[&InstitutionId(1)].stock,
        clinic.parcel_units
    );
    w = restore(&w);
    for _ in 0..39 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(ADA).unwrap().attended);
    assert_eq!(
        w.institutions()[&InstitutionId(1)].stock,
        clinic.parcel_units
    );
    w.advance(1).unwrap();
    let services: Vec<_> = w
        .events()
        .iter()
        .filter(|e| matches!(e.kind, EventKind::Service { .. }))
        .collect();
    assert_eq!(services.len(), 1);
    assert!(services[0].participants.contains(&ADA));
    assert_eq!(
        w.institutions()[&InstitutionId(1)].stock,
        clinic.parcel_units - 2
    );
    assert_eq!(w.replay().unwrap(), w);
}

fn collect_supplies(w: &mut World) {
    let mira = PersonId(1);
    let view = w.snapshot(ViewContext::Actor(mira)).unwrap();
    let clinic = view.district.unwrap().layout;
    let yard = view.yard.unwrap().layout;
    // Supply the actual clinic through the existing campaign interactions.
    input(
        w,
        mira,
        Command::District {
            action: DistrictAction::AskClinic,
            at: clinic.intake,
        },
    )
    .unwrap();
    for (action, at) in [
        (YardAction::ConsoleShutdown, yard.console),
        (YardAction::OpenGate, yard.gate),
        (YardAction::TakeCartridge, yard.cartridge_rack.unwrap()),
        (YardAction::RestoreRelay, yard.relay),
    ] {
        input(w, mira, Command::Yard { action, at }).unwrap();
    }
    input(
        w,
        mira,
        Command::District {
            action: DistrictAction::TakeParcel,
            at: clinic.loading_bay,
        },
    )
    .unwrap();
}

#[test]
fn loss_of_supplies_suspends_treatment_and_one_delivery_resumes_the_same_job() {
    let mut w = campaign::velin_v7(42).unwrap();
    collect_supplies(&mut w);
    let clinic = InstitutionId(1);
    for _ in 0..7 {
        if w.institutions()[&clinic].stock > 0 {
            break;
        }
        w.advance(1).unwrap();
    }
    cross(&mut w, "clinic.entry");
    for _ in 0..14 {
        w.step_routines(observations(&w)).unwrap();
    }
    let started = w.routine(ADA).unwrap().task.unwrap();
    assert_eq!(started.place, Place::Treatment);
    assert!(started.progress > 0);
    let amount = w.institutions()[&clinic].stock;
    input(
        &mut w,
        SELA,
        Command::Dispatch {
            source: clinic,
            destination: InstitutionId(2),
            amount,
        },
    )
    .unwrap();
    let waiting = w.routine(ADA).unwrap();
    assert_eq!(waiting.suspended, Some(started));
    assert_eq!(waiting.reason, Reason::NoSupplies);
    assert_eq!(waiting.task.unwrap().place, Place::Waiting);
    w = restore(&w);
    let mira = PersonId(1);
    let at = w
        .snapshot(ViewContext::Actor(mira))
        .unwrap()
        .district
        .unwrap()
        .layout
        .intake;
    let delivery = Command::District {
        action: DistrictAction::DeliverParcel,
        at,
    };
    input(&mut w, mira, delivery.clone()).unwrap();
    assert!(input(&mut w, mira, delivery).is_err());
    let resumed = w.routine(ADA).unwrap();
    assert_eq!(resumed.task, Some(started));
    assert_eq!(resumed.reason, Reason::Resuming);
    assert_eq!(resumed.resumptions, 1);
    w.advance(1).unwrap();
    assert_eq!(
        w.events()
            .iter()
            .filter(|e| matches!(
                e.kind,
                EventKind::Routine {
                    place: Place::Treatment,
                    outcome: Outcome::Completed,
                    ..
                }
            ))
            .count(),
        1
    );
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn routine_room_controls_transfer_and_an_explicit_controller_handoff() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mira = PersonId(1);
    let transfer = Command::Transfer {
        recipient: SELA,
        amount: 1,
    };
    for _ in 0..10 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert_eq!(w.space(SELA), Some("clinic.intake"));
    let before = w.clone();
    assert!(input(&mut w, mira, transfer.clone()).is_err());
    assert_eq!(before, w);
    cross(&mut w, "clinic.entry");
    input(&mut w, mira, transfer).unwrap();
    assert_eq!(
        w.people()[&SELA].balance,
        before.people()[&SELA].balance + 1
    );
    w = restore(&w);
    let mut forged = serde_json::to_value(&w).unwrap();
    let last = forged["accepted"]
        .as_array_mut()
        .unwrap()
        .last_mut()
        .unwrap();
    last["resident_spaces"][0][1] = "clinic.street".into();
    assert!(World::from_snapshot(&serde_json::to_vec(&forged).unwrap()).is_err());
    input(&mut w, mira, Command::BindPlayer { character: SELA }).unwrap();
    assert_eq!(w.space(SELA), Some("clinic.intake"));
    assert!(w.routine(SELA).unwrap().task.is_none());
    let exit = Command::Cross {
        connection: "clinic.entry".into(),
        destination: "clinic.street".into(),
        at: YardPoint { x: 0, z: 2780 },
    };
    input(&mut w, SELA, exit).unwrap();
    assert_eq!(w.space(SELA), Some("clinic.street"));
    w = restore(&w);
    input(&mut w, SELA, Command::BindPlayer { character: mira }).unwrap();
    assert_eq!(w.space(mira), Some("clinic.intake"));
    assert_eq!(w.space(SELA), Some("clinic.street"));
    assert_eq!(
        w.goal(SELA).unwrap().unwrap().connection,
        Some("clinic.entry")
    );
    w.advance(1).unwrap();
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn a_bound_worker_keeps_his_floor_without_granting_entry_to_remote_staff() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mira = PersonId(1);
    let ivo = PersonId(4);
    let foundry = w.people()[&OREN].location;
    assert_eq!(foundry, w.people()[&ivo].location);
    assert_eq!(w.space(ivo), None);
    assert_eq!(w.space(OREN), Some("court.2"));
    let descend = Command::Cross {
        connection: "court.stairs".into(),
        destination: "court.1".into(),
        at: YardPoint { x: -2820, z: 3800 },
    };
    // Being present alone does not give the frontend control.
    assert!(input(&mut w, OREN, descend.clone()).is_err());
    input(&mut w, mira, Command::BindPlayer { character: OREN }).unwrap();
    assert!(w.routine(OREN).unwrap().task.is_none());
    input(&mut w, OREN, descend.clone()).unwrap();
    assert_eq!(w.space(OREN), Some("court.1"));
    let before = w.clone();
    assert!(input(&mut w, OREN, descend).is_err());
    assert_eq!(before, w);
    w = restore(&w);
    input(&mut w, OREN, Command::BindPlayer { character: mira }).unwrap();
    assert_eq!(w.space(OREN), Some("court.1"));
    assert_eq!(
        w.goal(OREN).unwrap().unwrap().connection,
        Some("court.stairs")
    );
    assert_eq!(w.people()[&OREN].location, foundry);
    input(&mut w, mira, Command::BindPlayer { character: ivo }).unwrap();
    let before = w.clone();
    let enter = Command::Cross {
        connection: "court.entry".into(),
        destination: "court.1".into(),
        at: YardPoint { x: -2720, z: 4540 },
    };
    assert!(input(&mut w, ivo, enter).is_err());
    assert_eq!(w, before);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn condition_updates_follow_event_order_across_a_controller_handoff() {
    let mut w = campaign::velin_v7(42).unwrap();
    let mira = PersonId(1);
    for _ in 0..10 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(SELA).unwrap().performing);
    input(&mut w, mira, Command::BindPlayer { character: SELA }).unwrap();
    assert_eq!(
        w.routine(SELA).unwrap().last,
        Some((Place::Reception, Outcome::Interrupted(Reason::Reassigned)))
    );
    input(
        &mut w,
        SELA,
        Command::ActivityContact {
            action: ActivityContact::Sprint { distance_cm: 1200 },
            at: YardPoint { x: 0, z: 2440 },
        },
    )
    .unwrap();
    w = restore(&w);
    assert_eq!(w.character_condition(SELA).unwrap().fatigue, 12);
    input(&mut w, SELA, Command::BindPlayer { character: mira }).unwrap();
    for _ in 0..34 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(SELA).unwrap().attended);
    assert_eq!(w.character_condition(SELA).unwrap().fatigue, 30);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn an_upstairs_resident_cannot_use_an_exterior_cabinet_by_coordinate() {
    let mut w = campaign::velin_v7(42).unwrap();
    let pickup = Command::Inventory {
        transfer: InventoryTransfer {
            action: InventoryAction::Take,
            container: ContainerId(1),
            item: ItemId(1),
        },
        at: YardPoint { x: -2680, z: 5100 },
    };
    let before = w.clone();
    assert!(input(&mut w, OREN, pickup.clone()).is_err());
    assert_eq!(w, before);
    w.advance(1).unwrap();
    assert_eq!(w.space(OREN), Some("clinic.street"));
    input(&mut w, OREN, pickup).unwrap();
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn carrying_tools_home_stores_the_same_case_once_in_the_authorized_locker() {
    let mut w = campaign::velin_v7(42).unwrap();
    w.advance(1).unwrap();
    let pickup = Command::Inventory {
        transfer: InventoryTransfer {
            action: InventoryAction::Take,
            container: ContainerId(1),
            item: ItemId(1),
        },
        at: YardPoint { x: -2680, z: 5100 },
    };
    input(&mut w, OREN, pickup).unwrap();
    w.advance(1).unwrap();
    assert_eq!(w.held_case(OREN), Some(ItemId(1)));
    assert_eq!(w.routine(OREN).unwrap().reason, Reason::Stow);
    cross(&mut w, "court.entry");
    cross(&mut w, "court.stairs");
    for _ in 0..15 {
        w.step_routines(observations(&w)).unwrap();
        let a = w.routine(OREN).unwrap();
        if a.performing && a.task.unwrap().place == Place::Locker {
            break;
        }
    }
    assert!(w.routine(OREN).unwrap().performing);
    assert_eq!(w.routine(OREN).unwrap().task.unwrap().place, Place::Locker);
    w = restore(&w);
    for _ in 0..2 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert_eq!(w.held_case(OREN), None);
    let locker = w
        .snapshot(ViewContext::Actor(OREN))
        .unwrap()
        .inventory
        .unwrap()
        .containers
        .into_iter()
        .find(|c| c.id == ContainerId(3))
        .unwrap();
    assert_eq!(locker.items.len(), 1);
    assert_eq!(locker.items[0].id, ItemId(1));
    assert_eq!(locker.items[0].organization_owner, Some(OrgId(3)));
    w = restore(&w);
    w.advance(3).unwrap();
    assert_eq!(w.events().iter().filter(|e| matches!(e.kind,EventKind::InventoryMoved {transfer} if transfer.action==InventoryAction::Store)).count(),1);
    assert_eq!(w.replay().unwrap(), w);
}

#[test]
fn replacing_a_working_officer_releases_the_desk_and_the_old_holder_leaves() {
    let mut w = campaign::velin_v7(42).unwrap();
    let rin = PersonId(9);
    input(
        &mut w,
        rin,
        Command::Join {
            organization: OrgId(3),
        },
    )
    .unwrap();
    cross(&mut w, "clinic.entry");
    for _ in 0..10 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(SELA).unwrap().performing);
    let appoint = |successor| Command::Appoint {
        institution: InstitutionId(1),
        successor,
    };
    input(&mut w, SELA, appoint(rin)).unwrap();
    let outgoing = w.routine(SELA).unwrap();
    assert_eq!(outgoing.task.unwrap().place, Place::Arcade);
    assert_eq!(outgoing.reason, Reason::Occupied);
    assert_eq!(
        w.goal(SELA).unwrap().unwrap().connection,
        Some("clinic.entry")
    );
    for _ in 0..8 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(rin).unwrap().performing);
    assert_eq!(w.space(SELA), Some("clinic.street"));
    input(&mut w, rin, appoint(SELA)).unwrap();
    assert_eq!(w.routine(rin).unwrap().task.unwrap().place, Place::Market);
    assert_eq!(w.routine(SELA).unwrap().reason, Reason::Officer);
    w = restore(&w);
    for _ in 0..10 {
        w.step_routines(observations(&w)).unwrap();
    }
    assert!(w.routine(SELA).unwrap().performing);
    assert_eq!(w.space(rin), Some("clinic.street"));
    assert_eq!(w.routine(rin).unwrap().interruptions, 1);
    w.advance(1).unwrap();
    assert!(w.routine(rin).is_none());
    assert_eq!(w.replay().unwrap(), w);
}
