//! Local public support responds to visible service outcomes.
use crate::*;
use std::collections::VecDeque;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PublicSentiment {
    pub version: u32,
    pub clinic_full: i16,
    pub clinic_short: i16,
    pub quay_full: i16,
    pub quay_short: i16,
    pub assembly_funded: i16,
}

impl PublicSentiment {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("public sentiment: {error}"))
    }

    pub(crate) fn validate(&self) -> Result<()> {
        if !(1..=2).contains(&self.version)
            || [
                self.clinic_full,
                self.clinic_short,
                self.quay_full,
                self.quay_short,
                self.assembly_funded,
            ]
            .into_iter()
            .any(|points| !(1..=1000).contains(&points))
        {
            return Err("invalid public sentiment rules".into());
        }
        Ok(())
    }

    pub(crate) fn outcome(
        &self,
        scenario: &Scenario,
        kind: &EventKind,
        institutions: &[InstitutionId],
    ) -> Option<(InstitutionId, i16)> {
        Some(match *kind {
            EventKind::Service { consumed, .. } if institutions == [scenario.clinic] => {
                let points = if consumed >= scenario.service_per_day {
                    self.clinic_full
                } else {
                    -self.clinic_short
                };
                (scenario.clinic, points)
            }
            EventKind::QuayWaterDay { served, .. } => {
                let quay = scenario.waterfront.as_ref()?;
                let points = if served >= quay.market_demand {
                    self.quay_full
                } else {
                    -self.quay_short
                };
                (quay.market_cistern, points)
            }
            EventKind::QuarterClosed {
                resolution: QuarterResolution::Built(_),
                supplies_spent,
                ..
            } if supplies_spent > 0 => (scenario.civic.as_ref()?.office, self.assembly_funded),
            _ => return None,
        })
    }

    fn response(&self, scenario: &Scenario, event: &Event) -> Option<SupportResponse> {
        let (organization, points) = if let EventKind::FindingPublished { finding } = event.kind {
            finding.response(scenario, event)?
        } else {
            let (institution, points) = self.outcome(scenario, &event.kind, &event.institutions)?;
            let organization = if self.version == 2 {
                *event.organizations.first()?
            } else {
                scenario
                    .institutions
                    .iter()
                    .find(|entry| entry.id == institution)?
                    .operator
            };
            (organization, points)
        };
        Some(SupportResponse {
            cause: event.id,
            tick: event.tick,
            location: event.location,
            organization,
            points,
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct SupportResponse {
    cause: EventId,
    tick: u64,
    location: LocationId,
    organization: OrgId,
    points: i16,
}

impl SupportResponse {
    fn apply(mut self, support: &mut PoliticalSupport) -> Result<Option<Self>> {
        let share = support
            .factions
            .get_mut(&self.organization)
            .ok_or("missing public support share")?;
        self.points = if self.points > 0 {
            let amount = self.points.unsigned_abs().min(support.neutral);
            support.neutral -= amount;
            *share += amount;
            amount as i16
        } else {
            let amount = self.points.unsigned_abs().min(*share);
            *share -= amount;
            support.neutral += amount;
            -(amount as i16)
        };
        Ok((self.points != 0).then_some(self))
    }

    fn kind(&self) -> EventKind {
        EventKind::SupportShifted {
            organization: self.organization,
            points: self.points,
        }
    }
}

impl Scenario {
    pub fn with_public_sentiment(mut self, rules: PublicSentiment) -> Result<Self> {
        if self.public_sentiment.is_some() {
            return Err("public sentiment already configured".into());
        }
        self.public_sentiment = Some(rules);
        self.validate()?;
        Ok(self)
    }
}

impl World {
    pub(crate) fn update_public_sentiment(&mut self, first_event: usize) -> Result<()> {
        let Some(rules) = &self.scenario.public_sentiment else {
            return Ok(());
        };
        let responses: Vec<_> = self.events[first_event..]
            .iter()
            .filter_map(|event| rules.response(&self.scenario, event))
            .collect();
        for response in responses {
            let place = self
                .locations
                .get_mut(&response.location)
                .ok_or("missing location for public sentiment")?;
            if let Some(change) = response.apply(&mut place.support)? {
                let id = self.emit(
                    change.kind(),
                    vec![],
                    change.location,
                    vec![],
                    vec![change.organization],
                    vec![change.cause],
                    Audience::Public,
                )?;
                if let Some(review) = &mut self.review {
                    review.record_response(change.cause, id);
                }
            }
        }
        Ok(())
    }

    pub(crate) fn validate_public_sentiment(&self) -> Result<()> {
        let Some(rules) = &self.scenario.public_sentiment else {
            return Ok(());
        };
        let mut support: BTreeMap<_, _> = self
            .scenario
            .locations
            .iter()
            .map(|place| (place.id, place.support.clone()))
            .collect();
        let mut expected = VecDeque::<SupportResponse>::new();
        for event in &self.events {
            if rules.version == 2
                && rules
                    .outcome(&self.scenario, &event.kind, &event.institutions)
                    .is_some()
                && event.organizations.len() != 1
            {
                return Err("missing historical service operator".into());
            }
            if expected
                .front()
                .is_some_and(|change| change.tick < event.tick)
            {
                return Err("missing public support event".into());
            }
            if matches!(event.kind, EventKind::SupportShifted { .. }) {
                let change = expected
                    .pop_front()
                    .ok_or("public support change without a service outcome")?;
                if event.kind != change.kind()
                    || event.tick != change.tick
                    || event.location != change.location
                    || event.organizations != [change.organization]
                    || event.causes != [change.cause]
                    || !event.participants.is_empty()
                    || !event.institutions.is_empty()
                    || event.audience != Audience::Public
                {
                    return Err("public support event disagrees with its service outcome".into());
                }
            } else if let Some(response) = rules.response(&self.scenario, event)
                && let Some(change) = response.apply(
                    support
                        .get_mut(&response.location)
                        .ok_or("missing public support history location")?,
                )?
            {
                expected.push_back(change);
            }
        }
        if !expected.is_empty()
            || support.iter().any(|(id, initial)| {
                let current = &self.locations[id].support;
                current.neutral != initial.neutral
                    || initial
                        .factions
                        .iter()
                        .any(|(org, share)| current.factions.get(org) != Some(share))
            })
        {
            return Err("public support disagrees with service history".into());
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn operator_changes_do_not_reassign_prior_clinic_outcomes() {
        let mut scenario =
            Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))
                .unwrap()
                .with_public_sentiment(
                    PublicSentiment::parse(include_str!(
                        "../../../scenarios/velin_public_sentiment_v2.toml"
                    ))
                    .unwrap(),
                )
                .unwrap();
        let clinic = scenario.clinic;
        scenario
            .institutions
            .iter_mut()
            .find(|i| i.id == clinic)
            .unwrap()
            .stock = 50;
        let mut world = World::new(scenario, 42).unwrap();
        let original = world.institutions[&clinic].operator;
        let successor = *world
            .organizations
            .keys()
            .find(|id| **id != original)
            .unwrap();
        world.advance(1).unwrap();
        let officer = world.institutions[&clinic].officer;
        world
            .people
            .get_mut(&officer)
            .unwrap()
            .memberships
            .insert(successor);
        world.institutions.get_mut(&clinic).unwrap().operator = successor;
        world.advance(1).unwrap();
        let operators: Vec<_> = world
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::Service { .. }))
            .map(|e| e.organizations.clone())
            .collect();
        assert_eq!(operators, [vec![original], vec![successor]]);
        world.validate_public_sentiment().unwrap();
    }
}
