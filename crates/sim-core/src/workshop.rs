//! Paid workshop orders use the ordinary command, inventory, and history paths.
use crate::*;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct WorkshopLayout {
    pub version: u32,
    #[serde(default, skip_serializing_if = "StationContact::is_default")]
    pub contact: StationContact,
    pub desk: YardPoint,
    pub bench: YardPoint,
    pub opening_payroll: u64,
    pub wage: u64,
    pub supply_units: u64,
}

impl WorkshopLayout {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("workshop layout: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let district = scenario
            .district
            .as_ref()
            .ok_or("workshop needs a district")?;
        if self.version != 1
            || !self.contact.valid()
            || self.wage == 0
            || self.wage > self.opening_payroll
            || !(1..=4_000).contains(&self.supply_units)
            || [self.desk, self.bench].iter().any(|point| {
                !(-900..=900).contains(&point.x)
                    || !(950..=2250).contains(&point.z)
                    || point.near(
                        district.intake,
                        self.contact.radius() + district.contact.radius(),
                    )
            })
            || self.desk.near(self.bench, 2 * self.contact.radius())
        {
            return Err("invalid workshop stations, payroll, or batch size".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum WorkshopAction {
    ClaimShift,
    PackBatch,
    CompleteShift,
    CancelShift,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Shift {
    worker: PersonId,
    claimed: EventId,
    packed: Option<EventId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct WorkshopState {
    payroll: u64,
    shift: Option<Shift>,
    last_completed: Option<u64>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum WorkshopStatus {
    Available,
    PackBatch,
    ReturnToDesk,
    Busy,
    ClosedToday,
    NoFunds,
}

#[derive(Debug, Clone, Serialize)]
pub struct WorkshopView {
    pub layout: WorkshopLayout,
    pub status: WorkshopStatus,
    pub payroll: u64,
    pub use_cm: i64,
}

impl WorkshopState {
    pub(crate) fn new(layout: &WorkshopLayout) -> Self {
        Self {
            payroll: layout.opening_payroll,
            shift: None,
            last_completed: None,
        }
    }

    pub(crate) fn payroll(&self) -> u64 {
        self.payroll
    }

    fn status(&self, layout: &WorkshopLayout, day: u64, actor: Option<PersonId>) -> WorkshopStatus {
        if let Some(shift) = &self.shift {
            if actor != Some(shift.worker) {
                return WorkshopStatus::Busy;
            }
            return if shift.packed.is_some() {
                WorkshopStatus::ReturnToDesk
            } else {
                WorkshopStatus::PackBatch
            };
        }
        if self.last_completed == Some(day) {
            WorkshopStatus::ClosedToday
        } else if self.payroll < layout.wage {
            WorkshopStatus::NoFunds
        } else {
            WorkshopStatus::Available
        }
    }

    /// Apply one legal phase change and return its causal history links.
    fn record(
        &mut self,
        layout: &WorkshopLayout,
        day: u64,
        event: EventId,
        worker: PersonId,
        kind: &EventKind,
    ) -> Result<Vec<EventId>> {
        let status = self.status(layout, day, Some(worker));
        match kind {
            EventKind::WorkshopClaimed if status == WorkshopStatus::Available => {
                self.shift = Some(Shift {
                    worker,
                    claimed: event,
                    packed: None,
                });
                Ok(vec![])
            }
            EventKind::WorkshopPacked if status == WorkshopStatus::PackBatch => {
                let shift = self.shift.as_mut().ok_or("missing workshop shift")?;
                shift.packed = Some(event);
                Ok(vec![shift.claimed])
            }
            EventKind::WorkshopCompleted { units, wage }
                if status == WorkshopStatus::ReturnToDesk
                    && *units == layout.supply_units
                    && *wage == layout.wage =>
            {
                let packed = self
                    .shift
                    .as_ref()
                    .and_then(|shift| shift.packed)
                    .ok_or("batch not packed")?;
                self.payroll = self
                    .payroll
                    .checked_sub(*wage)
                    .ok_or("insufficient workshop payroll")?;
                self.shift = None;
                self.last_completed = Some(day);
                Ok(vec![packed])
            }
            EventKind::WorkshopCancelled => {
                let shift = self
                    .shift
                    .as_ref()
                    .filter(|s| s.worker == worker)
                    .ok_or("actor does not own this shift")?;
                let prior = shift.packed.unwrap_or(shift.claimed);
                self.shift = None;
                Ok(vec![prior])
            }
            _ => Err("workshop action unavailable in the current shift".into()),
        }
    }

    pub(crate) fn validate(&self, world: &World, layout: &WorkshopLayout) -> Result<()> {
        let mut history = Self::new(layout);
        for event in &world.events {
            if !matches!(
                event.kind,
                EventKind::WorkshopClaimed
                    | EventKind::WorkshopPacked
                    | EventKind::WorkshopCompleted { .. }
                    | EventKind::WorkshopCancelled
            ) {
                continue;
            }
            let [worker] = event.participants.as_slice() else {
                return Err("invalid workshop event worker".into());
            };
            let factory = world.scenario.factory;
            let causes = history.record(layout, event.tick, event.id, *worker, &event.kind)?;
            if event.causes != causes
                || event.institutions != [factory]
                || event.location != world.institutions[&factory].location
            {
                return Err("invalid workshop history links".into());
            }
        }
        if *self != history {
            return Err("workshop state diverges from history".into());
        }
        Ok(())
    }
}

impl World {
    fn can_access_workshop(&self, actor: &Person) -> bool {
        [self.scenario.clinic, self.scenario.factory]
            .iter()
            .any(|id| self.institutions[id].location == actor.location)
    }

    pub(crate) fn workshop_view(&self, actor: Option<PersonId>) -> Option<WorkshopView> {
        let (state, layout) = self
            .workshop
            .as_ref()
            .zip(self.scenario.workshop.as_ref())?;
        if actor.is_some_and(|id| !self.can_access_workshop(&self.people[&id])) {
            return None;
        }
        Some(WorkshopView {
            layout: layout.clone(),
            status: state.status(layout, self.tick, actor),
            payroll: state.payroll,
            use_cm: layout.contact.radius(),
        })
    }

    pub(crate) fn apply_workshop(
        &mut self,
        actor: &Person,
        action: WorkshopAction,
        at: YardPoint,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .workshop
            .as_ref()
            .ok_or("workshop unavailable")?;
        if action != WorkshopAction::CancelShift
            && self
                .character_condition(actor.id)
                .is_some_and(|c| c.impairment || c.fatigue >= 90)
        {
            return Err("recover before workshop work".into());
        }
        if !self.can_access_workshop(actor)
            || self
                .yard
                .as_ref()
                .is_some_and(|yard| yard.health(actor.id) == 0)
        {
            return Err("actor unavailable for workshop work".into());
        }
        let target = if action == WorkshopAction::PackBatch {
            layout.bench
        } else {
            layout.desk
        };
        at.require_contact(target, layout.contact.radius())?;
        let factory = self.scenario.factory;
        let location = self.institutions[&factory].location;
        let kind = match action {
            WorkshopAction::ClaimShift => EventKind::WorkshopClaimed,
            WorkshopAction::PackBatch => EventKind::WorkshopPacked,
            WorkshopAction::CompleteShift => EventKind::WorkshopCompleted {
                units: layout.supply_units,
                wage: layout.wage,
            },
            WorkshopAction::CancelShift => EventKind::WorkshopCancelled,
        };
        let causes = self
            .workshop
            .as_mut()
            .ok_or("workshop unavailable")?
            .record(layout, self.tick, EventId(self.next_event), actor.id, &kind)?;

        if let EventKind::WorkshopCompleted { units, wage } = kind {
            self.check_stock_capacity(factory, units)?;
            let balance = actor
                .balance
                .checked_add(wage)
                .ok_or("worker balance overflow")?;
            self.produced = self
                .produced
                .checked_add(units)
                .ok_or("production overflow")?;
            self.people
                .get_mut(&actor.id)
                .ok_or("worker unavailable")?
                .balance = balance;
            self.institutions
                .get_mut(&factory)
                .ok_or("missing workshop")?
                .stock += units;
        }
        Ok(LocalOutcome {
            kind,
            location,
            institutions: vec![factory],
            causes,
        })
    }
}
