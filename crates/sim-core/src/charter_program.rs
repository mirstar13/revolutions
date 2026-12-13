//! Optional charter powers for proposal, assignment and delivery of a local stock inspection.
use super::charter::*;
use crate::*;
use std::collections::BTreeSet;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RegistryProgram {
    pub version: u8,
    pub branch_name: String,
    pub branch_limit: u8,
    pub founding_quorum: u8,
    pub capacity: u8,
    pub offices: Vec<ProgramOffice>,
    pub objective: StockInspection,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Responsibility {
    CommissionInspection,
    CertifyInspection,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ProgramOffice {
    pub id: OfficeId,
    pub name: String,
    pub selection: Selection,
    pub responsibility: Responsibility,
    pub term_days: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct StockInspection {
    pub institution: InstitutionId,
    pub minimum_stock: u64,
    pub visits: u8,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum OfficeAction {
    Appoint(PersonId),
    Vote(PersonId),
    Delegate(PersonId),
    Revoke,
    Commission(PersonId),
    Certify,
}

impl OfficeAction {
    pub(crate) fn target(self) -> Option<PersonId> {
        match self {
            Self::Appoint(p) | Self::Vote(p) | Self::Delegate(p) | Self::Commission(p) => Some(p),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct OfficeTerm {
    pub holder: Option<PersonId>,
    pub deputy: Option<PersonId>,
    pub term_end: u64,
    ballots: BTreeMap<PersonId, PersonId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct InspectionRecord {
    pub worker: PersonId,
    pub visits: u8,
    pub last_day: Option<u64>,
    pub stock: Option<u64>,
    pub certified: bool,
}

impl RegistryProgram {
    pub(crate) fn validate(&self, scenario: &Scenario, charter: &AssociationCharter) -> Result<()> {
        let local = scenario.institutions.iter().any(|i| {
            i.id == self.objective.institution
                && i.location == charter.location
                && !i.kind.stores_water()
        });
        let positions: BTreeSet<_> = self.offices.iter().map(|p| p.id).collect();
        if self.version != 1
            || self.branch_name.trim().is_empty()
            || self.branch_name.len() > 36
            || self.branch_name.chars().any(char::is_control)
            || !(1..=16).contains(&self.branch_limit)
            || self.founding_quorum == 0
            || self.founding_quorum > self.capacity
            || usize::from(self.capacity) > charter.eligible.len()
            || !local
            || !(1..=30).contains(&self.objective.visits)
            || self.offices.len() != positions.len()
            || !self
                .offices
                .iter()
                .any(|p| p.responsibility == Responsibility::CommissionInspection)
            || !self
                .offices
                .iter()
                .any(|p| p.responsibility == Responsibility::CertifyInspection)
            || self.offices.iter().any(|p| {
                p.id.0 == 0 || p.name.trim().is_empty() || !(1..=MAX_DAYS).contains(&p.term_days)
            })
        {
            return Err("invalid association program, objective or office".into());
        }
        Ok(())
    }

    pub(crate) fn definition(&self, id: OfficeId) -> Result<&ProgramOffice> {
        self.offices
            .iter()
            .find(|p| p.id == id)
            .ok_or("unknown program office".into())
    }
}

impl OfficeTerm {
    fn select(&mut self, candidate: PersonId, tick: u64, days: u64) -> Result<()> {
        *self = Self {
            holder: Some(candidate),
            term_end: tick.checked_add(days).ok_or("office term overflow")?,
            ..Default::default()
        };
        Ok(())
    }

    pub(crate) fn cleanup(&mut self, actor: PersonId) {
        if self.holder == Some(actor) {
            *self = Self::default();
        }
        if self.deputy == Some(actor) {
            self.deputy = None;
        }
        self.ballots.clear();
    }

    pub(crate) fn available_voter(&self, actor: PersonId, candidate: PersonId) -> bool {
        self.ballots.get(&actor) != Some(&candidate)
    }

    pub(crate) fn exercise(
        &mut self,
        office: &ProgramOffice,
        members: &BTreeSet<PersonId>,
        actor: PersonId,
        action: OfficeAction,
        tick: u64,
    ) -> Result<()> {
        use OfficeAction::*;
        let current = self.term_end > tick;
        let auth = OfficeAuthority {
            holder: self.holder,
            deputy: self.deputy,
        };
        if !members.contains(&actor) || action.target().is_some_and(|p| !members.contains(&p)) {
            return Err("program office requires current members".into());
        }
        match action {
            Appoint(p)
                if !current
                    && members.first() == Some(&actor)
                    && office.selection == Selection::Appointment =>
            {
                self.select(p, tick, office.term_days)?
            }
            Vote(p)
                if !current
                    && office.selection == Selection::Majority
                    && self.ballots.get(&actor) != Some(&p) =>
            {
                self.ballots.insert(actor, p);
                if self.ballots.values().filter(|v| **v == p).count() > members.len() / 2 {
                    self.select(p, tick, office.term_days)?;
                }
            }
            Delegate(p) if current && auth.can_delegate(actor, p) => self.deputy = Some(p),
            Revoke if current && auth.can_revoke(actor) => self.deputy = None,
            Commission(_)
                if current
                    && auth.can_exercise(actor)
                    && office.responsibility == Responsibility::CommissionInspection => {}
            Certify
                if current
                    && auth.can_exercise(actor)
                    && office.responsibility == Responsibility::CertifyInspection => {}
            _ => return Err("program office action outside authority or term".into()),
        }
        Ok(())
    }
}

impl RegistryEntry {
    pub(crate) fn program_action(
        &mut self,
        program: &RegistryProgram,
        members: &BTreeSet<PersonId>,
        actor: PersonId,
        office: OfficeId,
        action: OfficeAction,
        tick: u64,
    ) -> Result<()> {
        self.offices.entry(office).or_default().exercise(
            program.definition(office)?,
            members,
            actor,
            action,
            tick,
        )?;
        match action {
            OfficeAction::Commission(worker) => {
                if self.inspection.is_some() {
                    return Err("inspection already commissioned".into());
                }
                self.inspection = Some(InspectionRecord {
                    worker,
                    visits: 0,
                    last_day: None,
                    stock: None,
                    certified: false,
                });
            }
            OfficeAction::Certify => {
                let task = self
                    .inspection
                    .as_mut()
                    .filter(|t| !t.certified && t.visits == program.objective.visits)
                    .ok_or("inspection incomplete")?;
                task.certified = true;
            }
            _ => {}
        }
        Ok(())
    }

    pub(crate) fn record_inspection(
        &mut self,
        program: &RegistryProgram,
        actor: PersonId,
        stock: u64,
        tick: u64,
    ) -> Result<()> {
        let task = self
            .inspection
            .as_mut()
            .filter(|t| {
                t.worker == actor && t.last_day != Some(tick) && t.visits < program.objective.visits
            })
            .ok_or("no available inspection visit")?;
        task.visits += 1;
        task.last_day = Some(tick);
        task.stock = Some(stock);
        Ok(())
    }
}

impl AssociationCharter {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|e| format!("association charter: {e}"))
    }

    pub(crate) fn organization_for(&self, id: OrgId) -> Result<Organization> {
        if id == self.organization.id {
            return Ok(self.organization.clone());
        }
        let p = self
            .program
            .as_ref()
            .ok_or("runtime organization has no template")?;
        Ok(Organization {
            id,
            name: format!("{} {}", p.branch_name, id.0),
            appearance: self.organization.appearance.clone(),
        })
    }
}

impl Scenario {
    fn next_branch(&self, registry: &BTreeMap<OrgId, RegistryEntry>) -> Result<OrgId> {
        self.organizations
            .iter()
            .map(|o| o.id)
            .chain(self.charters.iter().map(|c| c.organization.id))
            .chain(self.cooperative_charter.iter().map(|c| c.organization.id))
            .chain(registry.keys().copied())
            .max()
            .and_then(|id| id.0.checked_add(1))
            .map(OrgId)
            .ok_or("organization ID exhausted".into())
    }
    pub(crate) fn check_branch(
        &self,
        registry: &BTreeMap<OrgId, RegistryEntry>,
        id: OrgId,
        template: OrgId,
        actor: PersonId,
        parent_members: &BTreeSet<PersonId>,
    ) -> Result<()> {
        let c = self
            .charters
            .iter()
            .find(|c| c.organization.id == template)
            .ok_or("unknown founding template")?;
        let p = c
            .program
            .as_ref()
            .ok_or("template does not license chapters")?;
        if self.next_branch(registry)? != id
            || !parent_members.contains(&actor)
            || parent_members.len() < usize::from(p.founding_quorum)
            || registry
                .values()
                .filter(|e| e.template == Some(template))
                .count()
                >= usize::from(p.branch_limit)
        {
            return Err("unavailable chapter founding, quorum or identity".into());
        }
        Ok(())
    }
}

impl World {
    pub(crate) fn registry_charter(&self, id: OrgId) -> Option<&AssociationCharter> {
        let source = self
            .registry
            .get(&id)
            .and_then(|e| e.template)
            .unwrap_or(id);
        self.scenario
            .charters
            .iter()
            .find(|c| c.organization.id == source)
    }

    pub(crate) fn association_ids(&self) -> Vec<OrgId> {
        self.scenario
            .charters
            .iter()
            .map(|c| c.organization.id)
            .chain(
                self.registry
                    .iter()
                    .filter(|(_, e)| e.template.is_some())
                    .map(|(&id, _)| id),
            )
            .collect()
    }

    /// The caller can propose the next ID, but submission validates it against all reserved and archived IDs.
    pub fn next_organization_id(&self) -> Result<OrgId> {
        self.scenario.next_branch(&self.registry)
    }

    pub(crate) fn program_intent(
        &self,
        id: OrgId,
        c: &AssociationCharter,
        members: &BTreeSet<PersonId>,
    ) -> Option<(OrgId, PersonId, CharterAction)> {
        let p = c.program.as_ref()?;
        let state = self.registry.get(&id)?;
        let available = |id: &PersonId| {
            self.player_character != Some(*id)
                && self.people[id].active
                && self.people[id].location == c.location
        };
        let worker = members.iter().copied().filter(available).max_by_key(|id| {
            let skill = self.baseline_profile(*id).map_or(0, |p| p.fabrication);
            let employed = self.people[id].employment == Some(p.objective.institution);
            (skill, employed, std::cmp::Reverse(*id))
        })?;
        let stock = self.institutions[&p.objective.institution].stock;
        for office in &p.offices {
            let term = state.offices.get(&office.id).cloned().unwrap_or_default();
            if term.term_end <= self.tick {
                let candidate = members
                    .iter()
                    .copied()
                    .filter(available)
                    .max_by_key(|person| {
                        let holds_other = state.holder == Some(*person)
                            || state.offices.iter().any(|(i, t)| {
                                *i != office.id
                                    && t.holder == Some(*person)
                                    && t.term_end > self.tick
                            });
                        (
                            !holds_other,
                            Some(*person) != term.holder,
                            std::cmp::Reverse(*person),
                        )
                    })?;
                let choice = match office.selection {
                    Selection::Appointment => members
                        .first()
                        .copied()
                        .filter(available)
                        .map(|p| (p, OfficeAction::Appoint(candidate))),
                    Selection::Majority => members
                        .iter()
                        .copied()
                        .find(|p| available(p) && term.available_voter(*p, candidate))
                        .map(|p| (p, OfficeAction::Vote(candidate))),
                };
                if let Some((actor, action)) = choice {
                    return Some((
                        id,
                        actor,
                        CharterAction::Office {
                            office: office.id,
                            action,
                        },
                    ));
                }
            } else if let Some(officer) = term
                .deputy
                .filter(available)
                .or_else(|| term.holder.filter(available))
            {
                let action = match (&state.inspection, office.responsibility) {
                    (None, Responsibility::CommissionInspection)
                        if stock >= p.objective.minimum_stock =>
                    {
                        Some(OfficeAction::Commission(worker))
                    }
                    (Some(t), Responsibility::CertifyInspection)
                        if t.visits == p.objective.visits && !t.certified =>
                    {
                        Some(OfficeAction::Certify)
                    }
                    _ => None,
                };
                if let Some(action) = action {
                    return Some((
                        id,
                        officer,
                        CharterAction::Office {
                            office: office.id,
                            action,
                        },
                    ));
                }
            }
        }
        if let Some(t) = &state.inspection
            && t.visits < p.objective.visits
            && t.last_day != Some(self.tick)
            && available(&t.worker)
        {
            return Some((id, t.worker, CharterAction::Inspect { stock }));
        }
        if id == c.organization.id
            && state.inspection.as_ref().is_some_and(|t| t.certified)
            && let Ok(next) = self.next_organization_id()
            && self
                .scenario
                .check_branch(&self.registry, next, id, worker, members)
                .is_ok()
        {
            return Some((next, worker, CharterAction::Constitute { template: id }));
        }
        None
    }
}
