use sim_core::*;

fn world() -> World {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    World::new(source, 1).unwrap()
}

fn act(w: &mut World, org: u32, actor: u32, action: CharterAction) -> Result<Receipt> {
    let actor = PersonId(actor);
    w.submit(
        Controller { character: actor },
        Envelope {
            id: w.next_command_id(),
            actor,
            command: Command::Association {
                organization: OrgId(org),
                action,
            },
        },
    )
}

#[test]
fn association_permissions_and_archival_replay() {
    use CharterAction::*;
    let mut w = world();
    let before = w.clone();
    assert!(act(&mut w, 110, 105, Found).is_err());
    assert_eq!(w, before);
    act(&mut w, 110, 102, Found).unwrap();
    act(&mut w, 110, 103, Join).unwrap();
    assert!(act(&mut w, 110, 103, Appoint(PersonId(103))).is_err());
    act(&mut w, 110, 102, Appoint(PersonId(102))).unwrap();
    assert!(act(&mut w, 110, 103, SetAdmissions(false)).is_err());
    act(&mut w, 110, 102, Delegate(PersonId(103))).unwrap();
    act(&mut w, 110, 103, SetAdmissions(false)).unwrap();
    assert!(act(&mut w, 110, 104, Join).is_err());
    let before_bypass = w.clone();
    assert!(
        w.submit(
            Controller {
                character: PersonId(104)
            },
            Envelope {
                id: w.next_command_id(),
                actor: PersonId(104),
                command: Command::Join {
                    organization: OrgId(110)
                }
            }
        )
        .is_err()
    );
    assert_eq!(before_bypass, w);
    let mut tampered = serde_json::to_value(&w).unwrap();
    tampered["registry"]["110"]["admissions_open"] = true.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&tampered).unwrap()).is_err());

    act(&mut w, 110, 102, Revoke).unwrap();
    assert!(act(&mut w, 110, 103, SetAdmissions(true)).is_err());
    act(&mut w, 110, 102, Leave).unwrap();
    act(&mut w, 110, 103, Leave).unwrap();
    assert!(act(&mut w, 110, 104, Found).is_err());
    let snapshot = w.snapshot(ViewContext::Developer).unwrap();
    assert_eq!(snapshot.associations[0].phase, CooperativePhase::Dissolved);
    assert!(snapshot.organizations.iter().any(|o| o.id == OrgId(110)));
    assert_eq!(
        World::from_snapshot(&w.canonical_bytes().unwrap())
            .unwrap()
            .replay()
            .unwrap(),
        w
    );
}

#[test]
fn majority_requires_distinct_voters_and_both_offices_succeed_autonomously() {
    use CharterAction::*;
    let mut w = world();
    act(&mut w, 111, 105, Found).unwrap();
    act(&mut w, 111, 106, Join).unwrap();
    act(&mut w, 111, 107, Join).unwrap();
    assert!(act(&mut w, 111, 105, Appoint(PersonId(106))).is_err());
    act(&mut w, 111, 105, Vote(PersonId(106))).unwrap();
    assert!(act(&mut w, 111, 105, Vote(PersonId(106))).is_err());
    assert!(
        w.snapshot(ViewContext::Developer).unwrap().associations[1]
            .holder
            .is_none()
    );
    act(&mut w, 111, 107, Vote(PersonId(106))).unwrap();
    assert_eq!(
        w.snapshot(ViewContext::Developer).unwrap().associations[1].holder,
        Some(PersonId(106))
    );
    w.advance(14).unwrap();
    assert!(w.people()[&PersonId(104)].memberships.contains(&OrgId(110)));
    assert!(w.events().iter().any(|e| matches!(
        e.kind,
        EventKind::AssociationChanged {
            action: Vote(PersonId(105))
        }
    )));
    assert!(w.events().iter().any(|e| matches!(
        e.kind,
        EventKind::AssociationChanged {
            action: Appoint(PersonId(103))
        }
    )));
    assert_eq!(w.replay().unwrap(), w);
}

fn programmed_world() -> World {
    let mut scenario =
        Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).unwrap();
    scenario.charters.push(
        AssociationCharter::parse(include_str!(
            "../../../scenarios/velin_inspection_charter.toml"
        ))
        .unwrap(),
    );
    World::new(scenario, 19).unwrap()
}

#[test]
fn allocated_chapters_archive_and_reject_reuse() {
    let mut w = programmed_world();
    act(&mut w, 11, 2, CharterAction::Found).unwrap();
    let form = CharterAction::Constitute {
        template: OrgId(11),
    };
    assert!(act(&mut w, 12, 2, form).is_err());
    act(&mut w, 11, 4, CharterAction::Join).unwrap();
    act(&mut w, 11, 6, CharterAction::Join).unwrap();
    assert_eq!(w.next_organization_id().unwrap(), OrgId(12));
    let before = w.clone();
    assert!(act(&mut w, 13, 2, form).is_err());
    assert!(act(&mut w, 12, 8, form).is_err());
    assert_eq!(w, before);
    act(&mut w, 12, 2, form).unwrap();
    act(&mut w, 12, 2, CharterAction::Leave).unwrap();
    assert!(act(&mut w, 12, 2, form).is_err());
    assert!(act(&mut w, 12, 4, CharterAction::Join).is_err());
    act(&mut w, 13, 4, form).unwrap();
    assert!(act(&mut w, 14, 2, form).is_err());
    let saved = World::from_snapshot(&w.canonical_bytes().unwrap()).unwrap();
    let view = saved.snapshot(ViewContext::Developer).unwrap();
    let archive = view
        .associations
        .iter()
        .find(|a| a.organization == OrgId(12))
        .unwrap();
    assert_eq!(archive.template, Some(OrgId(11)));
    assert_eq!(archive.phase, CooperativePhase::Dissolved);
    assert_eq!(saved.replay().unwrap(), w);
}

#[test]
fn simultaneous_offices_limit_exercise_to_the_delegated_power() {
    let mut w = programmed_world();
    let org = 11;
    act(&mut w, org, 2, CharterAction::Found).unwrap();
    for actor in [4, 6] {
        act(&mut w, org, actor, CharterAction::Join).unwrap();
    }
    let office = |id, action| CharterAction::Office {
        office: OfficeId(id),
        action,
    };
    act(
        &mut w,
        org,
        2,
        office(1, OfficeAction::Appoint(PersonId(4))),
    )
    .unwrap();
    for actor in [2, 6] {
        act(
            &mut w,
            org,
            actor,
            office(2, OfficeAction::Vote(PersonId(6))),
        )
        .unwrap();
    }
    assert!(
        act(
            &mut w,
            org,
            6,
            office(1, OfficeAction::Commission(PersonId(6)))
        )
        .is_err()
    );
    act(
        &mut w,
        org,
        4,
        office(1, OfficeAction::Delegate(PersonId(2))),
    )
    .unwrap();
    assert!(act(&mut w, org, 2, office(2, OfficeAction::Certify)).is_err());
    act(
        &mut w,
        org,
        2,
        office(1, OfficeAction::Commission(PersonId(6))),
    )
    .unwrap();
    let before = w.clone();
    assert!(act(&mut w, org, 6, CharterAction::Inspect { stock: 13 }).is_err());
    assert!(act(&mut w, org, 4, CharterAction::Inspect { stock: 12 }).is_err());
    assert_eq!(w, before);
    act(&mut w, org, 6, CharterAction::Inspect { stock: 12 }).unwrap();
    assert!(act(&mut w, org, 6, CharterAction::Inspect { stock: 12 }).is_err());
    assert!(act(&mut w, org, 6, office(2, OfficeAction::Certify)).is_err());
    w.advance(1).unwrap();
    let stock = w
        .snapshot(ViewContext::Developer)
        .unwrap()
        .institutions
        .iter()
        .find(|i| i.id == InstitutionId(2))
        .unwrap()
        .stock;
    act(&mut w, org, 6, CharterAction::Inspect { stock }).unwrap();
    act(&mut w, org, 6, office(2, OfficeAction::Certify)).unwrap();
    assert!(
        act(
            &mut w,
            org,
            2,
            office(1, OfficeAction::Commission(PersonId(2)))
        )
        .is_err()
    );
    assert_eq!(w.replay().unwrap(), w);
}
