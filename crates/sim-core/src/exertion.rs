//! Authored activity contacts and private, per-character exertion history.
use crate::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ActivityContact {
    Work,
    Rest,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExertionStations {
    pub location: LocationId,
    pub work: YardPoint,
    pub rest: YardPoint,
    pub contact: StationContact,
}

impl ExertionStations {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        if !self.contact.valid()
            || self.work.near(self.rest, self.contact.radius() * 2)
            || !scenario.locations.iter().any(|l| l.id == self.location)
        {
            return Err("invalid exertion stations".into());
        }
        Ok(())
    }

    fn check(&self, action: ActivityContact, at: YardPoint, winded: bool) -> Result<()> {
        if winded == (action == ActivityContact::Work) {
            return Err("activity unavailable in current condition".into());
        }
        let target = match action {
            ActivityContact::Work => self.work,
            ActivityContact::Rest => self.rest,
        };
        at.require_contact(target, self.contact.radius())
    }
}

impl World {
    pub(crate) fn winded(&self, actor: PersonId) -> bool {
        self.history
            .people
            .get(&actor)
            .into_iter()
            .flatten()
            .rev()
            .find_map(
                |id| match self.events.get(id.0.checked_sub(1)? as usize)?.kind {
                    EventKind::ExertionChanged { action } => Some(action == ActivityContact::Work),
                    _ => None,
                },
            )
            .unwrap_or(false)
    }

    pub(crate) fn exertion_contact(
        &self,
        actor: &Person,
        action: ActivityContact,
        at: YardPoint,
    ) -> Result<()> {
        let stations = self
            .scenario
            .exertion
            .ok_or("exertion stations unavailable")?;
        if actor.location != stations.location {
            return Err("actor outside activity site".into());
        }
        stations.check(action, at, self.winded(actor.id))
    }

    pub(crate) fn validate_exertion_history(&self) -> Result<()> {
        let mut events = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::ExertionChanged { .. }));
        let mut winded = std::collections::BTreeSet::new();
        for input in &self.accepted {
            let Command::ActivityContact { action, at } = input.envelope.command else {
                continue;
            };
            let stations = self
                .scenario
                .exertion
                .ok_or("activity in unsupported scenario")?;
            let actor = input.envelope.actor;
            stations.check(action, at, winded.contains(&actor))?;
            if events.next().is_none_or(|e| {
                e.kind != (EventKind::ExertionChanged { action })
                    || e.tick != input.tick
                    || e.participants != [actor]
                    || e.location != stations.location
                    || e.audience != Audience::Restricted([actor].into())
            }) {
                return Err("invalid exertion history".into());
            }
            match action {
                ActivityContact::Work => winded.insert(actor),
                ActivityContact::Rest => winded.remove(&actor),
            };
        }
        if events.next().is_some() {
            return Err("unjournaled exertion event".into());
        }
        Ok(())
    }
}
