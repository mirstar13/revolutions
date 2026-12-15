//! Registry-driven associations. An authored ID is reserved for its entire history.
use crate::charter_program::OfficeTerm;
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
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub program: Option<RegistryProgram>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CharterAction {
    Found,
    Constitute {
        template: OrgId,
    },
    Office {
        office: OfficeId,
        action: OfficeAction,
    },
    Inspect {
        stock: u64,
    },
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
            Self::Office { action, .. } if action.target().is_some_and(|p| p != actor) => {
                vec![actor, action.target().unwrap_or(actor)]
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
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) template: Option<OrgId>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub(crate) offices: BTreeMap<OfficeId, OfficeTerm>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) inspection: Option<InspectionRecord>,
}

impl Default for RegistryEntry {
    fn default() -> Self {
        Self {
            holder: None,
            deputy: None,
            term_end: 0,
            admissions_open: true,
            ballots: BTreeMap::new(),
            template: None,
            offices: BTreeMap::new(),
            inspection: None,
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
            Constitute { template }
                if !registered
                    && charter.program.is_some()
                    && template == charter.organization.id =>
            {
                self.template = Some(template);
                members.insert(actor);
            }
            Office { office, action } => self.program_action(
                charter.program.as_ref().ok_or("no office program")?,
                members,
                actor,
                office,
                action,
                tick,
            )?,
            Inspect { stock } if member => self.record_inspection(
                charter.program.as_ref().ok_or("no inspection program")?,
                actor,
                stock,
                tick,
            )?,
            Found if !registered => {
                members.insert(actor);
            }
            Join if registered
                && !members.is_empty()
                && !member
                && self.admissions_open
                && charter
                    .program
                    .as_ref()
                    .is_none_or(|p| members.len() < usize::from(p.capacity)) =>
            {
                members.insert(actor);
            }
            Leave if member => {
                members.remove(&actor);
                for position in self.offices.values_mut() {
                    position.cleanup(actor);
                }
                if self
                    .inspection
                    .as_ref()
                    .is_some_and(|t| t.worker == actor && !t.certified)
                {
                    self.inspection = None;
                }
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
            if let Some(program) = &c.program {
                program.validate(self, c)?;
            }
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
pub struct ProgramOfficeView {
    pub id: OfficeId,
    pub name: String,
    pub selection: Selection,
    pub responsibility: Responsibility,
    pub holder: Option<PersonId>,
    pub deputy: Option<PersonId>,
    pub term_end: Option<u64>,
}

#[derive(Serialize, Debug, Clone)]
pub struct AssociationView {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub template: Option<OrgId>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub offices: Vec<ProgramOfficeView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub objective: Option<crate::charter_program::StockInspection>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub inspection: Option<InspectionRecord>,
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
        self.association_ids()
            .into_iter()
            .filter_map(|id| {
                let c = self.registry_charter(id)?;
                let registered = self.registry.get(&id);
                let entry = registered.cloned().unwrap_or_default();
                let serving = entry.term_end > self.tick;
                Some(AssociationView {
                    template: entry.template,
                    objective: c.program.as_ref().map(|p| p.objective.clone()),
                    inspection: entry.inspection.clone(),
                    offices: c
                        .program
                        .iter()
                        .flat_map(|p| &p.offices)
                        .map(|p| {
                            let term = entry.offices.get(&p.id).filter(|t| t.term_end > self.tick);
                            ProgramOfficeView {
                                id: p.id,
                                name: p.name.clone(),
                                selection: p.selection,
                                responsibility: p.responsibility,
                                holder: term.and_then(|t| t.holder),
                                deputy: term.and_then(|t| t.deputy),
                                term_end: term.map(|t| t.term_end),
                            }
                        })
                        .collect(),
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
                })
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
        let source = if let CharterAction::Constitute { template } = action {
            self.scenario.check_branch(
                &self.registry,
                id,
                template,
                actor.id,
                &self.registry_members(template),
            )?;
            template
        } else {
            self.registry
                .get(&id)
                .and_then(|e| e.template)
                .unwrap_or(id)
        };
        let charter = self
            .scenario
            .charters
            .iter()
            .find(|c| c.organization.id == source)
            .ok_or("unknown association")?;
        if let Some(program) = &charter.program {
            let stock = self.institutions[&program.objective.institution].stock;
            match action {
                CharterAction::Office {
                    action: OfficeAction::Commission(_),
                    ..
                } if stock < program.objective.minimum_stock => {
                    return Err("insufficient stock for inspection".into());
                }
                CharterAction::Inspect { stock: sample } if sample != stock => {
                    return Err("inspection stock disagrees with ledger".into());
                }
                _ => {}
            }
        }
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
        if matches!(
            action,
            CharterAction::Found | CharterAction::Constitute { .. }
        ) {
            self.organizations.insert(id, charter.organization_for(id)?);
            for l in self.locations.values_mut() {
                l.support.factions.insert(id, 0);
            }
        }
        let p = self
            .people
            .get_mut(&actor.id)
            .ok_or("missing registry actor")?;
        match action {
            CharterAction::Found | CharterAction::Join | CharterAction::Constitute { .. } => {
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
        for id in self.association_ids() {
            let c = self
                .registry_charter(id)
                .ok_or("unknown registry template")?;
            if self.tick < c.activation_day {
                continue;
            }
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
                Some(e)
                    if e.admissions_open
                        && c.program
                            .as_ref()
                            .is_none_or(|p| members.len() < usize::from(p.capacity)) =>
                {
                    newcomer.map(|p| (p, CharterAction::Join))
                }
                _ => None,
            };
            let command = command
                .map(|(actor, action)| (id, actor, action))
                .or_else(|| self.program_intent(id, c, &members));
            if let Some((organization, actor, action)) = command {
                self.apply(
                    Envelope {
                        id: self.next_command,
                        actor,
                        command: Command::Association {
                            organization,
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
            let template = match action {
                CharterAction::Constitute { template } => {
                    let founders = members
                        .get(&template)
                        .ok_or("branch without parent membership")?;
                    self.scenario
                        .check_branch(&registry, id, template, actor, founders)?;
                    template
                }
                _ => registry.get(&id).and_then(|e| e.template).unwrap_or(id),
            };
            let c = self
                .scenario
                .charters
                .iter()
                .find(|c| c.organization.id == template)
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
            || self.association_ids().into_iter().any(|id| {
                self.organizations.contains_key(&id) != registry.contains_key(&id)
                    || self.registry_members(id) != members.remove(&id).unwrap_or_default()
            })
        {
            return Err("association state disagrees with command journal".into());
        }
        Ok(())
    }
}
