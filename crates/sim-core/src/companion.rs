//! Named resident accompaniment and local parcel handoffs.
use crate::*;

const REACH: i64 = 210;
const INTAKE_REACH: i64 = 260;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CompanionLayout {
    pub version: u32,
    pub resident: PersonId,
    pub post: YardPoint,
}

impl CompanionLayout {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("companion layout: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let district = scenario
            .district
            .as_ref()
            .ok_or("companion needs the clinic district")?;
        let location = scenario
            .yard
            .as_ref()
            .ok_or("companion needs a yard")?
            .location;
        if self.version != 1
            || self.resident == scenario.neutral_actor
            || !(-900..=900).contains(&self.post.x)
            || !(1000..=2400).contains(&self.post.z)
            || self.post.near(district.intake, 2 * REACH)
            || !scenario
                .people
                .iter()
                .any(|p| p.id == self.resident && p.active && p.location == location)
        {
            return Err("invalid companion resident or meeting point".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CompanionAction {
    Invite,
    Wait,
    Follow,
    Dismiss,
    HandParcel,
    TakeParcelBack,
    DeliverTogether,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CompanionOrder {
    AtPost,
    Following,
    Waiting { at: YardPoint },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct CompanionState {
    leader: Option<PersonId>,
    order: CompanionOrder,
}

impl Default for CompanionState {
    fn default() -> Self {
        Self {
            leader: None,
            order: CompanionOrder::AtPost,
        }
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct CompanionView {
    pub layout: CompanionLayout,
    pub name: String,
    pub order: CompanionOrder,
    pub available_to_actor: bool,
    pub carrying: bool,
    pub use_cm: i64,
    pub intake_cm: i64,
}

fn inside_district(point: YardPoint, plaza: bool, quay: bool) -> bool {
    if quay
        && (crate::waterfront::inside_quay(point)
            || (1681..=1749).contains(&point.x) && (4300..=5450).contains(&point.z))
    {
        return true;
    }
    let width = if point.z < 825 { 1000 } else { 1680 };
    let far_edge = if plaza { 5750 } else { 3380 };
    (-width..=width).contains(&point.x) && (-750..=far_edge).contains(&point.z)
}

impl CompanionState {
    fn update_order(
        &mut self,
        action: CompanionAction,
        actor: PersonId,
        peer: YardPoint,
    ) -> Result<()> {
        self.order = match action {
            CompanionAction::Invite if self.leader.is_none() => {
                self.leader = Some(actor);
                CompanionOrder::Following
            }
            CompanionAction::Wait
                if self.leader == Some(actor) && self.order == CompanionOrder::Following =>
            {
                CompanionOrder::Waiting { at: peer }
            }
            CompanionAction::Follow
                if self.leader == Some(actor)
                    && matches!(self.order, CompanionOrder::Waiting { .. }) =>
            {
                CompanionOrder::Following
            }
            CompanionAction::Dismiss if self.leader == Some(actor) => {
                self.leader = None;
                CompanionOrder::AtPost
            }
            _ => return Err("companion order unavailable".into()),
        };
        Ok(())
    }

    pub(crate) fn validate(&self, world: &World, layout: &CompanionLayout) -> Result<()> {
        let mut history = Self::default();
        for event in &world.events {
            if let EventKind::CompanionOrderChanged { action, at } = event.kind {
                let [leader, resident] = event.participants.as_slice() else {
                    return Err("invalid companion participants".into());
                };
                if *resident != layout.resident
                    || *leader == *resident
                    || !inside_district(
                        at,
                        world.scenario.civic.is_some(),
                        world.scenario.waterfront.is_some(),
                    )
                {
                    return Err("invalid companion history".into());
                }
                history.update_order(action, *leader, at)?;
            }
        }
        if *self != history {
            return Err("companion orders diverge from history".into());
        }
        if world
            .district
            .as_ref()
            .is_some_and(|district| district.delegated_holder() == Some(layout.resident))
            && self.leader.is_none()
        {
            return Err("dismissed companion has an assigned parcel".into());
        }
        Ok(())
    }
}

impl World {
    pub(crate) fn is_accompanying(&self, id: PersonId) -> bool {
        self.scenario
            .companion
            .as_ref()
            .is_some_and(|layout| layout.resident == id)
            && self
                .companion
                .as_ref()
                .is_some_and(|state| state.leader.is_some())
    }

    pub(crate) fn companion_view(&self, actor: Option<PersonId>) -> Option<CompanionView> {
        let (state, layout) = self
            .companion
            .as_ref()
            .zip(self.scenario.companion.as_ref())?;
        let person = self.people.get(&layout.resident)?;
        if actor.is_some_and(|id| id == person.id || self.people[&id].location != person.location) {
            return None;
        }
        Some(CompanionView {
            layout: layout.clone(),
            name: person.name.clone(),
            order: state.order,
            available_to_actor: actor.is_none() || state.leader.is_none() || state.leader == actor,
            carrying: self
                .district
                .as_ref()
                .is_some_and(|d| d.delegated_holder() == Some(person.id)),
            use_cm: REACH,
            intake_cm: INTAKE_REACH,
        })
    }

    pub(crate) fn apply_companion(
        &mut self,
        actor: &Person,
        action: CompanionAction,
        at: YardPoint,
        peer: YardPoint,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .companion
            .as_ref()
            .ok_or("companion unavailable")?;
        let companion = self
            .people
            .get(&layout.resident)
            .ok_or("companion unavailable")?;
        let state = self.companion.as_ref().ok_or("companion unavailable")?;
        let yard_layout = self.scenario.yard.as_ref().ok_or("yard unavailable")?;
        let yard = self.yard.as_ref().ok_or("yard unavailable")?;
        let lead = state.leader == Some(actor.id);
        let resident = companion.id;
        if actor.id == resident
            || !companion.active
            || actor.location != companion.location
            || yard.health(actor.id) == 0
            || yard.health(resident) == 0
            || !inside_district(
                at,
                self.scenario.civic.is_some(),
                self.scenario.waterfront.is_some(),
            )
            || !inside_district(
                peer,
                self.scenario.civic.is_some(),
                self.scenario.waterfront.is_some(),
            )
            || !at.near(
                peer,
                if action == CompanionAction::DeliverTogether {
                    INTAKE_REACH
                } else {
                    REACH
                },
            )
            || !yard.gate_open() && (at.z < yard_layout.gate.z || peer.z < yard_layout.gate.z)
        {
            return Err("meet the companion nearby before interacting".into());
        }
        let expected = match state.order {
            CompanionOrder::AtPost => Some(layout.post),
            CompanionOrder::Waiting { at } => Some(at),
            CompanionOrder::Following => None,
        };
        if expected.is_some_and(|point| !peer.near(point, 30)) {
            return Err("companion is at their post or waiting point".into());
        }
        let clinic = self.scenario.clinic;
        let carrying = self
            .district
            .as_ref()
            .is_some_and(|d| d.delegated_holder() == Some(resident));
        match action {
            CompanionAction::HandParcel | CompanionAction::TakeParcelBack if lead => {
                let (from, to) = if action == CompanionAction::HandParcel {
                    (actor.id, resident)
                } else {
                    (resident, actor.id)
                };
                let cause = self
                    .district
                    .as_mut()
                    .ok_or("district unavailable")?
                    .handoff(from, to, EventId(self.next_event))?;
                Ok(LocalOutcome {
                    kind: EventKind::ParcelHanded { from, to },
                    location: actor.location,
                    institutions: vec![clinic],
                    causes: vec![cause],
                })
            }
            CompanionAction::DeliverTogether if lead && carrying => {
                let intake = self
                    .scenario
                    .district
                    .as_ref()
                    .ok_or("district unavailable")?
                    .intake;
                if !at.near(intake, REACH) || !peer.near(intake, INTAKE_REACH) {
                    return Err("both of you need to reach the clinic intake".into());
                }
                self.deliver_district_parcel(resident)
            }
            CompanionAction::Dismiss if carrying => {
                Err("take the parcel back before dismissing your companion".into())
            }
            _ => {
                self.companion
                    .as_mut()
                    .ok_or("companion unavailable")?
                    .update_order(action, actor.id, peer)?;
                Ok(LocalOutcome {
                    kind: EventKind::CompanionOrderChanged { action, at: peer },
                    location: actor.location,
                    institutions: vec![],
                    causes: vec![],
                })
            }
        }
    }
}
