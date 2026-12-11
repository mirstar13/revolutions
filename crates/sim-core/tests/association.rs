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
