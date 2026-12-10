//! The optional district loop extends the existing clinic opportunity and stock ledger.
use crate::*;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct DistrictLayout {
    pub version: u32,
    #[serde(default, skip_serializing_if = "StationContact::is_default")]
    pub contact: StationContact,
    pub intake: YardPoint,
    pub loading_bay: YardPoint,
    pub parcel_units: u64,
    pub courier_day: u64,
}

impl DistrictLayout {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("district layout: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let yard = scenario
            .yard
            .as_ref()
            .ok_or("district needs a service yard")?;
        let clinic = scenario
            .institutions
            .iter()
            .find(|i| i.id == scenario.clinic);
        let factory = scenario
            .institutions
            .iter()
            .find(|i| i.id == scenario.factory);
        if self.version != 1
            || !self.contact.valid()
            || !self.loading_bay.in_bounds()
            || i64::from(self.loading_bay.z) >= i64::from(yard.gate.z) - self.contact.radius()
            || !(-1600..=1600).contains(&self.intake.x)
            || !(1200..=3000).contains(&self.intake.z)
            || !(scenario.service_per_day..=4000).contains(&self.parcel_units)
            || !(1..=90).contains(&self.courier_day)
            || clinic
                .is_none_or(|i| i.location != yard.location || i.stock >= scenario.service_per_day)
            || factory.is_none_or(|i| i.stock < self.parcel_units)
        {
            return Err("invalid clinic shortage, parcel or district layout".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum DistrictAction {
    AskClinic,
    TakeParcel,
    DeliverParcel,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum Relief {
    HandDelivery,
    Courier,
    CivicReserve,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Parcel {
    holder: PersonId,
    units: u64,
    pickup: EventId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    handoff: Option<EventId>,
}

#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct DistrictState {
    briefed: BTreeMap<PersonId, EventId>,
    parcel: Option<Parcel>,
}

#[derive(Debug, Clone, Serialize)]
pub struct DistrictView {
    pub layout: DistrictLayout,
    pub briefed: bool,
    pub carrying: u64,
    pub parcel_available: bool,
    pub relief: Option<Relief>,
    pub clinic_stock: u64,
    pub service_ready: bool,
    pub use_cm: i64,
}

impl DistrictState {
    pub(crate) fn carried_stock(&self) -> u64 {
        self.parcel.as_ref().map_or(0, |p| p.units)
    }

    pub(crate) fn delegated_holder(&self) -> Option<PersonId> {
        self.parcel
            .as_ref()
            .filter(|parcel| parcel.handoff.is_some())
            .map(|parcel| parcel.holder)
    }

    pub(crate) fn handoff(
        &mut self,
        from: PersonId,
        to: PersonId,
        event: EventId,
    ) -> Result<EventId> {
        let parcel = self
            .parcel
            .as_mut()
            .filter(|p| p.holder == from)
            .ok_or("actor does not carry the parcel")?;
        let previous = parcel.handoff.unwrap_or(parcel.pickup);
        parcel.holder = to;
        parcel.handoff = Some(event);
        Ok(previous)
    }

    pub(crate) fn validate(&self, world: &World, layout: &DistrictLayout) -> Result<()> {
        let location = world.institutions[&world.scenario.clinic].location;
        if world.opportunity.is_none()
            || self.briefed.iter().any(|(actor, id)| {
                world
                    .people
                    .get(actor)
                    .is_none_or(|person| person.location != location)
                    || !world.events.iter().any(|e| {
                        e.id == *id
                            && e.kind == EventKind::ClinicBriefing
                            && e.participants == [*actor]
                    })
            })
            || self
                .parcel
                .as_ref()
                .is_some_and(|p| !self.valid_parcel(world, layout, p))
        {
            return Err("invalid clinic district state".into());
        }
        Ok(())
    }
    fn valid_parcel(&self, world: &World, layout: &DistrictLayout, p: &Parcel) -> bool {
        let Some(pickup) = p
            .pickup
            .0
            .checked_sub(1)
            .and_then(|i| world.events.get(i as usize))
        else {
            return false;
        };
        let [original] = pickup.participants.as_slice() else {
            return false;
        };
        if p.units != layout.parcel_units
            || !self.briefed.contains_key(original)
            || pickup.kind != (EventKind::ParcelCollected { units: p.units })
        {
            return false;
        }
        let mut holder = *original;
        let mut last = None;
        for event in world.events.iter().skip(p.pickup.0 as usize) {
            let previous = last.unwrap_or(p.pickup);
            match event.kind {
                EventKind::ParcelHanded { from, to }
                    if from == holder && event.causes == [previous] =>
                {
                    holder = to;
                    last = Some(event.id);
                }
                EventKind::ParcelDelivered { .. } if event.causes == [previous] => return false,
                _ => {}
            }
        }
        p.holder == holder && p.handoff == last
    }
}

impl World {
    pub(crate) fn district_view(&self, actor: Option<PersonId>) -> Option<DistrictView> {
        let (district, layout) = self
            .district
            .as_ref()
            .zip(self.scenario.district.as_ref())?;
        let clinic = &self.institutions[&self.scenario.clinic];
        if actor.is_some_and(|id| self.people[&id].location != clinic.location) {
            return None;
        }
        let relief = match self.opportunity {
            Some(Opportunity::Resolved { resolution, .. }) => {
                let event = &self.events[resolution.0 as usize - 1];
                let arrivals = event
                    .causes
                    .iter()
                    .filter_map(|id| self.events.get(id.0 as usize - 1));
                Some(
                    arrivals
                        .filter_map(|arrival| match arrival.kind {
                            EventKind::ParcelDelivered { .. } => Some(Relief::HandDelivery),
                            EventKind::ShipmentArrived { .. } => {
                                let reserve = self.scenario.civic.as_ref().is_some_and(|civic| {
                                    arrival.causes.iter().any(|id| {
                                        self.events.get(id.0 as usize - 1).is_some_and(|dispatch| {
                                            dispatch.institutions.contains(&civic.office)
                                        })
                                    })
                                });
                                Some(if reserve {
                                    Relief::CivicReserve
                                } else {
                                    Relief::Courier
                                })
                            }
                            _ => None,
                        })
                        .next()
                        .unwrap_or(Relief::Courier),
                )
            }
            _ => None,
        };
        Some(DistrictView {
            layout: layout.clone(),
            briefed: actor.is_some_and(|id| district.briefed.contains_key(&id)),
            carrying: district
                .parcel
                .as_ref()
                .filter(|p| actor.is_none_or(|id| id == p.holder))
                .map_or(0, |p| p.units),
            parcel_available: district.parcel.is_none()
                && relief.is_none()
                && self.yard.as_ref().is_some_and(YardState::relay_restored)
                && self.institutions[&self.scenario.factory].stock >= layout.parcel_units,
            relief,
            clinic_stock: clinic.stock,
            service_ready: self.has_staff(clinic.id) && clinic.stock > 0,
            use_cm: layout.contact.radius(),
        })
    }

    pub(crate) fn apply_district(
        &mut self,
        actor: &Person,
        action: DistrictAction,
        at: YardPoint,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .district
            .as_ref()
            .ok_or("district unavailable")?;
        let district = self.district.as_mut().ok_or("district unavailable")?;
        let clinic = self.scenario.clinic;
        let factory = self.scenario.factory;
        let location = self.institutions[&clinic].location;
        let yard = self.yard.as_ref().ok_or("service yard unavailable")?;
        if actor.location != location || yard.health(actor.id) == 0 {
            return Err("actor unavailable for clinic work".into());
        }
        let target = match action {
            DistrictAction::TakeParcel => layout.loading_bay,
            _ => layout.intake,
        };
        at.require_contact(target, layout.contact.radius())?;
        // A rendered contact behind the locked barrier cannot authorize collection.
        if action == DistrictAction::TakeParcel
            && at.z
                >= self
                    .scenario
                    .yard
                    .as_ref()
                    .ok_or("service yard unavailable")?
                    .gate
                    .z
        {
            return Err("reach the loading bay through the service gate".into());
        }

        let open = match self.opportunity {
            Some(Opportunity::Open { cause }) => Some(cause),
            _ => None,
        };
        match action {
            DistrictAction::AskClinic => {
                let cause = open.ok_or("clinic shortage already resolved")?;
                if district.briefed.contains_key(&actor.id) {
                    return Err("clinic already briefed this actor".into());
                }
                district.briefed.insert(actor.id, EventId(self.next_event));
                Ok(LocalOutcome {
                    kind: EventKind::ClinicBriefing,
                    location,
                    institutions: vec![clinic],
                    causes: vec![cause],
                })
            }
            DistrictAction::TakeParcel => {
                let briefing = district
                    .briefed
                    .get(&actor.id)
                    .ok_or("speak to the clinic first")?;
                if open.is_none() || district.parcel.is_some() || !yard.relay_restored() {
                    return Err("parcel unavailable until the relay is restored and the clinic needs supplies".into());
                }
                let source = self
                    .institutions
                    .get_mut(&factory)
                    .ok_or("missing workshop")?;
                source.withdraw_supplies(layout.parcel_units)?;
                district.parcel = Some(Parcel {
                    holder: actor.id,
                    units: layout.parcel_units,
                    pickup: EventId(self.next_event),
                    handoff: None,
                });
                Ok(LocalOutcome {
                    kind: EventKind::ParcelCollected {
                        units: layout.parcel_units,
                    },
                    location: source.location,
                    institutions: vec![factory],
                    causes: vec![*briefing],
                })
            }
            DistrictAction::DeliverParcel => self.deliver_district_parcel(actor.id),
        }
    }

    pub(crate) fn deliver_district_parcel(&mut self, holder: PersonId) -> Result<LocalOutcome> {
        let clinic = self.scenario.clinic;
        let parcel = self
            .district
            .as_ref()
            .and_then(|district| district.parcel.as_ref())
            .filter(|p| p.holder == holder)
            .ok_or("actor does not carry the parcel")?;
        let units = parcel.units;
        let custody = parcel.handoff.unwrap_or(parcel.pickup);
        self.check_stock_capacity(clinic, units)?;
        let destination = self.institutions.get_mut(&clinic).ok_or("missing clinic")?;
        destination.stock += units;
        let location = destination.location;
        self.district.as_mut().ok_or("district unavailable")?.parcel = None;
        Ok(LocalOutcome {
            kind: EventKind::ParcelDelivered { units },
            location,
            institutions: vec![clinic],
            causes: vec![custody],
        })
    }
}
