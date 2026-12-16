use serde_json::json;
use sim_core::*;
#[path = "support/shift.rs"]
mod shift;
use shift::*;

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
