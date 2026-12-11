//! Registry-driven associations. An authored ID is reserved for its entire history.
use crate::*;
use std::collections::BTreeSet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Selection {
    Appointment,
    Majority,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct AssociationCharter {
    pub organization: Organization,
    pub location: LocationId,
    pub eligible: BTreeSet<PersonId>,
    pub selection: Selection,
    pub position: String,
    pub term_days: u64,
    pub activation_day: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CharterAction {
    Found,
    Join,
    Leave,
    Appoint(PersonId),
    Vote(PersonId),
    Delegate(PersonId),
    Revoke,
    SetAdmissions(bool),
}

impl CharterAction {
    pub(crate) fn participants(self, actor: PersonId) -> Vec<PersonId> {
        match self {
            Self::Appoint(target) | Self::Vote(target) | Self::Delegate(target)
                if target != actor =>
            {
                vec![actor, target]
            }
            _ => vec![actor],
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RegistryEntry {
    pub holder: Option<PersonId>,
    pub deputy: Option<PersonId>,
    pub term_end: u64,
    pub admissions_open: bool,
    ballots: BTreeMap<PersonId, PersonId>,
}

impl Default for RegistryEntry {
    fn default() -> Self {
        Self {
            holder: None,
            deputy: None,
            term_end: 0,
            admissions_open: true,
            ballots: BTreeMap::new(),
        }
    }
}

/// The same delegation rules govern registry admissions and cabinet access.
/// Eligibility and the specific power belong to the office's charter.
pub(crate) struct OfficeAuthority {
    pub holder: Option<PersonId>,
    pub deputy: Option<PersonId>,
}

impl OfficeAuthority {
    pub fn can_delegate(&self, actor: PersonId, target: PersonId) -> bool {
        self.holder == Some(actor) && target != actor && self.deputy.is_none()
    }
    pub fn can_revoke(&self, actor: PersonId) -> bool {
        self.holder == Some(actor) && self.deputy.is_some()
    }
    pub fn can_exercise(&self, actor: PersonId) -> bool {
        self.holder == Some(actor) || self.deputy == Some(actor)
    }
}

impl RegistryEntry {
    fn vacate(&mut self) {
        self.holder = None;
        self.deputy = None;
        self.term_end = 0;
        self.ballots.clear();
    }
    fn select(&mut self, holder: PersonId, tick: u64, term: u64) -> Result<()> {
        self.vacate();
        self.holder = Some(holder);
        self.term_end = tick.checked_add(term).ok_or("association term overflow")?;
        Ok(())
    }
    fn transition(
        &mut self,
        charter: &AssociationCharter,
        members: &mut BTreeSet<PersonId>,
        actor: PersonId,
        action: CharterAction,
        tick: u64,
        registered: bool,
    ) -> Result<()> {
        use CharterAction::*;
        let member = members.contains(&actor);
        let serving = self.term_end > tick;
        let authority = OfficeAuthority {
            holder: self.holder,
            deputy: self.deputy,
        };
        match action {
            Found if !registered => {
                members.insert(actor);
            }
            Join if registered && !members.is_empty() && !member && self.admissions_open => {
                members.insert(actor);
            }
            Leave if member => {
                members.remove(&actor);
                self.ballots.clear();
                if self.holder == Some(actor) {
                    self.vacate();
                }
                if self.deputy == Some(actor) {
                    self.deputy = None;
                }
            }
            Appoint(to)
                if charter.selection == Selection::Appointment
                    && !serving
                    && members.first() == Some(&actor)
                    && members.contains(&to) =>
            {
                self.select(to, tick, charter.term_days)?
            }
            Vote(to)
                if charter.selection == Selection::Majority
                    && !serving
                    && member
                    && members.contains(&to)
                    && self.ballots.get(&actor) != Some(&to) =>
            {
                self.ballots.insert(actor, to);
                if self.ballots.values().filter(|v| **v == to).count() > members.len() / 2 {
                    self.select(to, tick, charter.term_days)?;
                }
            }
            Delegate(to)
                if serving && authority.can_delegate(actor, to) && members.contains(&to) =>
            {
                self.deputy = Some(to)
            }
            Revoke if serving && authority.can_revoke(actor) => self.deputy = None,
            SetAdmissions(open)
                if serving && authority.can_exercise(actor) && open != self.admissions_open =>
            {
                self.admissions_open = open
            }
            _ => return Err("unavailable organization action or missing office authority".into()),
        }
        Ok(())
    }
}

impl Scenario {
    pub(crate) fn validate_charters(&self) -> Result<()> {
        let mut ids: BTreeSet<_> = self.organizations.iter().map(|org| org.id).collect();
        if let Some(coop) = &self.cooperative_charter {
            ids.insert(coop.organization.id);
        }
        for c in &self.charters {
            if c.organization.id.0 == 0
                || !ids.insert(c.organization.id)
                || c.organization.name.trim().is_empty()
                || c.position.trim().is_empty()
                || c.organization
                    .appearance
                    .as_ref()
                    .is_some_and(|a| !a.valid())
                || c.eligible.is_empty()
                || !self.locations.iter().any(|l| l.id == c.location)
                || !c
                    .eligible
                    .iter()
                    .all(|id| self.people.iter().any(|p| p.id == *id))
                || !(1..=MAX_DAYS).contains(&c.term_days)
                || !(1..=MAX_DAYS).contains(&c.activation_day)
            {
                return Err("invalid association charter or reserved identity".into());
            }
        }
        Ok(())
    }
}

#[derive(Serialize, Debug, Clone)]
pub struct AssociationView {
    pub organization: OrgId,
    pub phase: CooperativePhase,
    pub position: String,
    pub selection: Selection,
    pub holder: Option<PersonId>,
    pub delegate: Option<PersonId>,
    pub admissions_open: bool,
    pub term_end: Option<u64>,
}

impl World {
    fn registry_members(&self, id: OrgId) -> BTreeSet<PersonId> {
        self.people
            .values()
            .filter(|p| p.memberships.contains(&id))
            .map(|p| p.id)
            .collect()
    }
    pub(crate) fn association_views(&self) -> Vec<AssociationView> {
        self.scenario
            .charters
            .iter()
            .map(|c| {
                let id = c.organization.id;
                let registered = self.registry.get(&id);
                let entry = registered.cloned().unwrap_or_default();
                let serving = entry.term_end > self.tick;
                AssociationView {
                    organization: id,
                    phase: CooperativePhase::from_register(
                        registered.is_some(),
                        self.registry_members(id).len(),
                    ),
                    position: c.position.clone(),
                    selection: c.selection,
                    holder: entry.holder.filter(|_| serving),
                    delegate: entry.deputy.filter(|_| serving),
                    admissions_open: entry.admissions_open,
                    term_end: serving.then_some(entry.term_end),
                }
            })
            .collect()
    }

    pub(crate) fn association_action(
        &mut self,
        id: OrgId,
        actor: &Person,
        action: CharterAction,
    ) -> Result<()> {
        let mut members = self.registry_members(id);
        let charter = self
            .scenario
            .charters
            .iter()
            .find(|c| c.organization.id == id)
            .ok_or("unknown association")?;
        if actor.location != charter.location || !charter.eligible.contains(&actor.id) {
            return Err("actor ineligible or outside registry location".into());
        }
        let registered = self.registry.contains_key(&id);
        self.registry.entry(id).or_default().transition(
            charter,
            &mut members,
            actor.id,
            action,
            self.tick,
            registered,
        )?;
        if action == CharterAction::Found {
            self.organizations.insert(id, charter.organization.clone());
            for l in self.locations.values_mut() {
                l.support.factions.insert(id, 0);
            }
        }
        let p = self
            .people
            .get_mut(&actor.id)
            .ok_or("missing registry actor")?;
        match action {
            CharterAction::Found | CharterAction::Join => {
                p.memberships.insert(id);
            }
            CharterAction::Leave => {
                p.memberships.remove(&id);
            }
            _ => {}
        }
        Ok(())
    }
    pub(crate) fn association_day(&mut self) -> Result<()> {
        for index in 0..self.scenario.charters.len() {
            let c = &self.scenario.charters[index];
            if self.tick < c.activation_day {
                continue;
            }
            let id = c.organization.id;
            let members = self.registry_members(id);
            let available = |id: &PersonId| {
                self.player_character != Some(*id)
                    && self.people[id].active
                    && self.people[id].location == c.location
            };
            let newcomer = c
                .eligible
                .iter()
                .copied()
                .find(|p| available(p) && !members.contains(p));
            let command = match self.registry.get(&id) {
                None => newcomer.map(|p| (p, CharterAction::Found)),
                Some(_) if members.is_empty() => None,
                Some(e) if e.term_end <= self.tick => {
                    let next = members
                        .iter()
                        .copied()
                        .filter(available)
                        .find(|p| Some(*p) != e.holder)
                        .or_else(|| members.iter().copied().find(available));
                    next.and_then(|candidate| match c.selection {
                        Selection::Appointment => members
                            .first()
                            .filter(|p| available(p))
                            .map(|p| (*p, CharterAction::Appoint(candidate))),
                        Selection::Majority => members
                            .iter()
                            .find(|p| available(p) && e.ballots.get(*p) != Some(&candidate))
                            .map(|p| (*p, CharterAction::Vote(candidate))),
                    })
                }
                Some(e) if e.admissions_open => newcomer.map(|p| (p, CharterAction::Join)),
                _ => None,
            };
            if let Some((actor, action)) = command {
                self.apply(
                    Envelope {
                        id: self.next_command,
                        actor,
                        command: Command::Association {
                            organization: id,
                            action,
                        },
                    },
                    Origin::Autonomous,
                )?;
            }
        }
        Ok(())
    }

    pub(crate) fn validate_registry(&self) -> Result<()> {
        if self.scenario.charters.is_empty() {
            return if self.registry.is_empty() {
                Ok(())
            } else {
                Err("association state without charters".into())
            };
        }
        let mut registry: BTreeMap<OrgId, RegistryEntry> = BTreeMap::new();
        let mut members: BTreeMap<OrgId, BTreeSet<PersonId>> = BTreeMap::new();
        let mut events = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::AssociationChanged { .. }));
        for input in &self.accepted {
            let Command::Association {
                organization: id,
                action,
            } = input.envelope.command
            else {
                continue;
            };
            let actor = input.envelope.actor;
            let c = self
                .scenario
                .charters
                .iter()
                .find(|c| c.organization.id == id)
                .ok_or("missing charter in history")?;
            if !c.eligible.contains(&actor)
                || events.next().is_none_or(|e| {
                    e.tick != input.tick
                        || e.organizations != [id]
                        || e.participants != action.participants(actor)
                        || !e.institutions.is_empty()
                        || !e.causes.is_empty()
                        || e.kind != (EventKind::AssociationChanged { action })
                        || e.location != c.location
                        || e.audience != Audience::Public
                })
            {
                return Err("invalid association history".into());
            }
            let exists = registry.contains_key(&id);
            registry.entry(id).or_default().transition(
                c,
                members.entry(id).or_default(),
                actor,
                action,
                input.tick,
                exists,
            )?;
        }
        if events.next().is_some()
            || self.registry != registry
            || self.scenario.charters.iter().any(|c| {
                let id = c.organization.id;
                self.organizations.contains_key(&id) != registry.contains_key(&id)
                    || self.registry_members(id) != members.remove(&id).unwrap_or_default()
            })
        {
            return Err("association state disagrees with command journal".into());
        }
        Ok(())
    }
}
