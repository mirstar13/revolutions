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
        if self.version != 1 || self.residents.is_empty() || self.platforms.is_empty() {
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
    pub(crate) fn fabrication_bonus(&self, crew: &[PersonId]) -> u64 {
        let Some(profiles) = &self.scenario.social_profiles else {
            return 0;
        };
        profiles.fabrication_bonus.as_ref().map_or(0, |bonus| {
            if crew.iter().any(|id| {
                profiles
                    .resident(*id)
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
            && let Some(profile) = profiles.resident(id)
        {
            return self.civic_intent(&self.people[&id], profile, &profiles.platforms);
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
        let join_threshold = 70 - i16::from(profile.civic_engagement) / 2;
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
                    (alignment >= join_threshold).then_some((
                        alignment - join_threshold,
                        organization,
                        Command::Join { organization },
                    ))
                }
            })
            .max_by_key(|(utility, organization, _)| (*utility, Reverse(*organization)))
            .map(|(_, _, command)| command)
    }
}
