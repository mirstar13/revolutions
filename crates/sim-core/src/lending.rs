//! A charter-defined office with term limits and a single delegable lending power.
use crate::*;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct LendingCharter {
    pub version: u32,
    pub office: OfficeId,
    pub organization: OrgId,
    pub location: LocationId,
    pub cabinet: ContainerId,
    pub station: YardPoint,
    pub deputy_station: YardPoint,
    pub contact: StationContact,
    pub term_days: u64,
    pub first_auto_day: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum LendingAction {
    Volunteer,
    Delegate { to: PersonId },
    RevokeDelegate,
    SetPublic { open: bool },
}

impl LendingAction {
    fn qualification(self, actor: PersonId) -> Option<PersonId> {
        match self {
            Self::Volunteer => Some(actor),
            Self::Delegate { to } => Some(to),
            _ => None,
        }
    }
}

#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct LendingState {
    term: Option<LendingTerm>,
    last_holder: Option<PersonId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct LendingTerm {
    holder: PersonId,
    ends: u64,
    deputy: Option<PersonId>,
    public_lending: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct LendingView {
    pub office: OfficeId,
    pub organization: OrgId,
    pub station: YardPoint,
    pub deputy_station: YardPoint,
    pub use_cm: i64,
    pub holder_name: Option<String>,
    pub deputy_name: Option<String>,
    pub ends: Option<u64>,
    pub public_lending: bool,
    pub office_action: Option<LendingAction>,
    pub deputy_action: Option<LendingAction>,
    pub candidate_name: Option<String>,
}

impl LendingCharter {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("lending charter: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let quarter = scenario
            .quarter
            .as_ref()
            .ok_or("lending charter needs a quarter")?;
        let inventory = scenario
            .inventory
            .as_ref()
            .ok_or("lending charter needs an inventory")?;
        if self.version != 1
            || self.office.0 == 0
            || self.location != quarter.location
            || !scenario
                .organizations
                .iter()
                .any(|org| org.id == self.organization)
            || !inventory.containers.iter().any(|container| {
                container.id == self.cabinet
                    && container.location == self.location
                    && container.access == ContainerAccess::QuarterResidents
            })
            || !self.contact.valid()
            || ![self.station, self.deputy_station]
                .into_iter()
                .all(crate::quarter::inside_quarter)
            || self
                .station
                .near(self.deputy_station, self.contact.radius() * 2)
            || !(1..=MAX_DAYS).contains(&self.term_days)
            || !(1..=MAX_DAYS).contains(&self.first_auto_day)
        {
            return Err("invalid quarter lending charter".into());
        }
        Ok(())
    }

    fn target(&self, action: LendingAction) -> YardPoint {
        match action {
            LendingAction::Delegate { .. } | LendingAction::RevokeDelegate => self.deputy_station,
            _ => self.station,
        }
    }

    fn allows_autonomous(
        &self,
        tick: u64,
        actor: PersonId,
        controlled: Option<PersonId>,
        action: LendingAction,
    ) -> bool {
        tick >= self.first_auto_day
            && controlled != Some(actor)
            && action == LendingAction::Volunteer
    }
}

impl Scenario {
    pub fn with_lending_charter(mut self, charter: LendingCharter) -> Result<Self> {
        if self.lending_charter.is_some() {
            return Err("lending charter already configured".into());
        }
        self.lending_charter = Some(charter);
        self.validate()?;
        Ok(self)
    }
}

impl LendingState {
    pub(crate) fn counterpart(
        &self,
        action: LendingAction,
        record_revocation: bool,
    ) -> Option<PersonId> {
        match action {
            LendingAction::Delegate { to } => Some(to),
            LendingAction::RevokeDelegate if record_revocation => {
                self.term.as_ref().and_then(|term| term.deputy)
            }
            _ => None,
        }
    }

    fn apply(
        &mut self,
        charter: &LendingCharter,
        tick: u64,
        actor: PersonId,
        action: LendingAction,
    ) -> Result<()> {
        if action == LendingAction::Volunteer {
            if self.term.is_some() {
                return Err("the lending office is already held".into());
            }
            self.last_holder = Some(actor);
            self.term = Some(LendingTerm {
                holder: actor,
                ends: tick
                    .checked_add(charter.term_days)
                    .ok_or("lending term overflow")?,
                deputy: None,
                public_lending: false,
            });
            return Ok(());
        }
        let term = self
            .term
            .as_mut()
            .filter(|term| tick < term.ends)
            .ok_or("no active lending term")?;
        let authority = crate::charter::OfficeAuthority {
            holder: Some(term.holder),
            deputy: term.deputy,
        };
        match action {
            LendingAction::Delegate { to } if authority.can_delegate(actor, to) => {
                term.deputy = Some(to)
            }
            LendingAction::RevokeDelegate if authority.can_revoke(actor) => term.deputy = None,
            LendingAction::SetPublic { open }
                if authority.can_exercise(actor) && term.public_lending != open =>
            {
                term.public_lending = open
            }
            _ => return Err("lending action outside the current office authority".into()),
        }
        Ok(())
    }

    fn expire(&mut self, holder: PersonId, tick: u64) -> Result<()> {
        if !self
            .term
            .as_ref()
            .is_some_and(|term| term.holder == holder && term.ends == tick)
        {
            return Err("invalid lending term expiry".into());
        }
        self.term = None;
        Ok(())
    }

    pub(crate) fn opens_at(&self, tick: u64) -> bool {
        self.term
            .as_ref()
            .is_some_and(|term| tick < term.ends && term.public_lending)
    }

    pub(crate) fn term_is_current(&self, tick: u64) -> bool {
        self.term.as_ref().is_none_or(|term| tick < term.ends)
    }
}

impl World {
    pub(crate) fn lending_plan(&self, office: OfficeId) -> Result<&LendingCharter> {
        self.scenario
            .lending_charter
            .as_ref()
            .filter(|charter| charter.office == office)
            .ok_or("lending office unavailable".into())
    }

    fn lending_residents(&self) -> impl Iterator<Item = PersonId> {
        self.scenario
            .quarter
            .iter()
            .flat_map(|quarter| quarter.homes.iter().map(|home| home.resident))
    }

    fn lending_qualification(&self, person: PersonId) -> Option<EventId> {
        (self.lending_residents().any(|resident| resident == person)
            && self.people.get(&person).is_some_and(|person| person.active))
        .then(|| self.quarter_work(person))
        .flatten()
    }

    pub(crate) fn validate_lending_input(
        &self,
        input: &Accepted,
        controlled: Option<PersonId>,
    ) -> Result<()> {
        let Command::LendingOffice { office, action, .. } = input.envelope.command else {
            return Err("invalid lending input".into());
        };
        let charter = self.lending_plan(office)?;
        if input.origin == Origin::Autonomous
            && !charter.allows_autonomous(input.tick, input.envelope.actor, controlled, action)
        {
            return Err("invalid autonomous lending appointment".into());
        }
        Ok(())
    }

    pub(crate) fn lending_action(
        &mut self,
        charter: &LendingCharter,
        actor: PersonId,
        action: LendingAction,
        at: YardPoint,
        origin: Origin,
    ) -> Result<Vec<EventId>> {
        if self
            .yard
            .as_ref()
            .is_some_and(|yard| yard.health(actor) == 0)
            || (origin == Origin::Autonomous
                && !charter.allows_autonomous(self.tick, actor, self.player_character, action))
        {
            return Err("actor unavailable for this lending action".into());
        }
        at.require_contact(charter.target(action), charter.contact.radius())?;
        let proof = action
            .qualification(actor)
            .map(|person| {
                self.lending_qualification(person)
                    .ok_or("a quarter resident must contribute workshop work before taking office")
            })
            .transpose()?;
        self.lending_office
            .as_mut()
            .ok_or("lending office unavailable")?
            .apply(charter, self.tick, actor, action)?;
        Ok(proof.into_iter().collect())
    }

    pub(crate) fn lending_day(&mut self) -> Result<()> {
        let Some(charter) = self.scenario.lending_charter.clone() else {
            return Ok(());
        };
        let state = self
            .lending_office
            .as_mut()
            .ok_or("lending office unavailable")?;
        if let Some(term) = &state.term
            && term.ends == self.tick
        {
            let holder = term.holder;
            state.expire(holder, self.tick)?;
            self.emit(
                EventKind::LendingTermExpired {
                    office: charter.office,
                    holder,
                },
                vec![holder],
                charter.location,
                vec![],
                vec![charter.organization],
                vec![],
                Audience::Public,
            )?;
            // Leave the remainder of this day open for resident volunteers.
            return Ok(());
        }
        let state = self
            .lending_office
            .as_ref()
            .ok_or("lending office unavailable")?;
        if self.tick < charter.first_auto_day || state.term.is_some() {
            return Ok(());
        }
        let last = state.last_holder;
        let candidate = self
            .lending_residents()
            .filter(|person| {
                self.player_character != Some(*person)
                    && self
                        .yard
                        .as_ref()
                        .is_none_or(|yard| yard.health(*person) > 0)
                    && self.lending_qualification(*person).is_some()
            })
            .min_by_key(|person| (last.is_some_and(|previous| *person <= previous), *person));
        if let Some(actor) = candidate {
            self.apply(
                Envelope {
                    id: self.next_command,
                    actor,
                    command: Command::LendingOffice {
                        office: charter.office,
                        action: LendingAction::Volunteer,
                        at: charter.station,
                    },
                },
                Origin::Autonomous,
            )?;
        }
        Ok(())
    }

    pub(crate) fn validate_lending_event(
        &self,
        state: &mut Option<LendingState>,
        input: Option<&Accepted>,
        event: &Event,
    ) -> Result<()> {
        let (office, actor) = match event.kind {
            EventKind::LendingOfficeChanged { office, .. } => (
                office,
                input.ok_or("unrecorded lending command")?.envelope.actor,
            ),
            EventKind::LendingTermExpired { office, holder } => (office, holder),
            _ => return Err("invalid lending event".into()),
        };
        let charter = self.lending_plan(office)?;
        let state = state.as_mut().ok_or("lending history without a charter")?;
        if event.location != charter.location
            || event.organizations != [charter.organization]
            || !event.institutions.is_empty()
            || event.audience != Audience::Public
        {
            return Err("invalid lending event scope".into());
        }
        match event.kind {
            EventKind::LendingOfficeChanged { action, .. } => {
                let input = input.ok_or("unrecorded lending command")?;
                let Command::LendingOffice {
                    office: requested,
                    action: request,
                    at,
                } = input.envelope.command
                else {
                    return Err("invalid lending input".into());
                };
                let mut participants = vec![actor];
                participants.extend(
                    state.counterpart(
                        action,
                        self.scenario
                            .social_profiles
                            .as_ref()
                            .is_some_and(|s| s.version >= 2),
                    ),
                );
                if requested != office
                    || request != action
                    || input.tick != event.tick
                    || participants != event.participants
                {
                    return Err("lending event disagrees with command".into());
                }
                at.require_contact(charter.target(action), charter.contact.radius())?;
                match (action.qualification(actor), event.causes.as_slice()) {
                    (Some(resident), [work])
                        if self.lending_residents().any(|person| person == resident)
                            && self.quarter_work_event(
                                &self.events[work.0 as usize - 1],
                                resident,
                            ) => {}
                    (None, []) => {}
                    _ => return Err("invalid lending qualification evidence".into()),
                }
                state.apply(charter, event.tick, actor, action)
            }
            EventKind::LendingTermExpired { .. }
                if event.participants == [actor] && event.causes.is_empty() =>
            {
                state.expire(actor, event.tick)
            }
            _ => Err("invalid lending expiry record".into()),
        }
    }

    pub(crate) fn lending_view(&self, actor: Option<PersonId>) -> Option<LendingView> {
        let charter = self.scenario.lending_charter.as_ref()?;
        let state = self.lending_office.as_ref()?;
        let term = state.term.as_ref();
        let available =
            actor.filter(|id| self.yard.as_ref().is_none_or(|yard| yard.health(*id) > 0));
        let office_action = available.and_then(|id| match term {
            Some(term) if term.holder == id || term.deputy == Some(id) => {
                Some(LendingAction::SetPublic {
                    open: !term.public_lending,
                })
            }
            None if self.lending_qualification(id).is_some() => Some(LendingAction::Volunteer),
            _ => None,
        });
        let deputy_action = term
            .filter(|term| available == Some(term.holder))
            .and_then(|term| {
                if term.deputy.is_some() {
                    Some(LendingAction::RevokeDelegate)
                } else {
                    let eligible =
                        |id| id != term.holder && self.lending_qualification(id).is_some();
                    let former_deputy =
                        self.most_recent_peer(term.holder, MemoryKind::AppointedDeputy, eligible);
                    former_deputy
                        .or_else(|| {
                            self.lending_residents()
                                .filter(|id| eligible(*id))
                                // V5 settles yesterday's attendance. Prefer residents on duty
                                // today, leaving the charter's eligibility rules untouched.
                                .min_by_key(|&id| {
                                    (
                                        self.routines.is_some()
                                            && self.scheduled_home(id).is_some(),
                                        id,
                                    )
                                })
                        })
                        .map(|to| LendingAction::Delegate { to })
                }
            });
        Some(LendingView {
            office: charter.office,
            organization: charter.organization,
            station: charter.station,
            deputy_station: charter.deputy_station,
            use_cm: charter.contact.radius(),
            holder_name: term.map(|term| self.people[&term.holder].name.clone()),
            deputy_name: term
                .and_then(|term| term.deputy)
                .map(|id| self.people[&id].name.clone()),
            ends: term.map(|term| term.ends),
            public_lending: state.opens_at(self.tick),
            office_action,
            deputy_action,
            candidate_name: match deputy_action {
                Some(LendingAction::Delegate { to }) => Some(self.people[&to].name.clone()),
                _ => None,
            },
        })
    }
}
