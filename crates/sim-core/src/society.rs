//! Authored resident profiles and public faction platforms for affiliation and work.
use crate::*;
use std::cmp::Reverse;
use std::collections::BTreeSet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PoliticalPositions {
    pub local_autonomy: i8,
    pub worker_representation: i8,
    pub public_services: i8,
}

impl PoliticalPositions {
    pub(crate) fn valid(self) -> bool {
        [
            self.local_autonomy,
            self.worker_representation,
            self.public_services,
        ]
        .into_iter()
        .all(|position| (-100..=100).contains(&position))
    }

    pub(crate) fn alignment(self, platform: Self) -> i16 {
        let distance = i16::from(self.local_autonomy.abs_diff(platform.local_autonomy))
            + i16::from(
                self.worker_representation
                    .abs_diff(platform.worker_representation),
            )
            + i16::from(self.public_services.abs_diff(platform.public_services));
        100 - distance / 3
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ResidentProfile {
    pub person: PersonId,
    pub civic_engagement: u8,
    pub fabrication: u8,
    pub beliefs: PoliticalPositions,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub temperament: Option<Temperament>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub aspiration: Option<Aspiration>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Temperament {
    pub caution: u8,
    pub sociability: u8,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Aspiration {
    SteadyWork,
    PrivateLife,
    GoodNeighbors,
    LocalAutonomy,
    WorkerRepresentation,
    PublicService,
}

impl Aspiration {
    fn score(self, positions: PoliticalPositions) -> i16 {
        let priority = match self {
            Self::PrivateLife => return -4,
            Self::SteadyWork | Self::GoodNeighbors => return 0,
            Self::LocalAutonomy => positions.local_autonomy,
            Self::WorkerRepresentation => positions.worker_representation,
            Self::PublicService => positions.public_services,
        };
        i16::from(priority) / 10
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FactionPlatform {
    pub organization: OrgId,
    pub positions: PoliticalPositions,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FabricationBonus {
    pub minimum_skill: u8,
    pub units: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SocialProfiles {
    pub version: u32,
    pub residents: Vec<ResidentProfile>,
    pub platforms: Vec<FactionPlatform>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub fabrication_bonus: Option<FabricationBonus>,
}

impl SocialProfiles {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("social profiles: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        if !(1..=3).contains(&self.version)
            || (self.version == 1 && self.residents.is_empty())
            || self.platforms.is_empty()
        {
            return Err("invalid social profile version or roster".into());
        }
        let mut residents = BTreeSet::new();
        for profile in &self.residents {
            if !residents.insert(profile.person)
                || !scenario
                    .people
                    .iter()
                    .any(|person| person.id == profile.person)
                || profile.civic_engagement > 100
                || profile.fabrication > 100
                || !profile.beliefs.valid()
                || profile
                    .temperament
                    .is_some_and(|traits| traits.caution > 100 || traits.sociability > 100)
            {
                return Err("invalid or duplicate resident profile".into());
            }
        }
        let mut factions = BTreeSet::new();
        for platform in &self.platforms {
            if !factions.insert(platform.organization)
                || !scenario
                    .organizations
                    .iter()
                    .any(|org| org.id == platform.organization)
                || !platform.positions.valid()
            {
                return Err("invalid or duplicate faction platform".into());
            }
        }
        if self.fabrication_bonus.as_ref().is_some_and(|bonus| {
            !(1..=100).contains(&bonus.minimum_skill) || !(1..=100).contains(&bonus.units)
        }) {
            return Err("invalid workshop fabrication bonus".into());
        }
        Ok(())
    }

    pub(crate) fn resident(&self, id: PersonId) -> Option<&ResidentProfile> {
        self.residents.iter().find(|profile| profile.person == id)
    }
}

impl Scenario {
    pub fn with_social_profiles(mut self, profiles: SocialProfiles) -> Result<Self> {
        if self.social_profiles.is_some() {
            return Err("social profiles already configured".into());
        }
        self.social_profiles = Some(profiles);
        self.validate()?;
        Ok(self)
    }
}

impl World {
    /// Version two draws keyed fields independently of the strategic RNG and roster order.
    pub(crate) fn baseline_profile(&self, id: PersonId) -> Option<ResidentProfile> {
        let profiles = self.scenario.social_profiles.as_ref()?;
        if let Some(authored) = profiles.resident(id) {
            return Some(authored.clone());
        }
        if profiles.version < 2 {
            return None;
        }
        let mut key = self.seed ^ (u64::from(id.0) << 32);
        for byte in self.scenario.content_version.bytes() {
            key = (key ^ u64::from(byte)).wrapping_mul(0x100000001b3);
        }
        let draw = |field: u64, range: u64| -> u8 {
            let mut n = key.wrapping_add(field.wrapping_mul(0x9e3779b97f4a7c15));
            n = (n ^ (n >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
            n = (n ^ (n >> 27)).wrapping_mul(0x94d049bb133111eb);
            ((n ^ (n >> 31)) % range) as u8
        };
        let position = |field| draw(field, 81) as i8 - draw(field + 20, 81) as i8;
        Some(ResidentProfile {
            person: id,
            civic_engagement: draw(1, 51) + draw(2, 26),
            fabrication: draw(3, 51) + draw(4, 36),
            temperament: Some(Temperament {
                caution: draw(5, 101),
                sociability: draw(6, 101),
            }),
            beliefs: PoliticalPositions {
                local_autonomy: position(7),
                worker_representation: position(8),
                public_services: position(9),
            },
            aspiration: Some(match draw(10, 9) {
                0 => Aspiration::LocalAutonomy,
                1 => Aspiration::WorkerRepresentation,
                2 => Aspiration::PublicService,
                3 | 4 => Aspiration::SteadyWork,
                5 | 6 => Aspiration::PrivateLife,
                _ => Aspiration::GoodNeighbors,
            }),
        })
    }

    pub(crate) fn current_profile(&self, id: PersonId) -> Option<ResidentProfile> {
        let mut profile = self.baseline_profile(id)?;
        if self.projects_social_state() {
            if let Some(record) = self.social_experience.get(&id) {
                record.apply_beliefs(&mut profile);
            }
        } else if self.scenario.social_profiles.as_ref()?.version == 2 {
            // People update their views only through work or services they directly took part in.
            // Repeated encounters yield a small, bounded change relative to initial convictions.
            let mut work = 0u8;
            let mut service = 0u8;
            for event_id in self.history.get(&Entity::Person(id)) {
                let event = &self.events[event_id.0 as usize - 1];
                if !event.audience.allows(id) {
                    continue;
                }
                match event.kind {
                    EventKind::Produced { .. } if event.participants.len() > 1 => {
                        work = work.saturating_add(1)
                    }
                    EventKind::Service { .. } | EventKind::ParcelDelivered { .. } => {
                        service = service.saturating_add(1)
                    }
                    _ => {}
                }
            }
            let interval = 3 + profile.temperament.map_or(0, |t| t.caution / 25);
            profile.beliefs.worker_representation =
                (profile.beliefs.worker_representation + (work / interval).min(12) as i8).min(100);
            profile.beliefs.public_services =
                (profile.beliefs.public_services + (service / interval).min(12) as i8).min(100);
        }
        Some(profile)
    }

    pub(crate) fn fabrication_bonus(&self, crew: &[PersonId]) -> u64 {
        let Some(profiles) = &self.scenario.social_profiles else {
            return 0;
        };
        profiles.fabrication_bonus.as_ref().map_or(0, |bonus| {
            if crew.iter().any(|id| {
                self.baseline_profile(*id)
                    .is_some_and(|profile| profile.fabrication >= bonus.minimum_skill)
            }) {
                bonus.units
            } else {
                0
            }
        })
    }

    pub(crate) fn affiliation_intent(&mut self, id: PersonId) -> Option<Command> {
        if let Some(profiles) = &self.scenario.social_profiles
            && let Some(profile) = self.current_profile(id)
        {
            return self.civic_intent(&self.people[&id], &profile, &profiles.platforms);
        }

        let index = (self.random() % self.scenario.organizations.len() as u64) as usize;
        let organization = self.scenario.organizations[index].id;
        let actor = &self.people[&id];
        if actor.memberships.contains(&organization) {
            // Screen officeholders before submitting the legacy autonomous intent.
            self.can_leave(actor, organization)
                .then_some(Command::Leave { organization })
        } else {
            Some(Command::Join { organization })
        }
    }

    fn civic_intent(
        &self,
        actor: &Person,
        profile: &ResidentProfile,
        platforms: &[FactionPlatform],
    ) -> Option<Command> {
        let traits = profile.temperament.unwrap_or(Temperament {
            caution: 0,
            sociability: 0,
        });
        let join_threshold =
            70 - i16::from(profile.civic_engagement) / 2 + i16::from(traits.caution) / 10;
        let peers: BTreeSet<_> = if traits.sociability == 0 {
            BTreeSet::new()
        } else if self.projects_social_state() {
            self.social_experience
                .get(&actor.id)
                .into_iter()
                .flat_map(|r| r.recent_peers(self.tick))
                .collect()
        } else {
            self.shared_experiences(actor.id)
                .take_while(|(day, _, _)| self.tick.saturating_sub(*day) <= 14)
                .map(|(_, peer, _)| peer)
                .collect()
        };
        let ties = self.relationships(actor.id);
        platforms
            .iter()
            .filter_map(|platform| {
                let organization = platform.organization;
                let alignment = profile.beliefs.alignment(platform.positions);
                // A margin between joining and leaving keeps moderate affiliations stable.
                if actor.memberships.contains(&organization) {
                    (alignment < 0 && self.can_leave(actor, organization)).then_some((
                        -alignment,
                        organization,
                        Command::Leave { organization },
                    ))
                } else {
                    let aspiration = profile
                        .aspiration
                        .map_or(0, |goal| goal.score(platform.positions));
                    let peer_influence = if peers.iter().any(|id| {
                        self.people[id].active
                            && self.people[id].memberships.contains(&organization)
                    }) {
                        i16::from(traits.sociability) / 12
                    } else {
                        0
                    };
                    let trusted_peer = ties
                        .iter()
                        .filter(|tie| self.people[&tie.peer].memberships.contains(&organization))
                        .map(|tie| (i16::from(tie.trust) - i16::from(tie.resentment)) / 8)
                        .max()
                        .unwrap_or(0);
                    let utility =
                        alignment + aspiration + peer_influence + trusted_peer - join_threshold;
                    (utility >= 0).then_some((
                        utility,
                        organization,
                        Command::Join { organization },
                    ))
                }
            })
            .max_by_key(|(utility, organization, _)| (*utility, Reverse(*organization)))
            .map(|(_, _, command)| command)
    }
}
