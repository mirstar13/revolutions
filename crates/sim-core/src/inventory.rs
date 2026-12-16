//! Exclusive custody of individual physical items in local containers.
use crate::*;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ContainerAccess {
    Public,
    QuarterResidents,
    Personal { resident: PersonId },
}

impl ContainerAccess {
    fn allows(self, scenario: &Scenario, actor: PersonId) -> bool {
        match self {
            Self::Public => true,
            Self::QuarterResidents => scenario
                .quarter
                .as_ref()
                .is_some_and(|quarter| quarter.homes.iter().any(|home| home.resident == actor)),
            Self::Personal { resident } => resident == actor,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ContainerLayout {
    pub id: ContainerId,
    pub name: String,
    pub location: LocationId,
    pub at: YardPoint,
    pub contact: StationContact,
    pub capacity: u8,
    pub access: ContainerAccess,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sale: Option<SaleTerms>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SaleTerms {
    pub merchant: PersonId,
    pub price: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ItemLayout {
    pub id: ItemId,
    pub name: String,
    pub initial_container: ContainerId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub issued_to: Option<PersonId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub owner: Option<PersonId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub organization_owner: Option<OrgId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct InventoryLayout {
    pub version: u32,
    pub containers: Vec<ContainerLayout>,
    pub items: Vec<ItemLayout>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ItemPlace {
    Issued(PersonId),
    Stored(ContainerId),
    Carried(PersonId),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum InventoryAction {
    Take,
    Store,
    Buy,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct InventoryTransfer {
    pub action: InventoryAction,
    pub item: ItemId,
    pub container: ContainerId,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct InventoryState {
    places: BTreeMap<ItemId, ItemPlace>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    personal_owners: BTreeMap<ItemId, PersonId>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ItemView {
    pub id: ItemId,
    pub name: String,
    pub place: ItemPlace,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub owner: Option<PersonId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub organization_owner: Option<OrgId>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ContainerView {
    pub id: ContainerId,
    pub name: String,
    pub at: YardPoint,
    pub use_cm: i64,
    pub accessible: bool,
    pub can_store: bool,
    pub items: Vec<ItemView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sale: Option<SaleView>,
}

#[derive(Debug, Clone, Serialize)]
pub struct SaleView {
    pub merchant: String,
    pub price: u64,
    pub can_buy: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct InventoryView {
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub issued: Vec<ItemView>,
    pub carried: Option<ItemView>,
    pub containers: Vec<ContainerView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub developer_items: Option<Vec<ItemView>>,
}

impl InventoryLayout {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("inventory: {error}"))
    }

    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        if !(1..=2).contains(&self.version) || self.containers.is_empty() || self.items.is_empty() {
            return Err("invalid inventory version or empty layout".into());
        }
        let mut containers = BTreeSet::new();
        for (index, container) in self.containers.iter().enumerate() {
            let access_valid = match container.access {
                ContainerAccess::Public => true,
                ContainerAccess::QuarterResidents => scenario
                    .quarter
                    .as_ref()
                    .is_some_and(|quarter| quarter.location == container.location),
                ContainerAccess::Personal { resident } => {
                    scenario.people.iter().any(|person| person.id == resident)
                }
            };
            if container.id.0 == 0
                || !containers.insert(container.id)
                || container.name.trim().is_empty()
                || !scenario
                    .locations
                    .iter()
                    .any(|location| location.id == container.location)
                || !access_valid
                || container.sale.is_some_and(|sale| {
                    container.access != ContainerAccess::Public
                        || sale.price == 0
                        || !scenario
                            .people
                            .iter()
                            .any(|person| person.id == sale.merchant && person.active)
                })
                || !container.contact.valid()
                || !(1..=2).contains(&container.capacity)
                || self.containers[..index].iter().any(|other| {
                    other.at.near(
                        container.at,
                        other.contact.radius() + container.contact.radius(),
                    )
                })
            {
                return Err("invalid or overlapping inventory container".into());
            }
        }
        let mut items = BTreeSet::new();
        for item in &self.items {
            if item.id.0 == 0
                || !items.insert(item.id)
                || item.name.trim().is_empty()
                || !containers.contains(&item.initial_container)
                || item.issued_to.is_some_and(|id| {
                    self.version < 2
                        || !scenario.people.iter().any(|p| p.id == id && p.active)
                        || self
                            .containers
                            .iter()
                            .any(|c| c.id == item.initial_container && c.sale.is_some())
                })
                || item.organization_owner.is_some_and(|id| {
                    self.version < 2
                        || item.owner.is_some()
                        || !scenario.organizations.iter().any(|o| o.id == id)
                        || self
                            .containers
                            .iter()
                            .any(|c| c.id == item.initial_container && c.sale.is_some())
                })
                || item.owner.is_some_and(|owner| {
                    !scenario.people.iter().any(|person| person.id == owner)
                        || self.containers.iter().any(|container| {
                            container.id == item.initial_container && container.sale.is_some()
                        })
                })
            {
                return Err("invalid or duplicate item definition".into());
            }
        }
        for container in &self.containers {
            let count = self
                .items
                .iter()
                .filter(|item| item.issued_to.is_none() && item.initial_container == container.id)
                .count();
            if count > usize::from(container.capacity) {
                return Err("initial inventory exceeds container capacity".into());
            }
        }
        Ok(())
    }
}

impl Scenario {
    pub fn with_inventory(mut self, layout: InventoryLayout) -> Result<Self> {
        if self.inventory.is_some() {
            return Err("inventory already configured".into());
        }
        self.inventory = Some(layout);
        self.validate()?;
        Ok(self)
    }
}

impl InventoryState {
    pub(crate) fn new(layout: &InventoryLayout) -> Self {
        Self {
            personal_owners: layout
                .items
                .iter()
                .filter(|_| layout.version == 2)
                .filter_map(|item| {
                    let owner = item.owner.or_else(|| {
                        layout
                            .containers
                            .iter()
                            .find(|c| c.id == item.initial_container)?
                            .sale
                            .map(|sale| sale.merchant)
                    })?;
                    Some((item.id, owner))
                })
                .collect(),
            places: layout
                .items
                .iter()
                .map(|item| {
                    (
                        item.id,
                        item.issued_to
                            .map_or(ItemPlace::Stored(item.initial_container), ItemPlace::Issued),
                    )
                })
                .collect(),
        }
    }

    // The slip locker is for issue only. Custody and the encounter begin
    // together, including when reconstructing the ledger from its events.
    pub(crate) fn issue_shift(&mut self, def: &EncounterDefinition, actor: PersonId) -> Result<()> {
        let sites = def.shift.as_ref().ok_or("missing issue site")?;
        let [item, marshal] = def.inductors.ok_or("missing shift equipment")?;
        if self.carried(actor).is_some() {
            return Err("Store your tool case before accepting the Kestrel.".into());
        }
        if self.places.get(&item) != Some(&ItemPlace::Stored(sites.cabinet))
            || self.places.get(&marshal) != Some(&ItemPlace::Issued(def.helper))
            || self.places.values().any(|p| *p == ItemPlace::Issued(actor))
        {
            return Err("shift equipment unavailable".into());
        }
        self.places.insert(item, ItemPlace::Issued(actor));
        Ok(())
    }

    pub(crate) fn carried(&self, actor: PersonId) -> Option<ItemId> {
        self.places
            .iter()
            .find_map(|(&item, &place)| (place == ItemPlace::Carried(actor)).then_some(item))
    }

    fn has_room(&self, container: &ContainerLayout) -> bool {
        self.places
            .values()
            .filter(|&&place| place == ItemPlace::Stored(container.id))
            .count()
            < usize::from(container.capacity)
    }

    fn apply(
        &mut self,
        actor: PersonId,
        container: &ContainerLayout,
        transfer: InventoryTransfer,
    ) -> Result<()> {
        let current = self.places.get(&transfer.item).ok_or("item unavailable")?;
        let destination = match (transfer.action, container.sale) {
            (InventoryAction::Take, None) | (InventoryAction::Buy, Some(_))
                if *current == ItemPlace::Stored(container.id) && self.carried(actor).is_none() =>
            {
                ItemPlace::Carried(actor)
            }
            (InventoryAction::Store, None)
                if *current == ItemPlace::Carried(actor) && self.has_room(container) =>
            {
                ItemPlace::Stored(container.id)
            }
            _ => {
                return Err(
                    "inventory transfer unavailable in the current custody or capacity".into(),
                );
            }
        };
        if transfer.action == InventoryAction::Buy
            && let Some(owner) = self.personal_owners.get_mut(&transfer.item)
        {
            if container.sale.is_none_or(|sale| sale.merchant != *owner) {
                return Err("merchant does not own this item".into());
            }
            *owner = actor;
        }
        self.places.insert(transfer.item, destination);
        Ok(())
    }
}

impl World {
    pub fn item_is_issued(&self, actor: PersonId, item: ItemId) -> bool {
        self.inventory
            .as_ref()
            .and_then(|state| state.places.get(&item))
            == Some(&ItemPlace::Issued(actor))
    }

    fn inventory_access(
        &self,
        container: &ContainerLayout,
        actor: PersonId,
        public_lending: bool,
    ) -> bool {
        container.access.allows(&self.scenario, actor)
            || (public_lending
                && self
                    .scenario
                    .lending_charter
                    .as_ref()
                    .is_some_and(|charter| charter.cabinet == container.id))
    }

    fn loan_return(&self, container: ContainerId, item: ItemId) -> bool {
        self.scenario
            .lending_charter
            .as_ref()
            .is_some_and(|charter| charter.cabinet == container)
            && self.scenario.inventory.as_ref().is_some_and(|layout| {
                layout
                    .items
                    .iter()
                    .any(|entry| entry.id == item && entry.initial_container == container)
            })
    }

    fn inventory_contact(
        &self,
        actor: PersonId,
        transfer: InventoryTransfer,
        at: YardPoint,
        public_lending: bool,
    ) -> Result<&ContainerLayout> {
        let container = self
            .scenario
            .inventory
            .as_ref()
            .and_then(|inventory| {
                inventory
                    .containers
                    .iter()
                    .find(|candidate| candidate.id == transfer.container)
            })
            .ok_or("inventory container unavailable")?;
        if self
            .scenario
            .encounters
            .iter()
            .any(|d| d.shift.as_ref().is_some_and(|s| s.cabinet == container.id))
        {
            return Err("equipment requires a shift issue".into());
        }
        let returning = transfer.action == InventoryAction::Store
            && self.loan_return(container.id, transfer.item);
        if !self.inventory_access(container, actor, public_lending) && !returning {
            return Err("inventory container unavailable to this actor".into());
        }
        if let Some(layout) = &self.scenario.spatial
            && layout.district == container.location
            && (layout.room_at(container.location, container.at).is_none()
                || layout.room_at(container.location, at)
                    != layout.room_at(container.location, container.at))
        {
            return Err("inventory contact requires the same district and room".into());
        }
        at.require_contact(container.at, container.contact.radius())?;
        Ok(container)
    }

    pub(crate) fn transfer_item(
        &mut self,
        actor: PersonId,
        transfer: InventoryTransfer,
        at: YardPoint,
    ) -> Result<(LocationId, Option<SaleTerms>)> {
        if self
            .yard
            .as_ref()
            .is_some_and(|yard| yard.health(actor) == 0)
        {
            return Err("return to the entrance before acting".into());
        }
        let container = self
            .inventory_contact(
                actor,
                transfer,
                at,
                self.lending_office
                    .as_ref()
                    .is_some_and(|state| state.opens_at(self.tick)),
            )?
            .clone();
        if self
            .scenario
            .spatial
            .as_ref()
            .is_some_and(|layout| layout.district == container.location)
            && self
                .people
                .get(&actor)
                .is_none_or(|p| p.location != container.location)
        {
            return Err("actor outside inventory district".into());
        }
        self.inventory
            .as_mut()
            .ok_or("inventory unavailable")?
            .apply(actor, &container, transfer)?;
        if let Some(sale) = container.sale {
            self.move_credits(actor, sale.merchant, sale.price)?;
        }
        Ok((container.location, container.sale))
    }

    pub(crate) fn validate_item_event(
        &self,
        state: &mut Option<InventoryState>,
        input: Option<&Accepted>,
        event: &Event,
        public_lending: bool,
    ) -> Result<()> {
        let Some(input) = input else {
            return Err("inventory event has no accepted command".into());
        };
        let Command::Inventory { transfer, at } = input.envelope.command else {
            return Err("invalid inventory event".into());
        };
        let actor = input.envelope.actor;
        let container = self.inventory_contact(actor, transfer, at, public_lending)?;
        let (kind, people) = match container.sale {
            Some(sale) if transfer.action == InventoryAction::Buy && sale.merchant != actor => (
                EventKind::StockPurchased { transfer, sale },
                vec![actor, sale.merchant],
            ),
            None => (EventKind::InventoryMoved { transfer }, vec![actor]),
            _ => return Err("invalid purchase history".into()),
        };
        if event.kind != kind
            || event.participants != people
            || input.tick != event.tick
            || event.location != container.location
            || event.audience != Audience::Restricted(people.into_iter().collect())
        {
            return Err("inventory event disagrees with its accepted command".into());
        }
        state
            .as_mut()
            .ok_or("inventory history without a layout")?
            .apply(actor, container, transfer)
    }

    pub(crate) fn inventory_view(&self, actor: Option<PersonId>) -> Option<InventoryView> {
        let layout = self.scenario.inventory.as_ref()?;
        let state = self.inventory.as_ref()?;
        let public_lending = self
            .lending_office
            .as_ref()
            .is_some_and(|state| state.opens_at(self.tick));
        let item_view = |item: &ItemLayout| ItemView {
            id: item.id,
            name: item.name.clone(),
            place: state.places[&item.id],
            owner: state.personal_owners.get(&item.id).copied().or(item.owner),
            organization_owner: item.organization_owner,
        };
        let carried = actor
            .and_then(|actor| state.carried(actor))
            .and_then(|id| layout.items.iter().find(|item| item.id == id))
            .map(item_view);
        let containers = layout
            .containers
            .iter()
            .filter(|c| {
                actor.is_none()
                    || !self
                        .scenario
                        .encounters
                        .iter()
                        .any(|d| d.shift.as_ref().is_some_and(|s| s.cabinet == c.id))
            })
            .map(|container| {
                let accessible =
                    actor.is_none_or(|id| self.inventory_access(container, id, public_lending));
                ContainerView {
                    id: container.id,
                    name: container.name.clone(),
                    at: container.at,
                    use_cm: container.contact.radius(),
                    accessible,
                    can_store: container.sale.is_none()
                        && state.has_room(container)
                        && carried.as_ref().is_some_and(|item| {
                            accessible || self.loan_return(container.id, item.id)
                        }),
                    items: layout
                        .items
                        .iter()
                        .filter(|item| {
                            accessible && state.places[&item.id] == ItemPlace::Stored(container.id)
                        })
                        .map(item_view)
                        .collect(),
                    sale: container.sale.map(|sale| SaleView {
                        merchant: self.people[&sale.merchant].name.clone(),
                        price: sale.price,
                        can_buy: actor.is_some_and(|id| {
                            id != sale.merchant
                                && self.people[&id].balance >= sale.price
                                && self.people[&sale.merchant].active
                        }),
                    }),
                }
            })
            .collect();
        Some(InventoryView {
            issued: layout
                .items
                .iter()
                .filter(|item| actor.is_some_and(|id| self.item_is_issued(id, item.id)))
                .map(item_view)
                .collect(),
            carried,
            containers,
            developer_items: actor
                .is_none()
                .then(|| layout.items.iter().map(item_view).collect()),
        })
    }
}
