use sim_core::*;

fn scenario() -> Scenario {
    Scenario::parse(include_str!("../../../scenarios/industrial_district.toml")).unwrap()
}

fn profiles() -> SocialProfiles {
    SocialProfiles::parse(include_str!(
        "../../../scenarios/velin_social_profiles.toml"
    ))
    .unwrap()
}

fn world(profiles: SocialProfiles) -> World {
    let mut world = World::new(scenario().with_social_profiles(profiles).unwrap(), 42).unwrap();
    world.bind_local_player().unwrap();
    world
}

#[test]
fn beliefs_and_engagement_guide_npcs_and_preserve_player_choice() {
    let mut default = world(profiles());
    let mut revised = profiles();
    let rin = revised
        .residents
        .iter_mut()
        .find(|p| p.person == PersonId(9))
        .unwrap();
    rin.civic_engagement = 100;
    let mut engaged = world(revised);

    default.advance(7).unwrap();
    engaged.advance(7).unwrap();
    let people = default.people();
    assert!(people[&PersonId(1)].memberships.is_empty());
    assert!(people[&PersonId(2)].memberships.contains(&OrgId(2)));
    assert!(people[&PersonId(7)].memberships.contains(&OrgId(3)));
    assert!(!people[&PersonId(9)].memberships.contains(&OrgId(3)));
    assert!(
        engaged.people()[&PersonId(9)]
            .memberships
            .contains(&OrgId(3))
    );
    default.advance(7).unwrap();
    assert!(
        !default.people()[&PersonId(2)]
            .memberships
            .contains(&OrgId(1))
    );
    assert_eq!(default.replay().unwrap(), default);
}

#[test]
fn fabrication_bonus_is_bounded_and_profiles_are_scoped() {
    let mut skilled = world(profiles());
    let mut revised = profiles();
    for resident in &mut revised.residents {
        resident.fabrication = 0;
    }
    let mut unskilled = world(revised);
    skilled.advance(1).unwrap();
    unskilled.advance(1).unwrap();
    assert_eq!(skilled.resource_totals().1, 4);
    assert_eq!(unskilled.resource_totals().1, 3);

    let player = skilled.snapshot(ViewContext::Actor(PersonId(1))).unwrap();
    assert_eq!(player.faction_platforms.len(), 3);
    assert_eq!(
        player
            .people
            .iter()
            .filter_map(|person| person.profile.as_ref())
            .count(),
        1,
    );
    assert_eq!(
        player.people[0].profile.as_ref().unwrap().person,
        PersonId(1)
    );
    let developer = skilled.snapshot(ViewContext::Developer).unwrap();
    assert_eq!(
        developer
            .people
            .iter()
            .filter(|person| person.profile.is_some())
            .count(),
        6
    );
    let restored = World::from_snapshot(&skilled.canonical_bytes().unwrap()).unwrap();
    assert_eq!(restored, skilled);
    assert_eq!(restored.replay().unwrap(), skilled);
}

#[test]
fn profile_content_rejects_bad_references_bounds_and_duplicates() {
    let mut invalid = profiles();
    invalid.residents[0].person = PersonId(999);
    assert!(scenario().with_social_profiles(invalid).is_err());
    let mut invalid = profiles();
    invalid.residents[0].beliefs.public_services = 101;
    assert!(scenario().with_social_profiles(invalid).is_err());
    let mut invalid = profiles();
    invalid.platforms.push(invalid.platforms[0].clone());
    assert!(scenario().with_social_profiles(invalid).is_err());
}

#[test]
fn aspiration_changes_a_borderline_affiliation_decision() {
    let mut baseline = profiles();
    baseline
        .platforms
        .retain(|platform| platform.organization == OrgId(3));
    let rin = baseline
        .residents
        .iter_mut()
        .find(|profile| profile.person == PersonId(9))
        .unwrap();
    rin.civic_engagement = 42;
    rin.temperament = None;
    rin.aspiration = None;
    let mut ambitious = baseline.clone();
    ambitious
        .residents
        .iter_mut()
        .find(|profile| profile.person == PersonId(9))
        .unwrap()
        .aspiration = Some(Aspiration::PublicService);
    let mut ordinary = world(baseline);
    let mut ambitious = world(ambitious);
    ordinary.advance(7).unwrap();
    ambitious.advance(7).unwrap();
    assert!(
        !ordinary.people()[&PersonId(9)]
            .memberships
            .contains(&OrgId(3))
    );
    assert!(
        ambitious.people()[&PersonId(9)]
            .memberships
            .contains(&OrgId(3))
    );
    assert_eq!(ambitious.replay().unwrap(), ambitious);
}
