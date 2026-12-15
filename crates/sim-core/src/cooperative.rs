//! A local organization with a durable identity and an explicit membership lifecycle.
use crate::*;
use std::collections::BTreeSet;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CooperativeCharter {
    pub version: u32,
    pub organization: Organization,
    pub positions: PoliticalPositions,
    pub location: LocationId,
    pub station: YardPoint,
    pub contact: StationContact,
    pub auto_found_day: u64,
    pub npc_alignment: i16,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CooperativeAction {
    Found,
    Join,
    Leave,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CooperativePhase {
    Proposed,
    Active,
    Dissolved,
}

impl CooperativePhase {
    pub(crate) fn from_register(registered: bool, members: usize) -> Self {
        if !registered {
            Self::Proposed
        } else if members == 0 {
            Self::Dissolved
        } else {
            Self::Active
        }
    }

    fn after(self, action: CooperativeAction, member: bool, members: usize) -> Result<Self> {
        match (self, action, member) {
            (Self::Proposed, CooperativeAction::Found, false)
            | (Self::Active, CooperativeAction::Join, false) => Ok(Self::Active),
            (Self::Active, CooperativeAction::Leave, true) if members == 1 => Ok(Self::Dissolved),
            (Self::Active, CooperativeAction::Leave, true) => Ok(Self::Active),
            _ => Err("cooperative membership action unavailable".into()),
        }
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct CooperativeView {
    pub organization: OrgId,
    pub name: String,
    pub phase: CooperativePhase,
    pub members: usize,
    pub station: YardPoint,
    pub use_cm: i64,
    pub action: Option<CooperativeAction>,
}

impl CooperativeCharter {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("cooperative charter: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let organization = &self.organization;
        if self.version != 1
            || organization.id.0 == 0
            || organization.name.trim().is_empty()
            || organization.name.chars().count() > 40
            || organization.name.chars().any(char::is_control)
            || organization
                .appearance
                .as_ref()
                .is_some_and(|style| !style.valid())
            || scenario.organizations.iter().any(|existing| {
                existing.id == organization.id || existing.name == organization.name
            })
            || !self.positions.valid()
            || scenario
                .quarter
                .as_ref()
                .is_none_or(|quarter| quarter.location != self.location)
            || !crate::quarter::inside_quarter(self.station)
            || !self.contact.valid()
            || !(1..=MAX_DAYS).contains(&self.auto_found_day)
            || !(0..=100).contains(&self.npc_alignment)
        {
            return Err("invalid cooperative charter".into());
        }
        Ok(())
    }

    fn resident(&self, scenario: &Scenario, person: PersonId) -> bool {
        scenario
            .quarter
            .as_ref()
            .is_some_and(|quarter| quarter.homes.iter().any(|home| home.resident == person))
    }

    fn allows_autonomous(
        &self,
        scenario: &Scenario,
        tick: u64,
        actor: PersonId,
        action: CooperativeAction,
    ) -> bool {
        let timed = match action {
            CooperativeAction::Found => tick >= self.auto_found_day,
            CooperativeAction::Join => true,
            CooperativeAction::Leave => false,
        };
        timed
            && scenario
                .social_profiles
                .as_ref()
                .and_then(|profiles| profiles.resident(actor))
                .is_some_and(|profile| {
                    profile.beliefs.alignment(self.positions) >= self.npc_alignment
                })
    }
}

impl Scenario {
    pub fn with_cooperative_charter(mut self, charter: CooperativeCharter) -> Result<Self> {
        if self.cooperative_charter.is_some() {
            return Err("cooperative charter already configured".into());
        }
        self.cooperative_charter = Some(charter);
        self.validate()?;
        Ok(self)
    }
}

impl World {
    fn cooperative_members(&self, organization: OrgId) -> impl Iterator<Item = PersonId> {
        self.people
            .values()
            .filter(move |person| person.memberships.contains(&organization))
            .map(|person| person.id)
    }

    fn cooperative_phase(&self, id: OrgId, members: usize) -> CooperativePhase {
        CooperativePhase::from_register(self.organizations.contains_key(&id), members)
    }

    fn can_use_cooperative(&self, actor: &Person) -> bool {
        actor.active
            && self
                .yard
                .as_ref()
                .is_none_or(|yard| yard.health(actor.id) > 0)
    }

    fn cooperative_work(&self, charter: &CooperativeCharter, actor: PersonId) -> Option<EventId> {
        if charter.resident(&self.scenario, actor) {
            self.quarter_work(actor)
        } else {
            None
        }
    }

    pub(crate) fn apply_cooperative(
        &mut self,
        charter: &CooperativeCharter,
        actor: &Person,
        action: CooperativeAction,
        at: YardPoint,
        origin: Origin,
    ) -> Result<LocalOutcome> {
        if !self.can_use_cooperative(actor)
            || (origin == Origin::Autonomous
                && (self.player_character == Some(actor.id)
                    || !charter.allows_autonomous(&self.scenario, self.tick, actor.id, action)))
        {
            return Err("actor unavailable for cooperative membership".into());
        }
        at.require_contact(charter.station, charter.contact.radius())?;
        let id = charter.organization.id;
        let members = self.cooperative_members(id).count();
        let phase = self.cooperative_phase(id, members).after(
            action,
            actor.memberships.contains(&id),
            members,
        )?;
        let causes = if action == CooperativeAction::Leave {
            vec![]
        } else {
            vec![
                self.cooperative_work(charter, actor.id)
                    .ok_or("a quarter resident must contribute workshop work before joining")?,
            ]
        };
        if action == CooperativeAction::Found {
            self.organizations.insert(id, charter.organization.clone());
            for location in self.locations.values_mut() {
                location.support.factions.insert(id, 0);
            }
        }
        let memberships = &mut self
            .people
            .get_mut(&actor.id)
            .ok_or("actor unavailable")?
            .memberships;
        if action == CooperativeAction::Leave {
            memberships.remove(&id);
        } else {
            memberships.insert(id);
        }
        Ok(LocalOutcome {
            kind: EventKind::CooperativeChanged { action, phase },
            location: charter.location,
            institutions: vec![],
            causes,
        })
    }

    pub(crate) fn cooperative_day(&mut self) -> Result<()> {
        let Some(charter) = self.scenario.cooperative_charter.as_ref() else {
            return Ok(());
        };
        let id = charter.organization.id;
        let action = match self.cooperative_phase(id, self.cooperative_members(id).count()) {
            CooperativePhase::Proposed if self.tick >= charter.auto_found_day => {
                CooperativeAction::Found
            }
            CooperativePhase::Active => CooperativeAction::Join,
            _ => return Ok(()),
        };
        let actor = self
            .scenario
            .quarter
            .iter()
            .flat_map(|quarter| &quarter.homes)
            .map(|home| home.resident)
            .filter(|&person| {
                let p = &self.people[&person];
                self.player_character != Some(person)
                    && self.can_use_cooperative(p)
                    && !p.memberships.contains(&id)
                    && charter.allows_autonomous(&self.scenario, self.tick, person, action)
                    && self.cooperative_work(charter, person).is_some()
            })
            .min();
        if let Some(actor) = actor {
            self.apply(
                Envelope {
                    id: self.next_command,
                    actor,
                    command: Command::Cooperative {
                        action,
                        at: charter.station,
                    },
                },
                Origin::Autonomous,
            )?;
        }
        Ok(())
    }

    pub(crate) fn cooperative_view(&self, actor: Option<PersonId>) -> Option<CooperativeView> {
        let charter = self.scenario.cooperative_charter.as_ref()?;
        let id = charter.organization.id;
        let members = self.cooperative_members(id).count();
        let phase = self.cooperative_phase(id, members);
        let action = actor
            .filter(|id| self.can_use_cooperative(&self.people[id]))
            .and_then(|person| match phase {
                CooperativePhase::Active if self.people[&person].memberships.contains(&id) => {
                    Some(CooperativeAction::Leave)
                }
                CooperativePhase::Proposed if self.cooperative_work(charter, person).is_some() => {
                    Some(CooperativeAction::Found)
                }
                CooperativePhase::Active if self.cooperative_work(charter, person).is_some() => {
                    Some(CooperativeAction::Join)
                }
                _ => None,
            });
        Some(CooperativeView {
            organization: id,
            name: charter.organization.name.clone(),
            phase,
            members,
            station: charter.station,
            use_cm: charter.contact.radius(),
            action,
        })
    }

    pub(crate) fn validate_cooperative_input(
        &self,
        accepted: &Accepted,
        controlled: Option<PersonId>,
    ) -> Result<()> {
        let charter = self
            .scenario
            .cooperative_charter
            .as_ref()
            .ok_or("cooperative input without a charter")?;
        let Command::Cooperative { action, .. } = accepted.envelope.command else {
            return Err("invalid cooperative input".into());
        };
        let actor = accepted.envelope.actor;
        if accepted.origin == Origin::Autonomous
            && (controlled == Some(actor)
                || !charter.allows_autonomous(&self.scenario, accepted.tick, actor, action))
        {
            return Err("invalid autonomous cooperative action".into());
        }
        Ok(())
    }

    pub(crate) fn validate_cooperative_history(&self) -> Result<()> {
        let Some(charter) = self.scenario.cooperative_charter.as_ref() else {
            return Ok(());
        };
        let id = charter.organization.id;
        let mut inputs = self
            .accepted
            .iter()
            .filter(|input| matches!(input.envelope.command, Command::Cooperative { .. }));
        let mut phase = CooperativePhase::Proposed;
        let mut members = BTreeSet::new();
        for event_id in self.history.get(&Entity::Organization(id)) {
            let event = &self.events[event_id.0 as usize - 1];
            let EventKind::CooperativeChanged {
                action,
                phase: recorded,
            } = event.kind
            else {
                return Err("invalid cooperative history event".into());
            };
            let input = inputs.next().ok_or("missing cooperative input")?;
            let Command::Cooperative {
                action: requested,
                at,
            } = input.envelope.command
            else {
                return Err("invalid cooperative input".into());
            };
            let actor = input.envelope.actor;
            if requested != action
                || input.tick != event.tick
                || event.participants != [actor]
                || event.location != charter.location
                || event.organizations != [id]
                || !event.institutions.is_empty()
                || event.audience != Audience::Public
            {
                return Err("cooperative event disagrees with command".into());
            }
            at.require_contact(charter.station, charter.contact.radius())?;
            match (action, event.causes.as_slice()) {
                (CooperativeAction::Leave, []) => {}
                (CooperativeAction::Found | CooperativeAction::Join, [work])
                    if charter.resident(&self.scenario, actor)
                        && self.quarter_work_event(&self.events[work.0 as usize - 1], actor) => {}
                _ => return Err("invalid cooperative qualification evidence".into()),
            }
            phase = phase.after(action, members.contains(&actor), members.len())?;
            if phase != recorded {
                return Err("invalid cooperative phase in history".into());
            }
            if action == CooperativeAction::Leave {
                members.remove(&actor);
            } else {
                members.insert(actor);
            }
        }
        if inputs.next().is_some()
            || self.cooperative_phase(id, self.cooperative_members(id).count()) != phase
            || !self.cooperative_members(id).eq(members)
            || self.locations.values().any(|location| {
                location.controller == id
                    || location.successor == id
                    || location
                        .support
                        .factions
                        .get(&id)
                        .is_some_and(|share| *share != 0)
            })
            || self
                .institutions
                .values()
                .any(|institution| institution.owner == id || institution.operator == id)
        {
            return Err("cooperative snapshot disagrees with history or charter".into());
        }
        Ok(())
    }
}
