//! Locally witnessed, cooperative environmental incidents. The journal stores
//! consequential choices. Walking a route and handling equipment remain local.
use crate::*;
use std::collections::BTreeSet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(transparent)]
pub struct EncounterId(pub u32);

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct EncounterDefinition {
    pub id: EncounterId,
    pub location: LocationId,
    pub helper: PersonId,
    pub name: String,
    pub briefing: String,
    pub task: String,
    pub desk: YardPoint,
    pub station: YardPoint,
    pub contact: StationContact,
    // An observed carried load can open a handling incident.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub requires_load: Option<ItemId>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum EncounterAction {
    Begin,
    Assist,
    Delegate,
    Interrupt,
    Resume,
    Abandon,
}

#[derive(Debug, Serialize)]
pub struct EncounterView<'a> {
    pub definition: &'a EncounterDefinition,
    pub helper_name: &'a str,
    pub phase: Option<EncounterAction>,
    pub available: bool,
    pub helper_duty: &'static str,
}

impl EncounterAction {
    pub(crate) fn worker(self, actor: PersonId, helper: PersonId) -> Option<PersonId> {
        match self {
            Self::Assist => Some(actor),
            Self::Delegate => Some(helper),
            _ => None,
        }
    }

    fn accepts(self, previous: Option<Self>) -> bool {
        use EncounterAction::*;
        match self {
            Begin => previous.is_none(),
            Assist | Delegate | Interrupt => matches!(previous, Some(Begin | Resume)),
            Resume => previous == Some(Interrupt),
            Abandon => matches!(previous, Some(Begin | Resume | Interrupt)),
        }
    }

    fn destination(self, def: &EncounterDefinition) -> YardPoint {
        if self == Self::Assist {
            def.station
        } else {
            def.desk
        }
    }
}

impl Scenario {
    pub(crate) fn validate_encounters(&self) -> Result<()> {
        let mut ids = BTreeSet::new();
        let mut helpers = BTreeSet::new();
        for def in &self.encounters {
            if def.id.0 == 0
                || !ids.insert(def.id)
                || !helpers.insert(def.helper)
                || !self
                    .people
                    .iter()
                    .any(|p| p.id == def.helper && p.location == def.location)
                || def.requires_load.is_some_and(|id| {
                    id.0 == 0
                        || self
                            .inventory
                            .as_ref()
                            .is_some_and(|layout| !layout.items.iter().any(|item| item.id == id))
                })
                || !def.contact.valid()
                || def.desk.near(def.station, 2 * def.contact.radius())
                || [&def.name, &def.briefing, &def.task]
                    .iter()
                    .any(|s| s.trim().is_empty())
            {
                return Err("invalid encounter definition or participant".into());
            }
        }
        Ok(())
    }
}

impl World {
    fn latest_encounter(&self, def: &EncounterDefinition) -> Option<(&Event, EncounterAction)> {
        self.history
            .people
            .get(&def.helper)?
            .iter()
            .rev()
            .find_map(|id| {
                let event = self.events.get(id.0.checked_sub(1)? as usize)?;
                match event.kind {
                    EventKind::EncounterChanged { encounter, action } if encounter == def.id => {
                        Some((event, action))
                    }
                    _ => None,
                }
            })
    }

    fn encounter_available(&self, actor: PersonId, def: &EncounterDefinition) -> bool {
        def.requires_load
            .is_none_or(|id| self.inventory.as_ref().and_then(|i| i.carried(actor)) == Some(id))
    }

    pub fn encounter_views(&self, actor: PersonId) -> Result<Vec<EncounterView<'_>>> {
        let person = self
            .people
            .get(&actor)
            .filter(|p| p.active)
            .ok_or("actor unavailable")?;
        Ok(self
            .scenario
            .encounters
            .iter()
            .filter(|d| d.location == person.location)
            .filter_map(|def| {
                let helper = self
                    .people
                    .get(&def.helper)
                    .filter(|p| p.active && p.location == def.location)?;
                let previous = self.latest_encounter(def);
                let phase = previous
                    .filter(|(e, _)| e.audience.allows(actor))
                    .map(|(_, a)| a);
                let duty = if self.winded(helper.id) || phase == Some(EncounterAction::Interrupt) {
                    "Stand by"
                } else if matches!(
                    phase,
                    Some(EncounterAction::Begin | EncounterAction::Resume)
                ) {
                    "Assist"
                } else if self.tick.is_multiple_of(2) == helper.id.0.is_multiple_of(2) {
                    "Inspect"
                } else {
                    "Staff desk"
                };
                Some(EncounterView {
                    definition: def,
                    helper_name: &helper.name,
                    phase,
                    available: previous.is_none() && self.encounter_available(actor, def),
                    helper_duty: duty,
                })
            })
            .collect())
    }

    pub(crate) fn encounter_contact(
        &self,
        actor: &Person,
        id: EncounterId,
        action: EncounterAction,
        at: YardPoint,
    ) -> Result<(PersonId, Option<EventId>)> {
        let def = self
            .scenario
            .encounters
            .iter()
            .find(|d| d.id == id)
            .ok_or("unknown incident")?;
        let previous = self.latest_encounter(def);
        if actor.location != def.location
            || actor.id == def.helper
            || self
                .people
                .get(&def.helper)
                .is_none_or(|p| !p.active || p.location != actor.location)
            || previous.is_some_and(|(e, _)| e.participants.first() != Some(&actor.id))
            || !action.accepts(previous.map(|(_, a)| a))
            || (action == EncounterAction::Begin && !self.encounter_available(actor.id, def))
            || action
                .worker(actor.id, def.helper)
                .is_some_and(|worker| self.winded(worker))
        {
            return Err("incident unavailable for this participant or condition".into());
        }
        at.require_contact(action.destination(def), def.contact.radius())?;
        Ok((def.helper, previous.map(|(e, _)| e.id)))
    }

    pub(crate) fn validate_encounter_history(&self) -> Result<()> {
        let mut previous = BTreeMap::new();
        let mut loads = BTreeMap::new();
        let mut events = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::EncounterChanged { .. }));
        for input in &self.accepted {
            if let Command::Inventory { transfer, .. } = input.envelope.command
                && self
                    .scenario
                    .encounters
                    .iter()
                    .any(|d| d.requires_load == Some(transfer.item))
            {
                match transfer.action {
                    InventoryAction::Take | InventoryAction::Buy => {
                        loads.insert(transfer.item, input.envelope.actor);
                    }
                    InventoryAction::Store => {
                        loads.remove(&transfer.item);
                    }
                }
            }
            let Command::Encounter {
                encounter,
                action,
                at,
            } = input.envelope.command
            else {
                continue;
            };
            let def = self
                .scenario
                .encounters
                .iter()
                .find(|d| d.id == encounter)
                .ok_or("incident content missing")?;
            let actor = input.envelope.actor;
            let prior = previous.get(&encounter).copied();
            let e = events.next().ok_or("missing incident event")?;
            at.require_contact(action.destination(def), def.contact.radius())?;
            if !action.accepts(prior.map(|(_, a, _)| a))
                || prior.is_some_and(|(owner, _, _)| owner != actor)
                || (action == EncounterAction::Begin
                    && def
                        .requires_load
                        .is_some_and(|id| loads.get(&id) != Some(&actor)))
                || actor == def.helper
                || e.location != def.location
                || e.tick != input.tick
                || e.kind != (EventKind::EncounterChanged { encounter, action })
                || e.participants != [actor, def.helper]
                || e.audience != Audience::Restricted([actor, def.helper].into())
                || !e.causes.iter().copied().eq(prior.map(|(_, _, id)| id))
            {
                return Err("invalid incident history".into());
            }
            previous.insert(encounter, (actor, action, e.id));
        }
        if events.next().is_some() {
            return Err("unjournaled incident".into());
        }
        Ok(())
    }
}
