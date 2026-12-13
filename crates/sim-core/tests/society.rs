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

#[test]
fn generated_profiles_and_lived_experience_are_reproducible_and_private() {
    let v2 = SocialProfiles::parse(include_str!(
        "../../../scenarios/velin_social_profiles_v2.toml"
    ))
    .unwrap();
    let authored = v2.residents[0].clone();
    let mut world = world(v2);
    let initial = world.snapshot(ViewContext::Developer).unwrap();
    let rerolled = world
        .developer_reseed(8001)
        .unwrap()
        .snapshot(ViewContext::Developer)
        .unwrap();
    assert!(initial.people.iter().all(|p| p.profile.is_some()));
    let person = initial
        .people
        .iter()
        .position(|p| p.id == authored.person)
        .unwrap();
    assert_eq!(initial.people[person].profile.as_ref(), Some(&authored));
    assert_eq!(rerolled.people[person].profile.as_ref(), Some(&authored));
    assert!(
        initial
            .people
            .iter()
            .zip(&rerolled.people)
            .any(|(a, b)| a.profile != b.profile)
    );

    world.advance(14).unwrap();
    let changed = world.snapshot(ViewContext::Developer).unwrap();
    let participant = changed
        .people
        .iter()
        .find(|p| !p.relationships.is_empty())
        .unwrap();
    assert!(
        participant
            .relationships
            .iter()
            .all(|t| t.peer != participant.id && t.trust > 0)
    );
    assert!(
        changed
            .people
            .iter()
            .any(|p| Some(p.profile.as_ref().unwrap().beliefs) != p.initial_beliefs)
    );
    for peer in world
        .snapshot(ViewContext::Actor(participant.id))
        .unwrap()
        .people
    {
        if peer.id != participant.id {
            assert!(
                peer.relationships.is_empty()
                    && peer.initial_beliefs.is_none()
                    && peer.profile.is_none()
            );
        }
    }
    let loaded = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
    assert_eq!(loaded.replay().unwrap(), world);
    let restored = loaded.snapshot(ViewContext::Developer).unwrap();
    assert_eq!(
        serde_json::to_value(restored).unwrap(),
        serde_json::to_value(changed).unwrap()
    );
}

#[test]
fn version_two_society_digest_is_stable() {
    let rules = SocialProfiles::parse(include_str!(
        "../../../scenarios/velin_social_profiles_v2.toml"
    ))
    .unwrap();
    let mut world = World::new(scenario().with_social_profiles(rules).unwrap(), 42).unwrap();
    world.advance(14).unwrap();
    assert_eq!(
        world.digest().unwrap(),
        "196e03f9ef70e3e845372f75cc2e70aa6df964928dfb348db805c19c512591e7"
    );
}

#[test]
fn repeated_shared_shifts_change_a_borderline_affiliation_decision() {
    let mut rules = profiles();
    rules.version = 2;
    rules.platforms = vec![FactionPlatform {
        organization: OrgId(3),
        positions: PoliticalPositions {
            local_autonomy: 94,
            worker_representation: 3,
            public_services: 0,
        },
    }];
    let worker = rules
        .residents
        .iter_mut()
        .find(|p| p.person == PersonId(2))
        .unwrap();
    worker.beliefs = PoliticalPositions {
        local_autonomy: 0,
        worker_representation: 0,
        public_services: 0,
    };
    worker.aspiration = None;
    worker.temperament = None;
    worker.civic_engagement = 0;
    let mut world = world(rules);
    world.advance(7).unwrap();
    assert!(!world.people()[&PersonId(2)].memberships.contains(&OrgId(3)));
    world.advance(7).unwrap();
    assert!(world.people()[&PersonId(2)].memberships.contains(&OrgId(3)));
}

#[test]
fn materialized_ties_remember_the_helper_and_reject_false_history() {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml")).unwrap();
    let def = source.encounters[0].clone();
    let actor = source.neutral_actor;
    let helper = def.helper;
    let observer = PersonId(104);
    assert_ne!(observer, helper);
    let mut world = World::new(source, 1).unwrap();
    let submit = |world: &mut World, action, at| {
        world.submit(
            Controller { character: actor },
            Envelope {
                id: world.next_command_id(),
                actor,
                command: Command::Encounter {
                    encounter: def.id,
                    action,
                    at,
                },
            },
        )
    };
    submit(&mut world, EncounterAction::Begin, def.desk).unwrap();
    let mut success = world.clone();
    submit(&mut success, EncounterAction::Assist, def.station).unwrap();
    let shared = success.snapshot(ViewContext::Actor(helper)).unwrap();
    assert_eq!(shared.memories[0].kind, MemoryKind::ResolvedIncident);
    assert_eq!(shared.memories[0].peer, actor);
    let outsider = success.snapshot(ViewContext::Actor(observer)).unwrap();
    assert!(outsider.memories.is_empty());
    assert!(outsider.people.iter().all(|p| p.relationships.is_empty()));
    let accepted = success.clone();
    assert!(submit(&mut success, EncounterAction::Assist, def.station).is_err());
    assert_eq!(success, accepted);
    assert_eq!(success, success.replay().unwrap());

    submit(&mut world, EncounterAction::Abandon, def.desk).unwrap();
    let report = world.snapshot(ViewContext::Developer).unwrap();
    let tie = |who| {
        &report
            .people
            .iter()
            .find(|p| p.id == who)
            .unwrap()
            .relationships[0]
    };
    assert_eq!(tie(actor).resentment, 0);
    assert_eq!(tie(helper).resentment, 2);
    let bytes = world.canonical_bytes().unwrap();
    let loaded = World::from_snapshot(&bytes).unwrap();
    assert_eq!(world, loaded.replay().unwrap());
    let mut corrupted: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
    corrupted["social_experience"][helper.0.to_string()]["peers"][actor.0.to_string()]["tie"]["trust"] =
        99.into();
    assert!(World::from_snapshot(&serde_json::to_vec(&corrupted).unwrap()).is_err());
}

#[test]
fn clinic_staff_record_partial_and_full_service_differently() {
    let source = scenario();
    let clinic = source.clinic;
    let staff = source
        .people
        .iter()
        .find(|p| p.employment == Some(clinic))
        .unwrap()
        .id;
    let service = |stock| {
        let mut fixture = source.clone();
        fixture.service_per_day = 3;
        fixture
            .institutions
            .iter_mut()
            .find(|i| i.id == clinic)
            .unwrap()
            .stock = stock;
        let rules = SocialProfiles::parse(include_str!(
            "../../../scenarios/velin_social_profiles_v3.toml"
        ))
        .unwrap();
        let mut world = World::new(fixture.with_social_profiles(rules).unwrap(), 42).unwrap();
        world.advance(1).unwrap();
        world.validate().unwrap();
        let state = serde_json::to_value(&world).unwrap();
        state["social_experience"][staff.0.to_string()]["service"]
            .as_i64()
            .unwrap()
    };
    assert_eq!(service(1), -1);
    assert_eq!(service(3), 1);
}
