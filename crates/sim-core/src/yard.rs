//! Persistent service-yard rules. The trusted local frontend supplies a sampled
//! ground-plane position after resolving motion and line of sight.
use crate::*;
use serde::{Deserialize, Serialize};

const FULL_HEALTH: u8 = 3;
const USE_CM: i64 = 210;
const PULSE_CM: i64 = 270;
const HAZARD_CM: i64 = 380;

/// Shared station reach in centimetres. Legacy content uses 210 cm.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct StationContact {
    pub radius_cm: u16,
}

impl Default for StationContact {
    fn default() -> Self {
        Self { radius_cm: 210 }
    }
}

impl StationContact {
    pub(crate) fn is_default(&self) -> bool {
        *self == Self::default()
    }
    pub(crate) fn valid(self) -> bool {
        (50..=300).contains(&self.radius_cm)
    }
    pub(crate) fn radius(self) -> i64 {
        i64::from(self.radius_cm)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct YardPoint {
    pub x: i32,
    pub z: i32,
}

impl YardPoint {
    pub(crate) fn in_bounds(self) -> bool {
        (-1000..=1000).contains(&self.x) && (-750..=800).contains(&self.z)
    }

    /// Validate station contact after the site-specific permission checks.
    pub(crate) fn require_contact(self, target: Self, radius: i64) -> Result<()> {
        if self.near(target, radius) {
            Ok(())
        } else {
            Err("move closer to the station".into())
        }
    }

    pub(crate) fn near(self, target: Self, radius: i64) -> bool {
        let dx = i64::from(self.x) - i64::from(target.x);
        let dz = i64::from(self.z) - i64::from(target.z);
        dx.abs() <= radius && dz.abs() <= radius && dx * dx + dz * dz <= radius * radius
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct YardLayout {
    pub version: u32,
    pub location: LocationId,
    pub entrance: YardPoint,
    pub automaton: YardPoint,
    pub console: YardPoint,
    pub gate: YardPoint,
    pub relay: YardPoint,
    pub aid: YardPoint,
    pub integrity: u8,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cartridge_rack: Option<YardPoint>,
}

impl YardLayout {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("yard layout: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        if self.version != 1
            || !(1..=5).contains(&self.integrity)
            || !scenario.locations.iter().any(|l| l.id == self.location)
            || ![
                self.entrance,
                self.automaton,
                self.console,
                self.gate,
                self.relay,
                self.aid,
            ]
            .into_iter()
            .all(YardPoint::in_bounds)
            || ![self.entrance, self.automaton, self.console, self.aid]
                .into_iter()
                .all(|point| i64::from(point.z) > i64::from(self.gate.z) + 60)
            || i64::from(self.relay.z) >= i64::from(self.gate.z) - USE_CM
            || self.cartridge_rack.is_some_and(|rack| {
                !rack.in_bounds()
                    || i64::from(rack.z) >= i64::from(self.gate.z) - USE_CM
                    || rack.near(self.relay, 2 * USE_CM)
            })
            || self.console.near(self.automaton, HAZARD_CM + USE_CM)
            || self.aid.near(self.automaton, HAZARD_CM + USE_CM)
        {
            return Err("invalid service-yard layout".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum YardAction {
    PulseAutomaton,
    ConsoleShutdown,
    OpenGate,
    RestoreRelay,
    TakeCartridge,
    ReturnCartridge,
    HazardContact,
    UseAid,
    ReturnToEntrance,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum YardRoute {
    Pulse,
    Console,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct YardState {
    integrity: u8,
    route: Option<YardRoute>,
    gate_open: bool,
    relay_restored: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    cartridge_holder: Option<PersonId>,
    health: BTreeMap<PersonId, u8>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum CartridgeStatus {
    AtRack,
    Carried,
    CheckedOut,
    Installed,
}

#[derive(Debug, Clone, Serialize)]
pub struct YardView {
    pub layout: YardLayout,
    pub integrity: u8,
    pub route: Option<YardRoute>,
    pub gate_open: bool,
    pub relay_restored: bool,
    pub own_health: Option<u8>,
    pub cartridge: Option<CartridgeStatus>,
    pub max_health: u8,
    pub use_cm: i64,
    pub pulse_cm: i64,
    pub hazard_cm: i64,
}

impl YardState {
    pub(crate) fn new(layout: &YardLayout) -> Self {
        Self {
            integrity: layout.integrity,
            route: None,
            gate_open: false,
            relay_restored: false,
            cartridge_holder: None,
            health: BTreeMap::new(),
        }
    }

    pub(crate) fn validate(
        &self,
        layout: &YardLayout,
        people: &BTreeMap<PersonId, Person>,
        events: &[Event],
    ) -> Result<()> {
        if self.integrity > layout.integrity
            || (self.integrity == 0) != (self.route == Some(YardRoute::Pulse))
            || self.gate_open && self.route.is_none()
            || self.relay_restored && !self.gate_open
            || self.health.iter().any(|(id, health)| {
                *health >= FULL_HEALTH
                    || people.get(id).is_none_or(|p| p.location != layout.location)
            })
        {
            return Err("invalid service-yard snapshot".into());
        }
        self.validate_cartridge_history(layout, events)
    }

    fn validate_cartridge_history(&self, layout: &YardLayout, events: &[Event]) -> Result<()> {
        let mut holder = None;
        let mut installed = false;
        for event in events {
            let EventKind::YardInteraction { action } = event.kind else {
                continue;
            };
            let relevant = matches!(
                action,
                YardAction::TakeCartridge | YardAction::ReturnCartridge
            ) || (layout.cartridge_rack.is_some()
                && action == YardAction::RestoreRelay);
            if !relevant {
                continue;
            }
            let [actor] = event.participants.as_slice() else {
                return Err("invalid relay cartridge history".into());
            };
            if layout.cartridge_rack.is_none() || installed || event.location != layout.location {
                return Err("invalid relay cartridge history".into());
            }
            holder = Self::cartridge_transition(holder, action, *actor)?;
            installed = action == YardAction::RestoreRelay;
        }
        if holder != self.cartridge_holder
            || (layout.cartridge_rack.is_some() && installed != self.relay_restored)
        {
            return Err("relay cartridge custody does not match history".into());
        }
        Ok(())
    }

    fn cartridge_transition(
        holder: Option<PersonId>,
        action: YardAction,
        actor: PersonId,
    ) -> Result<Option<PersonId>> {
        match action {
            YardAction::TakeCartridge if holder.is_none() => Ok(Some(actor)),
            YardAction::ReturnCartridge | YardAction::RestoreRelay if holder == Some(actor) => {
                Ok(None)
            }
            _ => Err("relay cartridge unavailable to this actor".into()),
        }
    }

    pub(crate) fn gate_open(&self) -> bool {
        self.gate_open
    }

    pub(crate) fn relay_restored(&self) -> bool {
        self.relay_restored
    }

    pub(crate) fn health(&self, actor: PersonId) -> u8 {
        self.health.get(&actor).copied().unwrap_or(FULL_HEALTH)
    }

    pub(crate) fn view(&self, layout: &YardLayout, actor: Option<PersonId>) -> YardView {
        YardView {
            layout: layout.clone(),
            integrity: self.integrity,
            route: self.route,
            gate_open: self.gate_open,
            relay_restored: self.relay_restored,
            own_health: actor.map(|id| self.health(id)),
            cartridge: layout.cartridge_rack.map(|_| {
                if self.relay_restored {
                    CartridgeStatus::Installed
                } else {
                    match self.cartridge_holder {
                        None => CartridgeStatus::AtRack,
                        Some(holder) if actor == Some(holder) => CartridgeStatus::Carried,
                        Some(_) => CartridgeStatus::CheckedOut,
                    }
                }
            }),
            max_health: FULL_HEALTH,
            use_cm: USE_CM,
            pulse_cm: PULSE_CM,
            hazard_cm: HAZARD_CM,
        }
    }

    pub(crate) fn apply(
        &mut self,
        layout: &YardLayout,
        actor: &Person,
        action: YardAction,
        at: YardPoint,
    ) -> Result<Audience> {
        if actor.location != layout.location || !at.in_bounds() {
            return Err("actor is outside the service yard".into());
        }
        let health = self.health(actor.id);
        if action == YardAction::ReturnToEntrance {
            if health != 0 {
                return Err("return is available after a knockdown".into());
            }
            self.health.remove(&actor.id);
            return Ok(Audience::Restricted([actor.id].into()));
        }
        if health == 0 {
            return Err("return to the entrance before acting".into());
        }
        if !self.gate_open && at.z < layout.gate.z {
            return Err("the service gate is closed".into());
        }
        let (target, radius) = match action {
            YardAction::PulseAutomaton => (layout.automaton, PULSE_CM),
            YardAction::HazardContact => (layout.automaton, HAZARD_CM),
            YardAction::ConsoleShutdown => (layout.console, USE_CM),
            YardAction::OpenGate => (layout.gate, USE_CM),
            YardAction::RestoreRelay => (layout.relay, USE_CM),
            YardAction::TakeCartridge | YardAction::ReturnCartridge => (
                layout
                    .cartridge_rack
                    .ok_or("relay cartridge rack unavailable")?,
                USE_CM,
            ),
            YardAction::UseAid => (layout.aid, USE_CM),
            YardAction::ReturnToEntrance => (layout.entrance, USE_CM),
        };
        if !at.near(target, radius) {
            return Err("move closer to interact".into());
        }
        match action {
            YardAction::PulseAutomaton
            | YardAction::ConsoleShutdown
            | YardAction::HazardContact
                if self.route.is_some() =>
            {
                return Err("automaton is already offline".into());
            }
            YardAction::PulseAutomaton => {
                self.integrity -= 1;
                if self.integrity == 0 {
                    self.route = Some(YardRoute::Pulse);
                }
            }
            YardAction::ConsoleShutdown => self.route = Some(YardRoute::Console),
            YardAction::HazardContact => {
                self.health.insert(actor.id, health - 1);
                return Ok(Audience::Restricted([actor.id].into()));
            }
            YardAction::OpenGate if self.route.is_some() && !self.gate_open => {
                self.gate_open = true
            }
            YardAction::TakeCartridge | YardAction::ReturnCartridge
                if self.gate_open && !self.relay_restored =>
            {
                self.cartridge_holder =
                    Self::cartridge_transition(self.cartridge_holder, action, actor.id)?;
            }
            YardAction::RestoreRelay if self.gate_open && !self.relay_restored => {
                if layout.cartridge_rack.is_some() {
                    self.cartridge_holder =
                        Self::cartridge_transition(self.cartridge_holder, action, actor.id)?;
                }
                self.relay_restored = true;
            }
            YardAction::UseAid if health < FULL_HEALTH => {
                self.health.remove(&actor.id);
                return Ok(Audience::Restricted([actor.id].into()));
            }
            _ => return Err("interaction unavailable in the current yard state".into()),
        }
        Ok(Audience::Public)
    }
}
