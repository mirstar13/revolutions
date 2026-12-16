//! Public affiliation desks and delegated authority over a local clinic reserve.
use crate::*;
use std::collections::BTreeSet;

const USE_CM: i64 = 210;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct AffiliationDesk {
    pub organization: OrgId,
    pub at: YardPoint,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CivicLayout {
    pub version: u32,
    pub office: InstitutionId,
    pub convenor: PersonId,
    pub terminal: YardPoint,
    pub desks: Vec<AffiliationDesk>,
    pub reserve_batch: u64,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CivicContent {
    pub layout: CivicLayout,
    pub plaza: Location,
    pub office: Institution,
}

impl CivicContent {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("civic plaza: {error}"))
    }
}

impl CivicLayout {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let office = scenario
            .institutions
            .iter()
            .find(|i| i.id == self.office)
            .ok_or("civic office unavailable")?;
        let clinic = scenario
            .institutions
            .iter()
            .find(|i| i.id == scenario.clinic)
            .ok_or("clinic unavailable")?;
        let points: Vec<_> = self
            .desks
            .iter()
            .map(|desk| desk.at)
            .chain([self.terminal])
            .collect();
        if self.version != 1
            || scenario.district.is_none()
            || office.kind != InstitutionKind::CivicOffice
            || office.officer != self.convenor
            || self.convenor == scenario.neutral_actor
            || office.location == clinic.location
            || office.owner != clinic.owner
            || office.operator != clinic.operator
            || self.reserve_batch < scenario.service_per_day
            || self.reserve_batch > office.stock
            || self.desks.len() != scenario.organizations.len()
            || self
                .desks
                .iter()
                .map(|desk| desk.organization)
                .collect::<BTreeSet<_>>()
                != scenario.organizations.iter().map(|org| org.id).collect()
            || points.iter().any(|point| {
                !(-1400..=1400).contains(&point.x) || !(3700..=5200).contains(&point.z)
            })
            || points.iter().enumerate().any(|(index, point)| {
                points[..index]
                    .iter()
                    .any(|other| point.near(*other, 2 * USE_CM))
            })
        {
            return Err("invalid civic office, reserve, or plaza layout".into());
        }
        Ok(())
    }

    pub(crate) fn validate_office(&self, world: &World) -> Result<()> {
        let mut officer = self.convenor;
        let mut review = world
            .scenario
            .consequences()
            .map(|_| aftermath::Audit::default());
        for event in &world.events {
            if let Some(review) = &mut review {
                review.observe(world, event, officer)?;
            }
            if let EventKind::CivicStewardship { before, after } = event.kind {
                if before != officer
                    || before == after
                    || event.institutions != [self.office]
                    || !(before == self.convenor || after == self.convenor)
                {
                    return Err("invalid civic stewardship history".into());
                }
                officer = after;
            }
            if let EventKind::ShipmentDispatched { amount, .. } = event.kind
                && event.institutions.first() == Some(&self.office)
                && (event.participants.first() != Some(&officer)
                    || event.institutions != [self.office, world.scenario.clinic]
                    || amount != self.reserve_batch)
            {
                return Err("invalid authority over the civic reserve".into());
            }
        }
        if let Some(review) = review {
            review.finish(world)?;
        }
        let office = &world.institutions[&self.office];
        let original = world
            .scenario
            .institutions
            .iter()
            .find(|i| i.id == self.office)
            .ok_or("civic office unavailable")?;
        let convenor = &world.people[&self.convenor];
        if office.officer != officer
            || office.kind != original.kind
            || office.owner != original.owner
            || office.operator != original.operator
            || office.location != original.location
            || !convenor.active
            || convenor.employment != Some(office.id)
            || !convenor.memberships.contains(&office.operator)
            || world.people.values().any(|p| {
                p.employment == Some(office.id) && p.id != self.convenor && p.id != officer
            })
        {
            return Err("civic office diverges from its stewardship history".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CivicAction {
    Join { organization: OrgId },
    Leave { organization: OrgId },
    RequestStewardship,
    ReturnStewardship,
    ReleaseClinicReserve,
    GiveAccount,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum CivicStatus {
    JoinCircle,
    Contribute,
    Request,
    Occupied,
    Release,
    InTransit,
    ClinicSupplied,
    ReserveLow,
    CourierUnavailable,
}

#[derive(Debug, Clone, Serialize)]
pub struct CivicView {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub notice: Option<CivicNotice>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub account_offer: Option<&'static str>,
    pub layout: CivicLayout,
    pub status: CivicStatus,
    pub circle: OrgId,
    pub circle_name: String,
    pub steward: PersonId,
    pub steward_name: String,
    pub can_return: bool,
    pub treasury_stock: u64,
    pub batch: u64,
    pub controller: OrgId,
    pub controller_name: String,
    pub support_basis_points: u16,
    pub use_cm: i64,
}

impl World {
    fn has_civic_service(&self, actor: PersonId) -> bool {
        self.history.get(&Entity::Person(actor)).iter().any(|id| {
            matches!(
                self.events[id.0 as usize - 1].kind,
                EventKind::WorkshopCompleted { .. } | EventKind::ParcelDelivered { .. }
            )
        })
    }

    fn civic_courier(&self) -> Option<PersonId> {
        let factory = &self.institutions[&self.scenario.factory];
        let courier = &self.people[&factory.officer];
        (courier.active
            && courier.location == factory.location
            && self
                .yard
                .as_ref()
                .is_none_or(|yard| yard.health(courier.id) > 0))
        .then_some(courier.id)
    }

    fn reserve_status(&self, layout: &CivicLayout) -> CivicStatus {
        let clinic = &self.institutions[&self.scenario.clinic];
        if self
            .shipments
            .iter()
            .any(|shipment| shipment.destination == clinic.id)
        {
            CivicStatus::InTransit
        } else if clinic.stock >= self.scenario.service_per_day {
            CivicStatus::ClinicSupplied
        } else if self.institutions[&layout.office].stock < layout.reserve_batch {
            CivicStatus::ReserveLow
        } else if self.civic_courier().is_none() {
            CivicStatus::CourierUnavailable
        } else {
            CivicStatus::Release
        }
    }

    fn stewardship_status(&self, layout: &CivicLayout, actor: &Person) -> CivicStatus {
        let office = &self.institutions[&layout.office];
        if actor.id == office.officer {
            self.reserve_status(layout)
        } else if office.officer != layout.convenor || actor.employment.is_some() {
            CivicStatus::Occupied
        } else if !actor.memberships.contains(&office.operator) {
            CivicStatus::JoinCircle
        } else if !self.has_civic_service(actor.id) {
            CivicStatus::Contribute
        } else {
            CivicStatus::Request
        }
    }

    pub(crate) fn civic_view(&self, actor: Option<PersonId>) -> Option<CivicView> {
        let layout = self.scenario.civic.as_ref()?;
        let office = &self.institutions[&layout.office];
        let plaza = &self.locations[&office.location];
        let status = actor.map_or_else(
            || self.reserve_status(layout),
            |id| self.stewardship_status(layout, &self.people[&id]),
        );
        Some(CivicView {
            notice: self.civic_notice(),
            account_offer: actor
                .and_then(|id| self.account_offer(id))
                .map(|(a, _)| a.assertion()),
            layout: layout.clone(),
            status,
            circle: office.operator,
            circle_name: self.organizations[&office.operator].name.clone(),
            steward: office.officer,
            steward_name: self.people[&office.officer].name.clone(),
            can_return: actor == Some(office.officer) && office.officer != layout.convenor,
            treasury_stock: office.stock,
            batch: layout.reserve_batch,
            controller: plaza.controller,
            controller_name: self.organizations[&plaza.controller].name.clone(),
            support_basis_points: plaza.support.factions[&office.operator],
            use_cm: USE_CM,
        })
    }

    pub(crate) fn can_leave(&self, actor: &Person, organization: OrgId) -> bool {
        actor.memberships.contains(&organization)
            && !self
                .institutions
                .values()
                .any(|i| i.officer == actor.id && i.operator == organization)
            && !self.scenario.civic.as_ref().is_some_and(|layout| {
                layout.convenor == actor.id
                    && self.institutions[&layout.office].operator == organization
            })
    }

    pub(crate) fn change_membership(
        &mut self,
        actor: &Person,
        organization: OrgId,
        join: bool,
    ) -> Result<EventKind> {
        if self.registry_charter(organization).is_some() {
            return Err("use the association registry".into());
        }
        if self
            .scenario
            .cooperative_charter
            .as_ref()
            .is_some_and(|charter| charter.organization.id == organization)
        {
            return Err("use the cooperative registry for this membership".into());
        }
        if join {
            if !self.organizations.contains_key(&organization)
                || actor.memberships.contains(&organization)
            {
                return Err("membership action unavailable".into());
            }
            self.people
                .get_mut(&actor.id)
                .ok_or("actor unavailable")?
                .memberships
                .insert(organization);
            Ok(EventKind::Joined { organization })
        } else {
            if !self.can_leave(actor, organization) {
                return Err("membership action unavailable; transfer office before leaving".into());
            }
            self.people
                .get_mut(&actor.id)
                .ok_or("actor unavailable")?
                .memberships
                .remove(&organization);
            Ok(EventKind::Left { organization })
        }
    }

    pub(crate) fn apply_civic(
        &mut self,
        actor: &Person,
        action: CivicAction,
        at: YardPoint,
        participants: &mut Vec<PersonId>,
        organizations: &mut Vec<OrgId>,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .civic
            .as_ref()
            .ok_or("civic plaza unavailable")?;
        let office = self
            .institutions
            .get(&layout.office)
            .ok_or("office unavailable")?
            .clone();
        if self
            .yard
            .as_ref()
            .is_some_and(|yard| yard.health(actor.id) == 0)
        {
            return Err("return to the entrance before acting".into());
        }
        let (target, organization) = match action {
            CivicAction::Join { organization } | CivicAction::Leave { organization } => {
                let desk = layout
                    .desks
                    .iter()
                    .find(|desk| desk.organization == organization)
                    .ok_or("affiliation desk unavailable")?;
                (desk.at, organization)
            }
            _ => (layout.terminal, office.operator),
        };
        at.require_contact(target, USE_CM)?;
        organizations.push(organization);
        let mut institutions = vec![office.id];
        let kind = match action {
            CivicAction::GiveAccount => {
                let (account, evidence) = self
                    .account_offer(actor.id)
                    .ok_or("no open review for this account")?;
                participants.push(office.officer);
                return Ok(LocalOutcome {
                    kind: EventKind::TestimonyReceived {
                        encounter: self
                            .scenario
                            .consequences()
                            .ok_or("no civic review")?
                            .encounter,
                        account,
                    },
                    location: office.location,
                    institutions,
                    causes: evidence.into(),
                });
            }
            CivicAction::Join { .. } | CivicAction::Leave { .. } => self.change_membership(
                actor,
                organization,
                matches!(action, CivicAction::Join { .. }),
            )?,
            CivicAction::RequestStewardship
                if self.stewardship_status(layout, actor) == CivicStatus::Request =>
            {
                let convenor = layout.convenor;
                participants.push(convenor);
                self.people
                    .get_mut(&actor.id)
                    .ok_or("actor unavailable")?
                    .employment = Some(office.id);
                self.institutions
                    .get_mut(&office.id)
                    .ok_or("office unavailable")?
                    .officer = actor.id;
                EventKind::CivicStewardship {
                    before: convenor,
                    after: actor.id,
                }
            }
            CivicAction::ReturnStewardship
                if office.officer == actor.id && actor.id != layout.convenor =>
            {
                let convenor = layout.convenor;
                participants.push(convenor);
                self.people
                    .get_mut(&actor.id)
                    .ok_or("actor unavailable")?
                    .employment = None;
                self.institutions
                    .get_mut(&office.id)
                    .ok_or("office unavailable")?
                    .officer = convenor;
                EventKind::CivicStewardship {
                    before: actor.id,
                    after: convenor,
                }
            }
            CivicAction::ReleaseClinicReserve
                if office.officer == actor.id
                    && self.reserve_status(layout) == CivicStatus::Release =>
            {
                let courier = self.civic_courier().ok_or("courier unavailable")?;
                if courier != actor.id {
                    participants.push(courier);
                }
                let clinic = self.scenario.clinic;
                let units = layout.reserve_batch;
                institutions.push(clinic);
                self.schedule_shipment(office.id, clinic, units, courier)?
            }
            _ => {
                return Err(
                    "civic action unavailable at the current authority or supply state".into(),
                );
            }
        };
        Ok(LocalOutcome {
            kind,
            location: office.location,
            institutions,
            causes: vec![],
        })
    }
}
