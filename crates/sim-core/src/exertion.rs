//! Authored activity contacts and private, per-character exertion history.
use crate::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ActivityContact {
    Work,
    Rest,
    Sprint { distance_cm: u16 },
    Landing { speed_cm_s: u16 },
    FirstAid,
    Recover { seconds: u8 },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExertionStations {
    pub location: LocationId,
    pub work: YardPoint,
    pub rest: YardPoint,
    pub contact: StationContact,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub condition: Option<ConditionPolicy>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ConditionPolicy {
    pub min: YardPoint,
    pub max: YardPoint,
    pub aid: YardPoint,
    pub severity: u8,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub receiver_shock: bool,
}

impl ConditionPolicy {
    fn contains(self, at: YardPoint) -> bool {
        (self.min.x..=self.max.x).contains(&at.x) && (self.min.z..=self.max.z).contains(&at.z)
    }
}

/// Values are percentages. Last change is anchored to a strategic day.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CharacterCondition {
    pub fatigue: u8,
    pub stress: u8,
    pub strain: u8,
    pub impairment: bool,
    #[serde(default, skip_serializing_if = "no_shock")]
    pub shock: u8,
    pub since: u64,
}

fn no_shock(value: &u8) -> bool {
    *value == 0
}

impl CharacterCondition {
    pub fn incapacitated(self) -> bool {
        self.shock >= 90
    }
    fn on_day(mut self, tick: u64) -> Self {
        let days = tick.saturating_sub(self.since).min(100) as u8;
        self.fatigue = self.fatigue.saturating_sub(days.saturating_mul(20));
        self.stress = self.stress.saturating_sub(days.saturating_mul(12));
        self.strain = self.strain.saturating_sub(days.saturating_mul(8));
        if days > 0 {
            self.shock = 0;
        }
        self.since = tick;
        self
    }

    pub fn mobility_percent(self) -> u8 {
        if self.incapacitated() {
            return 0;
        }
        100 - (self.fatigue / 2 + self.strain / 4 + if self.impairment { 15 } else { 0 }).min(65)
    }

    fn change(&mut self, policy: ConditionPolicy, action: ActivityContact) -> Result<()> {
        let old = *self;
        match action {
            ActivityContact::Work
                if self.fatigue < 70 && !self.impairment && !self.incapacitated() =>
            {
                self.fatigue = 72
            }
            ActivityContact::Rest => {
                self.shock = 0;
                self.fatigue = 0;
                self.stress /= 2;
            }
            ActivityContact::Sprint {
                distance_cm: 1200..=1400,
            } if !self.impairment && self.fatigue < 90 && !self.incapacitated() => {
                self.fatigue = self.fatigue.saturating_add(12 * policy.severity).min(100);
            }
            ActivityContact::Landing {
                speed_cm_s: 720..=3000,
            } => {
                self.strain = self.strain.saturating_add(20 * policy.severity).min(100);
                self.stress = self.stress.saturating_add(12 * policy.severity).min(100);
                self.impairment |= self.strain >= 60;
            }
            ActivityContact::Recover { seconds: 8 } => {
                self.shock = self.shock.saturating_sub(50);
                self.fatigue = self.fatigue.saturating_sub(4);
                self.stress = self.stress.saturating_sub(2);
            }
            ActivityContact::FirstAid => {
                self.shock = 0;
                self.impairment = false;
                self.strain /= 2;
            }
            _ => return Err("activity unavailable in current condition".into()),
        }
        if old == *self {
            return Err("condition already at limit".into());
        }
        Ok(())
    }
}

fn incident_effort(
    states: &mut BTreeMap<PersonId, CharacterCondition>,
    actor: PersonId,
    tick: u64,
    policy: ConditionPolicy,
    action: EncounterAction,
) {
    let mut current = states.get(&actor).copied().unwrap_or_default().on_day(tick);
    current.fatigue = current
        .fatigue
        .saturating_add(12 * policy.severity)
        .min(100);
    if matches!(action, EncounterAction::Repelled | EncounterAction::Overrun) {
        current.strain = current.strain.saturating_add(32).min(100);
        current.stress = current.stress.saturating_add(40).min(100);
    }
    if policy.receiver_shock && matches!(action, EncounterAction::Tag { .. }) {
        current.shock = current.shock.saturating_add(30 * policy.severity).min(100);
        current.stress = current.stress.saturating_add(5 * policy.severity).min(100);
    }
    states.insert(actor, current);
}

fn apply_incident_condition(
    states: &mut BTreeMap<PersonId, CharacterCondition>,
    actor: PersonId,
    tick: u64,
    policy: ConditionPolicy,
    def: &EncounterDefinition,
    action: EncounterAction,
) -> Result<()> {
    if let Some(rules) = def.signal {
        if rules.restore_receivers
            && matches!(action, EncounterAction::Begin | EncounterAction::BeginRelay)
        {
            let partner = rules
                .partner
                .filter(|_| action == EncounterAction::BeginRelay)
                .map(|p| p.person);
            for id in [Some(actor), Some(def.helper), partner]
                .into_iter()
                .flatten()
            {
                if let Some(state) = states.get_mut(&id) {
                    state.shock = 0;
                }
            }
        }
        if let EncounterAction::Tag {
            recipient, emitter, ..
        } = action
        {
            let sender = if recipient == actor {
                def.helper
            } else {
                rules
                    .partner
                    .filter(|p| p.emitter == emitter)
                    .map_or(actor, |p| p.person)
            };
            if states
                .get(&sender)
                .is_some_and(|s| s.on_day(tick).incapacitated())
            {
                return Err("receiver overload prevents emission".into());
            }
        }
    }
    if let Some(worker) = action.worker(actor, def.helper) {
        incident_effort(states, worker, tick, policy, action);
    }
    Ok(())
}

impl ExertionStations {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        if self.condition.is_some_and(|p| {
            !(1..=3).contains(&p.severity)
                || ![self.work, self.rest, p.aid]
                    .into_iter()
                    .all(|at| p.contains(at))
                || !scenario
                    .institutions
                    .iter()
                    .any(|i| i.id == scenario.clinic && i.location == self.location)
        }) || !self.contact.valid()
            || self.work.near(self.rest, self.contact.radius() * 2)
            || !scenario.locations.iter().any(|l| l.id == self.location)
        {
            return Err("invalid exertion stations".into());
        }
        Ok(())
    }

    fn apply(
        self,
        states: &mut BTreeMap<PersonId, CharacterCondition>,
        actor: PersonId,
        action: ActivityContact,
        at: YardPoint,
        tick: u64,
    ) -> Result<()> {
        let policy = self.condition.ok_or("condition unavailable")?;
        if !policy.contains(at) {
            return Err("outside activity site".into());
        }
        let target = match action {
            ActivityContact::Work => Some(self.work),
            ActivityContact::Rest => Some(self.rest),
            ActivityContact::FirstAid => Some(policy.aid),
            _ => None,
        };
        if let Some(target) = target {
            at.require_contact(target, self.contact.radius())?;
        }
        let mut current = states.get(&actor).copied().unwrap_or_default().on_day(tick);
        current.change(policy, action)?;
        states.insert(actor, current);
        Ok(())
    }

    fn check(&self, action: ActivityContact, at: YardPoint, winded: bool) -> Result<()> {
        if winded == (action == ActivityContact::Work) {
            return Err("activity unavailable in current condition".into());
        }
        let target = match action {
            ActivityContact::Work => self.work,
            ActivityContact::Rest => self.rest,
            _ => return Err("unsupported legacy activity".into()),
        };
        at.require_contact(target, self.contact.radius())
    }
}

impl World {
    pub fn character_condition(&self, actor: PersonId) -> Option<CharacterCondition> {
        self.scenario.exertion?.condition?;
        self.people.get(&actor)?;
        Some(
            self.conditions
                .get(&actor)
                .copied()
                .unwrap_or_default()
                .on_day(self.tick),
        )
    }

    pub(crate) fn winded(&self, actor: PersonId) -> bool {
        if let Some(condition) = self.character_condition(actor) {
            return condition.fatigue >= 70;
        }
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

    pub(crate) fn record_incident_effort(
        &mut self,
        action: EncounterAction,
        actor: PersonId,
        id: EncounterId,
    ) -> Result<()> {
        if let Some(policy) = self.scenario.exertion.and_then(|s| s.condition) {
            let def = self
                .scenario
                .encounters
                .iter()
                .find(|def| def.id == id)
                .ok_or("missing encounter definition")?;
            apply_incident_condition(&mut self.conditions, actor, self.tick, policy, def, action)?;
        }
        Ok(())
    }

    pub(crate) fn exertion_contact(
        &mut self,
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
        if action == ActivityContact::FirstAid {
            let clinic = self.scenario.clinic;
            if !self.has_staff(clinic) {
                return Err("first aid room is unstaffed".into());
            }
            self.institutions
                .get_mut(&clinic)
                .ok_or("missing first aid room")?
                .withdraw_supplies(1)?;
            self.consumed = self
                .consumed
                .checked_add(1)
                .ok_or("service cost overflow")?;
        }
        if stations.condition.is_some() {
            return stations.apply(&mut self.conditions, actor.id, action, at, self.tick);
        }
        stations.check(action, at, self.winded(actor.id))
    }

    pub(crate) fn validate_exertion_history(&self) -> Result<()> {
        // A character can take an ordinary assignment, come under player
        // control, then return to duty on the very same day. Merge the two
        // sources of effort by event order, even within a single interval.
        let mut contacts = self.accepted.iter().filter(|input| {
            matches!(
                input.envelope.command,
                Command::ActivityContact { .. } | Command::Encounter { .. }
            )
        });
        let mut conditions = BTreeMap::<PersonId, CharacterCondition>::new();
        let mut winded = std::collections::BTreeSet::new();
        for event in &self.events {
            match event.kind {
                EventKind::Routine {
                    fatigue,
                    ref position,
                    ..
                } => {
                    let [id] = event.participants.as_slice() else {
                        return Err("invalid outcome participants".into());
                    };
                    if self.routines.is_none()
                        || fatigue > 100
                        || self
                            .spatial_layout()
                            .is_none_or(|m| !m.contains(&position.space, position.at))
                        || !matches!(&event.audience, Audience::Restricted(ids) if ids.len() == 1 && ids.contains(id))
                    {
                        return Err("invalid private routine outcome".into());
                    }
                    let state = conditions.entry(*id).or_default();
                    *state = state.on_day(event.tick);
                    state.fatigue = fatigue;
                    continue;
                }
                EventKind::ExertionChanged { .. } | EventKind::EncounterChanged { .. } => {}
                _ => continue,
            }
            let input = contacts.next().ok_or("unexpected condition event")?;
            let actor = input.envelope.actor;
            if event.tick != input.tick || event.participants.first() != Some(&actor) {
                return Err("invalid condition history".into());
            }
            match input.envelope.command {
                Command::Encounter {
                    encounter, action, ..
                } if event.kind == (EventKind::EncounterChanged { encounter, action }) => {
                    if let Some(policy) = self.scenario.exertion.and_then(|s| s.condition) {
                        let def = self
                            .scenario
                            .encounters
                            .iter()
                            .find(|def| def.id == encounter)
                            .ok_or("missing encounter definition")?;
                        apply_incident_condition(
                            &mut conditions,
                            actor,
                            input.tick,
                            policy,
                            def,
                            action,
                        )?;
                    }
                }
                Command::ActivityContact { action, at }
                    if event.kind == (EventKind::ExertionChanged { action }) =>
                {
                    let stations = self
                        .scenario
                        .exertion
                        .ok_or("activity in unsupported scenario")?;
                    if event.participants != [actor]
                        || event.location != stations.location
                        || event.audience != Audience::Restricted([actor].into())
                    {
                        return Err("invalid exertion history".into());
                    }
                    if stations.condition.is_some() {
                        stations.apply(&mut conditions, actor, action, at, input.tick)?;
                    } else {
                        stations.check(action, at, winded.contains(&actor))?;
                        match action {
                            ActivityContact::Work => winded.insert(actor),
                            ActivityContact::Rest => winded.remove(&actor),
                            _ => false,
                        };
                    }
                }
                _ => return Err("condition event does not match contact".into()),
            }
        }
        if self.conditions != conditions {
            return Err("character condition disagrees with journal".into());
        }
        if contacts.next().is_some() {
            return Err("unjournaled condition contact".into());
        }
        Ok(())
    }
}

impl Scenario {
    pub fn with_condition(mut self, text: &str) -> Result<Self> {
        self.exertion = Some(toml::from_str(text).map_err(|e| format!("condition policy: {e}"))?);
        self.validate()?;
        Ok(self)
    }
}
