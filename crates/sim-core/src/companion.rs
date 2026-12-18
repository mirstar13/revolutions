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

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct DialogueLine {
    pub speaker: String,
    pub text: &'static str,
}

fn inside_district(point: YardPoint, scenario: &Scenario) -> bool {
    // The v8 slip approach continues right to the gate. The original quay
    // rectangle stops 60 cm short of the panel.
    if let Some(gate) = scenario
        .spatial
        .as_ref()
        .and_then(|l| l.geometry.as_ref())
        .and_then(|g| g.openings.get("quay.slip"))
        && point.x.abs_diff(gate.center[0]) <= gate.width as u32 / 2
        && (gate.center[2]..=gate.center[2] + 100).contains(&point.z)
    {
        return true;
    }
    if scenario.quarter.is_some() && crate::quarter::inside_quarter(point) {
        return true;
    }
    if let Some(quay) = &scenario.waterfront
        && (crate::waterfront::inside_quay(point)
            || (1681..=1749).contains(&point.x) && (4300..=5450).contains(&point.z)
            || quay.freight.is_some() && crate::waterfront::inside_freight(point))
    {
        return true;
    }
    let width = if point.z < 825 { 1000 } else { 1680 };
    let far_edge = if scenario.civic.is_some() { 5750 } else { 3380 };
    (-width..=width).contains(&point.x) && (-750..=far_edge).contains(&point.z)
}

impl CompanionState {
    pub(crate) fn follows(&self, actor: PersonId) -> bool {
        self.leader == Some(actor) && self.order == CompanionOrder::Following
    }

    pub(crate) fn update_order(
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
                    || !(inside_district(at, &world.scenario)
                        || world.spatial_layout().is_some_and(|map| {
                            map.geometry.is_some()
                                && map.rooms.iter().any(|room| map.contains(&room.id, at))
                        }))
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
    pub(crate) fn follower(&self, leader: PersonId) -> Option<PersonId> {
        let state = self.companion.as_ref()?;
        (self.routines.is_some() && state.follows(leader))
            .then_some(self.scenario.companion.as_ref()?.resident)
    }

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
        if self.routine(person.id).is_some()
            || actor
                .is_some_and(|id| id == person.id || self.people[&id].location != person.location)
        {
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

    fn companion_contact(
        &self,
        actor: &Person,
        at: YardPoint,
        peer: YardPoint,
        reach: i64,
    ) -> Result<(&CompanionLayout, &CompanionState)> {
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
        let connected = self.spatial_layout().filter(|map| map.geometry.is_some());
        if connected.is_some() && self.space(actor.id) != self.space(companion.id) {
            return Err("meet your companion on the same floor".into());
        }
        let indoors = connected.zip(self.interiors.get(&actor.id));
        let in_reach = |point| match indoors {
            Some((map, room)) => map.contains(room, point),
            None => {
                inside_district(point, &self.scenario)
                    && (yard.gate_open() || point.z >= yard_layout.gate.z)
            }
        };
        if actor.id == companion.id
            || self.routine(companion.id).is_some()
            || !actor.active
            || !companion.active
            || actor.location != companion.location
            || yard.health(actor.id) == 0
            || yard.health(companion.id) == 0
            || !in_reach(at)
            || !in_reach(peer)
            || !at.near(peer, reach)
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
        Ok((layout, state))
    }

    /// Local, read-only conversation based on observable signs and shared experience.
    pub fn companion_dialogue(
        &self,
        listener: PersonId,
        at: YardPoint,
        peer: YardPoint,
    ) -> Result<DialogueLine> {
        if self.interiors.contains_key(&listener)
            && self
                .spatial_layout()
                .is_none_or(|map| map.geometry.is_none())
        {
            return Err("companion outside".into());
        }
        let actor = self.people.get(&listener).ok_or("listener unavailable")?;
        let (layout, state) = self.companion_contact(actor, at, peer, REACH)?;
        if state.leader.is_some_and(|leader| leader != listener) {
            return Err("companion is accompanying someone else".into());
        }
        let resident = layout.resident;
        let yard_layout = self.scenario.yard.as_ref().ok_or("yard unavailable")?;
        let text = if self
            .district
            .as_ref()
            .is_some_and(|district| district.delegated_holder() == Some(resident))
        {
            "I've got the parcel. Let's bring it to the clinic intake."
        } else if let Some(publication) = self.civic_notice().and_then(|n| n.publication)
            && self.tick.saturating_sub(publication.day) < 7
        {
            // A week of local conversation. The Hall retains the finding indefinitely.
            match publication.finding {
                Finding::ExitConfirmed => {
                    "I read the Hall notice. The worker got out. I wish the curfew had left a clear way home."
                }
                Finding::AccessUnresolved => {
                    "The Hall notice says access is still in dispute. Who will check on the worker?"
                }
            }
        } else if peer.near(yard_layout.console, 300) {
            let yard = self.yard.as_ref().ok_or("yard unavailable")?;
            if yard.view(yard_layout, Some(resident)).route.is_some() {
                "The interlock light is clear."
            } else {
                "The interlock still shows active."
            }
        } else if self
            .district_view(Some(listener))
            .is_some_and(|view| view.service_ready)
        {
            let shared_delivery = self
                .most_recent_peer(resident, MemoryKind::DeliveredClinicSupplies, |peer| {
                    peer == listener
                })
                .is_some();
            if shared_delivery {
                "The intake is open. We brought those supplies in together."
            } else {
                "The clinic intake is open. The sign is lit."
            }
        } else {
            "The intake sign says limited service. We need supplies."
        };
        Ok(DialogueLine {
            speaker: self.people[&resident].name.clone(),
            text,
        })
    }

    pub(crate) fn apply_companion(
        &mut self,
        actor: &Person,
        action: CompanionAction,
        at: YardPoint,
        peer: YardPoint,
    ) -> Result<LocalOutcome> {
        let reach = if action == CompanionAction::DeliverTogether {
            INTAKE_REACH
        } else {
            REACH
        };
        let (layout, state) = self.companion_contact(actor, at, peer, reach)?;
        let resident = layout.resident;
        let lead = state.leader == Some(actor.id);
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
