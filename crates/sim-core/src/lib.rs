//! Single-writer, engine-independent strategic simulation. One tick is one day.
//! All persisted ordering is explicit. No I/O, wall clock, engine or database lives here.
mod aftermath;
pub use aftermath::{Account, CivicNotice, Finding, Perspective, PublicFinding};
pub mod appearance;
pub mod campaign;
mod charter;
mod charter_program;
pub use charter::{
    AssociationCharter, AssociationView, CharterAction, ProgramOfficeView, RegistryEntry, Selection,
};
pub use charter_program::{
    InspectionRecord, OfficeAction, ProgramOffice, RegistryProgram, Responsibility, StockInspection,
};
mod civic;
mod companion;
mod cooperative;
mod district;
mod encounter;
pub use encounter::{
    EncounterAction, EncounterDefinition, EncounterId, EncounterView, ShiftReport, ShiftScenery,
    ShiftSites, SignalRules, SignalScore,
};
mod exertion;
pub use exertion::{ActivityContact, CharacterCondition, ConditionPolicy, ExertionStations};
mod furniture;
pub use furniture::{
    FixtureMaterial, FixtureProfile, FixtureView, FurnitureAction, FurnitureFixture,
};
mod inventory;
mod lending;
mod model;
mod neighborhood;
mod passage;
pub use passage::Passage;
mod quarter;
mod query;
mod relationships;
pub mod routines;
mod sentiment;
mod society;
mod spatial;
pub use spatial::{SpatialLayout, SpatialRoom};
mod transaction;
mod validation;
mod waterfront;
mod workshop;
mod yard;
pub use civic::{AffiliationDesk, CivicAction, CivicContent, CivicLayout, CivicStatus, CivicView};
use companion::CompanionState;
pub use companion::{
    CompanionAction, CompanionLayout, CompanionOrder, CompanionView, DialogueLine,
};
pub use cooperative::{CooperativeAction, CooperativeCharter, CooperativePhase, CooperativeView};
use district::DistrictState;
pub use district::{DistrictAction, DistrictLayout, DistrictView, Relief};
use inventory::InventoryState;
pub use inventory::{
    ContainerAccess, ContainerLayout, ContainerView, InventoryAction, InventoryLayout,
    InventoryTransfer, InventoryView, ItemLayout, ItemPlace, ItemView, SaleTerms, SaleView,
};
use lending::LendingState;
pub use lending::{LendingAction, LendingCharter, LendingView};
pub use model::*;
pub use neighborhood::{
    Activity, NeighborhoodContent, NeighborhoodLayout, NeighborhoodView, StreetResident,
};
pub use quarter::{
    QuarterContent, QuarterLayout, QuarterProject, QuarterResolution, QuarterView, Residence,
};
pub use query::*;
pub use relationships::{MemoryKind, RelationshipView, SharedMemory};
pub use sentiment::PublicSentiment;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
pub use society::{
    Aspiration, FabricationBonus, FactionPlatform, PoliticalPositions, ResidentProfile,
    SocialProfiles, Temperament,
};
use std::collections::BTreeMap;
use waterfront::WaterfrontState;
pub use waterfront::{
    FreightLayout, FreightRoute, FreightState, PumpMode, QuayAction, WaterfrontContent,
    WaterfrontLayout, WaterfrontView,
};
use workshop::WorkshopState;
pub use workshop::{WorkshopAction, WorkshopLayout, WorkshopStatus, WorkshopView};
use yard::YardState;
pub use yard::{
    CartridgeStatus, StationContact, YardAction, YardLayout, YardPoint, YardRoute, YardView,
};
pub type Result<T> = std::result::Result<T, String>;
pub const SCHEMA: u32 = 1;
pub const RULES: &str = "m0-daily-1-splitmix64";
pub const MAX_DAYS: u64 = 10_000;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct World {
    schema: u32,
    rules: String,
    scenario: Scenario,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    interiors: BTreeMap<PersonId, String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    routines: Option<routines::Clock>,
    seed: u64,
    rng: u64,
    tick: u64,
    next_command: u64,
    next_event: u32,
    people: BTreeMap<PersonId, Person>,
    organizations: BTreeMap<OrgId, Organization>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    registry: BTreeMap<OrgId, RegistryEntry>,
    locations: BTreeMap<LocationId, Location>,
    institutions: BTreeMap<InstitutionId, Institution>,
    shipments: Vec<Shipment>,
    opportunity: Option<Opportunity>,
    events: Vec<Event>,
    claims: Vec<Claim>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    review: Option<aftermath::Review>,
    history: HistoryIndex,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    social_experience: BTreeMap<PersonId, relationships::SocialExperience>,
    accepted: Vec<Accepted>,
    produced: u64,
    consumed: u64,
    initial_stock: u64,
    initial_money: u64,
    #[serde(default, skip_serializing_if = "std::collections::BTreeSet::is_empty")]
    broken_furniture: std::collections::BTreeSet<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    conditions: BTreeMap<PersonId, CharacterCondition>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    yard: Option<YardState>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    district: Option<DistrictState>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    workshop: Option<WorkshopState>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    companion: Option<CompanionState>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    waterfront: Option<WaterfrontState>,
    // Absent in pre-binding sessions and autonomous observer runs.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    player_character: Option<PersonId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    inventory: Option<InventoryState>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    lending_office: Option<LendingState>,
}

struct LocalOutcome {
    kind: EventKind,
    location: LocationId,
    institutions: Vec<InstitutionId>,
    causes: Vec<EventId>,
}

impl Scenario {
    pub fn parse(text: &str) -> Result<Self> {
        let scenario: Self = toml::from_str(text).map_err(|e| format!("scenario: {e}"))?;
        scenario.validate()?;
        Ok(scenario)
    }

    pub fn with_waterfront(mut self, content: WaterfrontContent) -> Result<Self> {
        if self.waterfront.is_some() {
            return Err("waterfront already configured".into());
        }
        for institution in [&content.pump_house, &content.market_cistern] {
            let officer = self
                .people
                .iter_mut()
                .find(|p| p.id == institution.officer)
                .ok_or("waterfront officer unavailable")?;
            if officer.employment.is_some() {
                return Err("waterfront officer already employed".into());
            }
            officer.employment = Some(institution.id);
            officer.location = content.quay.id;
        }
        self.waterfront = Some(content.layout);
        self.locations.push(content.quay);
        self.institutions
            .extend([content.pump_house, content.market_cistern]);
        self.validate()?;
        Ok(self)
    }

    pub fn with_civic(mut self, content: CivicContent) -> Result<Self> {
        if self.civic.is_some() {
            return Err("civic plaza already configured".into());
        }
        let convenor = self
            .people
            .iter_mut()
            .find(|p| p.id == content.layout.convenor)
            .ok_or("missing civic convenor")?;
        if convenor.employment.is_some() {
            return Err("civic convenor already employed".into());
        }
        convenor.employment = Some(content.office.id);
        convenor.location = content.plaza.id;
        self.civic = Some(content.layout);
        self.locations.push(content.plaza);
        self.institutions.push(content.office);
        self.validate()?;
        Ok(self)
    }

    pub fn with_companion(mut self, companion: CompanionLayout) -> Result<Self> {
        self.companion = Some(companion);
        self.validate()?;
        Ok(self)
    }

    pub fn with_workshop(mut self, workshop: WorkshopLayout) -> Result<Self> {
        self.workshop = Some(workshop);
        self.validate()?;
        Ok(self)
    }

    pub fn with_neighborhood(mut self, content: NeighborhoodContent) -> Result<Self> {
        if self.neighborhood.is_some() {
            return Err("neighborhood already configured".into());
        }
        self.neighborhood = Some(content.layout);
        self.people.extend(content.residents);
        self.validate()?;
        Ok(self)
    }

    pub fn with_district(mut self, district: DistrictLayout) -> Result<Self> {
        self.district = Some(district);
        self.validate()?;
        Ok(self)
    }

    pub fn with_yard(mut self, yard: YardLayout) -> Result<Self> {
        self.yard = Some(yard);
        self.validate()?;
        Ok(self)
    }
}
impl World {
    pub fn new(mut scenario: Scenario, seed: u64) -> Result<Self> {
        scenario.validate()?;
        scenario.charters.sort_by_key(|c| c.organization.id);
        scenario.people.sort_by_key(|p| p.id);
        scenario.organizations.sort_by_key(|o| o.id);
        scenario.locations.sort_by_key(|l| l.id);
        scenario.institutions.sort_by_key(|i| i.id);
        if let Some(profiles) = &mut scenario.social_profiles {
            profiles.residents.sort_by_key(|profile| profile.person);
            profiles
                .platforms
                .sort_by_key(|platform| platform.organization);
        }
        if let Some(quarter) = &mut scenario.quarter {
            quarter.homes.sort_by_key(|home| home.resident);
            for home in &mut quarter.homes {
                home.rest_days.sort_unstable();
            }
        }
        if let Some(inventory) = &mut scenario.inventory {
            inventory.containers.sort_by_key(|container| container.id);
            inventory.items.sort_by_key(|item| item.id);
        }
        let mut world = Self {
            schema: SCHEMA,
            player_character: None,
            inventory: scenario.inventory.as_ref().map(InventoryState::new),
            lending_office: scenario
                .lending_charter
                .as_ref()
                .map(|_| LendingState::default()),
            rules: RULES.into(),
            scenario: scenario.clone(),
            interiors: BTreeMap::new(),
            routines: None,
            seed,
            rng: seed,
            tick: 0,
            broken_furniture: Default::default(),
            next_command: 1,
            registry: BTreeMap::new(),
            next_event: 1,
            people: scenario.people.iter().map(|p| (p.id, p.clone())).collect(),
            organizations: scenario
                .organizations
                .iter()
                .map(|o| (o.id, o.clone()))
                .collect(),
            locations: scenario
                .locations
                .iter()
                .map(|l| (l.id, l.clone()))
                .collect(),
            institutions: scenario
                .institutions
                .iter()
                .map(|i| (i.id, i.clone()))
                .collect(),
            shipments: vec![],
            opportunity: None,
            events: vec![],
            claims: vec![],
            review: None,
            history: HistoryIndex::default(),
            social_experience: BTreeMap::new(),
            accepted: vec![],
            produced: 0,
            consumed: 0,
            initial_stock: checked_sum(
                scenario
                    .institutions
                    .iter()
                    .filter(|i| !i.kind.stores_water())
                    .map(|i| i.stock),
            )?,
            waterfront: scenario
                .waterfront
                .as_ref()
                .map(|_| WaterfrontState::default()),
            yard: scenario.yard.as_ref().map(YardState::new),
            district: scenario.district.as_ref().map(|_| DistrictState::default()),
            workshop: scenario.workshop.as_ref().map(WorkshopState::new),
            companion: scenario
                .companion
                .as_ref()
                .map(|_| CompanionState::default()),
            conditions: BTreeMap::new(),
            initial_money: checked_sum(
                scenario.people.iter().map(|p| p.balance).chain(
                    scenario
                        .workshop
                        .iter()
                        .map(|layout| layout.opening_payroll),
                ),
            )?,
        };
        world.emit(
            EventKind::Founded,
            vec![],
            LocationId(1),
            vec![],
            vec![],
            vec![],
            Audience::Public,
        )?;
        if world.district.is_some() {
            world.open_clinic_opportunity()?;
        }
        world.start_routines()?;
        world.validate_projections()?;
        Ok(world)
    }
    /// Resolve the local controller, including the legacy protagonist before binding.
    pub fn player_controller(&self) -> Controller {
        Controller {
            character: self.player_character.unwrap_or(self.scenario.neutral_actor),
        }
    }

    /// Claim the local protagonist at the current tick. Repeated calls leave an existing
    /// binding intact. Recording the input keeps earlier autonomous decisions replayable.
    pub fn bind_local_player(&mut self) -> Result<()> {
        if self.player_character.is_none() {
            let controller = self.player_controller();
            self.submit(
                controller,
                Envelope {
                    id: self.next_command_id(),
                    actor: controller.character,
                    command: Command::BindPlayer {
                        character: controller.character,
                    },
                },
            )?;
        }
        Ok(())
    }

    pub fn tick(&self) -> u64 {
        self.tick
    }
    pub fn next_command_id(&self) -> u64 {
        self.next_command
    }
    pub fn events(&self) -> &[Event] {
        &self.events
    }
    pub fn institutions(&self) -> &BTreeMap<InstitutionId, Institution> {
        &self.institutions
    }
    pub fn locations(&self) -> &BTreeMap<LocationId, Location> {
        &self.locations
    }
    pub fn people(&self) -> &BTreeMap<PersonId, Person> {
        &self.people
    }
    pub fn claims(&self) -> &[Claim] {
        &self.claims
    }
    pub fn opportunity(&self) -> &Option<Opportunity> {
        &self.opportunity
    }
    pub fn shipments(&self) -> &[Shipment] {
        &self.shipments
    }
    pub fn resource_totals(&self) -> (u64, u64, u64) {
        (self.initial_stock, self.produced, self.consumed)
    }
    /// Canonical v1: compact serde JSON of this versioned struct; maps are ordered.
    pub fn canonical_bytes(&self) -> Result<Vec<u8>> {
        serde_json::to_vec(self).map_err(|e| e.to_string())
    }
    pub fn digest(&self) -> Result<String> {
        Ok(format!("{:x}", Sha256::digest(self.canonical_bytes()?)))
    }
    pub fn content_digest(&self) -> Result<String> {
        Ok(format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&self.scenario).map_err(|e| e.to_string())?)
        ))
    }
    pub fn from_snapshot(bytes: &[u8]) -> Result<Self> {
        let value: serde_json::Value =
            serde_json::from_slice(bytes).map_err(|e| format!("snapshot: {e}"))?;
        if value.get("schema").and_then(|v| v.as_u64()) != Some(u64::from(SCHEMA)) {
            return Err("unsupported snapshot schema".into());
        }
        let w: Self = serde_json::from_value(value).map_err(|e| format!("snapshot: {e}"))?;
        w.validate()?;
        Ok(w)
    }
    /// Only accepted external inputs are replayed; autonomous actions regenerate through the same rules.
    pub fn replay(&self) -> Result<Self> {
        let mut replay = Self::new(self.scenario.clone(), self.seed)?;
        for entry in self
            .accepted
            .iter()
            .filter(|a| a.origin == Origin::External)
        {
            // Same-day floor samples already have a validating transaction.
            // Avoid staging and scanning the same history for a zero-day skip.
            if entry.tick != replay.tick {
                replay.advance(
                    entry
                        .tick
                        .checked_sub(replay.tick)
                        .ok_or("unordered input log")?,
                )?;
            }
            if let Command::RoutineStep(frame) = &entry.envelope.command {
                replay.step_routines(frame.clone())?;
                continue;
            }
            replay.submit(
                Controller {
                    character: entry.envelope.actor,
                },
                entry.envelope.clone(),
            )?;
        }
        if self.tick != replay.tick {
            replay.advance(
                self.tick
                    .checked_sub(replay.tick)
                    .ok_or("input after final tick")?,
            )?;
        }
        if replay != *self {
            return Err("replay diverged from snapshot (state or event stream)".into());
        }
        Ok(replay)
    }
    pub fn submit(&mut self, controller: Controller, envelope: Envelope) -> Result<Receipt> {
        if controller.character != envelope.actor {
            return Err("controller does not control actor".into());
        }
        self.transact(envelope, Origin::External)
    }
    fn transact(&mut self, envelope: Envelope, origin: Origin) -> Result<Receipt> {
        self.stage(|world| world.apply(envelope, origin))
    }
    fn apply(&mut self, envelope: Envelope, origin: Origin) -> Result<Receipt> {
        if envelope.id != self.next_command {
            return Err("duplicate or out-of-order command ID".into());
        }
        let actor = self
            .people
            .get(&envelope.actor)
            .ok_or("actor unavailable")?
            .clone();
        if !actor.active {
            return Err("actor unavailable".into());
        }
        if origin == Origin::Autonomous
            && self.player_character == Some(actor.id)
            && matches!(
                envelope.command,
                Command::Join { .. } | Command::Leave { .. }
            )
        {
            return Err("only the controlling player can change this actor's affiliations".into());
        }
        let mut people = vec![actor.id];
        let mut institutions = vec![];
        let mut organizations = vec![];
        let mut location = actor.location;
        let mut audience = Audience::Public;
        let mut causes = vec![];
        let resident_spaces = self.resident_spaces(&envelope);
        self.check_space(&self.interiors, &envelope, &resident_spaces)?;
        if matches!(envelope.command,Command::Transfer{recipient,..} if !resident_spaces.is_empty() && self.space(actor.id)!=self.space(recipient))
        {
            return Err("transfer requires actors in the same space".into());
        }
        let kind = match envelope.command.clone() {
            Command::RoutineStep(_) => return Err("use the district clock".into()),
            Command::Passage(sample) => {
                if origin != Origin::External || self.player_character != Some(actor.id) {
                    return Err("unavailable passage".into());
                }
                let mover = self.passage_mover(actor.id, &sample)?;
                if sample.follower && self.follower(actor.id) != Some(mover) {
                    return Err("companion is not following".into());
                }
                let map = self.scenario.spatial.as_ref().ok_or("missing district")?;
                let end = map.pass(&mut self.interiors, mover, &sample)?;
                if map.site(&end.space) != Some(map.district) && self.follower(actor.id).is_some() {
                    return Err("Ask Neri to wait at the slip first.".into());
                }
                if let Some(agent) = self
                    .routines
                    .as_mut()
                    .and_then(|c| c.agents.get_mut(&mover))
                {
                    agent.position = end.clone();
                }
                if sample.follower {
                    people.push(mover);
                }
                location = map.district;
                audience = Audience::Restricted(people.iter().copied().collect());
                EventKind::SpaceEntered {
                    connection: sample.connection,
                    destination: end.space.clone(),
                }
            }
            Command::Cross {
                connection,
                destination,
                at,
            }
            | Command::CrossTogether {
                connection,
                destination,
                at,
                ..
            } => {
                let follower = self.party_contact(&envelope.command)?;
                if self.follower(actor.id) != follower.map(|p| p.0) {
                    return Err("check the companion order".into());
                }
                if let Some((id, _)) = follower {
                    people.push(id);
                }
                let layout = self
                    .scenario
                    .spatial
                    .as_ref()
                    .ok_or("no local connections")?;
                let landing = layout.cross(
                    &mut self.interiors,
                    actor.id,
                    self.player_character,
                    origin,
                    &connection,
                    &destination,
                    at,
                    follower,
                )?;
                location = layout.district;
                if let Some(agent) = self
                    .routines
                    .as_mut()
                    .and_then(|c| c.agents.get_mut(&actor.id))
                {
                    agent.position = landing.clone();
                }
                audience = Audience::Restricted(people.iter().copied().collect());
                EventKind::SpaceEntered {
                    connection,
                    destination,
                }
            }
            Command::Association {
                organization,
                action,
            } => {
                self.association_action(organization, &actor, action)?;
                people = action.participants(actor.id);
                organizations.push(organization);
                EventKind::AssociationChanged { action }
            }
            Command::BindPlayer { character } => {
                if origin != Origin::External
                    || actor.id != self.player_controller().character
                    || self.player_character == Some(character)
                    || self
                        .people
                        .get(&character)
                        .is_none_or(|person| !person.active)
                {
                    return Err("local player assignment unavailable".into());
                }
                if let Some(layout) = &self.scenario.spatial {
                    layout.handover(&mut self.interiors, character, &resident_spaces);
                }
                self.player_character = Some(character);
                if character != actor.id {
                    people.push(character);
                }
                audience = Audience::Restricted(people.iter().copied().collect());
                EventKind::PlayerControlBound
            }

            Command::Encounter {
                encounter,
                action,
                at,
            } => {
                let (helper, partner, previous) =
                    self.encounter_contact(&actor, encounter, action, at)?;
                let def = self
                    .scenario
                    .encounters
                    .iter()
                    .find(|d| d.id == encounter)
                    .ok_or("missing incident")?;
                if action != EncounterAction::Discover {
                    location = def.location;
                    people.push(helper);
                    people.extend(partner);
                }
                if action == EncounterAction::Begin && def.shift.is_some() {
                    self.inventory
                        .as_mut()
                        .ok_or("missing inventory")?
                        .issue_shift(def, actor.id)?;
                }
                if let Some(rules) = self.scenario.consequences()
                    && rules.encounter == encounter
                    && matches!(action, EncounterAction::Escaped | EncounterAction::Overrun)
                {
                    organizations.push(rules.curfew_authority);
                }
                self.record_incident_effort(action, actor.id, encounter)?;
                causes.extend(previous);
                audience = Audience::Restricted(people.iter().copied().collect());
                EventKind::EncounterChanged { encounter, action }
            }
            Command::ActivityContact { action, at } => {
                self.exertion_contact(&actor, action, at)?;
                audience = Audience::Restricted([actor.id].into());
                EventKind::ExertionChanged { action }
            }
            Command::Furniture { id, action, at } => {
                self.check_fixture_source(&id, actor.id, action)?;
                location = self
                    .local_site(actor.id)
                    .ok_or("unknown fixture location")?;
                self.change_furniture(location, &id, action, at)?;
                audience = self.fixture_audience(&id, actor.id);
                EventKind::FurnitureChanged { id, action }
            }
            Command::Quay { action, at } => {
                let outcome = self.apply_quay(&actor, action, at)?;
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                outcome.kind
            }
            Command::Civic { action, at } => {
                let outcome =
                    self.apply_civic(&actor, action, at, &mut people, &mut organizations)?;
                if action == CivicAction::GiveAccount {
                    audience = Audience::Restricted(people.iter().copied().collect());
                }
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                outcome.kind
            }
            Command::QuarterBallot { project, at } => {
                let outcome = self.quarter_ballot(&actor, project, at, origin)?;
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                audience = Audience::Restricted([actor.id].into());
                outcome.kind
            }
            Command::Inventory { transfer, at } => {
                let (site, sale) = self.transfer_item(actor.id, transfer, at)?;
                location = site;
                let event = if let Some(sale) = sale {
                    people.push(sale.merchant);
                    EventKind::StockPurchased { transfer, sale }
                } else {
                    EventKind::InventoryMoved { transfer }
                };
                audience = Audience::Restricted(people.iter().copied().collect());
                event
            }
            Command::LendingOffice { office, action, at } => {
                let charter = self.lending_plan(office)?.clone();
                if let Some(state) = &self.lending_office {
                    people.extend(
                        state.counterpart(
                            action,
                            self.scenario
                                .social_profiles
                                .as_ref()
                                .is_some_and(|s| s.version >= 2),
                        ),
                    );
                }
                causes = self.lending_action(&charter, actor.id, action, at, origin)?;
                location = charter.location;
                organizations.push(charter.organization);
                EventKind::LendingOfficeChanged { office, action }
            }
            Command::Cooperative { action, at } => {
                let charter = self
                    .scenario
                    .cooperative_charter
                    .clone()
                    .ok_or("cooperative registry unavailable")?;
                let outcome = self.apply_cooperative(&charter, &actor, action, at, origin)?;
                location = outcome.location;
                organizations.push(charter.organization.id);
                causes = outcome.causes;
                outcome.kind
            }
            Command::Companion { action, at, peer } => {
                let outcome = self.apply_companion(&actor, action, at, peer)?;
                people.push(
                    self.scenario
                        .companion
                        .as_ref()
                        .ok_or("companion unavailable")?
                        .resident,
                );
                if matches!(
                    outcome.kind,
                    EventKind::CompanionOrderChanged { .. } | EventKind::ParcelHanded { .. }
                ) {
                    audience = Audience::Restricted(people.iter().copied().collect());
                }
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                outcome.kind
            }
            Command::Workshop { action, at } => {
                let outcome = self.apply_workshop(&actor, action, at)?;
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                organizations.push(self.institutions[&self.scenario.factory].operator);
                outcome.kind
            }
            Command::District { action, at } => {
                let outcome = self.apply_district(&actor, action, at)?;
                location = outcome.location;
                institutions = outcome.institutions;
                causes = outcome.causes;
                outcome.kind
            }
            Command::Yard { action, at } => {
                let layout = self
                    .scenario
                    .yard
                    .as_ref()
                    .ok_or("service yard unavailable")?;
                audience = self
                    .yard
                    .as_mut()
                    .ok_or("service yard unavailable")?
                    .apply(layout, &actor, action, at)?;
                EventKind::YardInteraction { action }
            }
            Command::Join { organization } => {
                organizations.push(organization);
                self.change_membership(&actor, organization, true)?
            }
            Command::Leave { organization } => {
                organizations.push(organization);
                self.change_membership(&actor, organization, false)?
            }
            Command::Transfer { recipient, amount } => {
                let other = self.people.get(&recipient).ok_or("recipient unavailable")?;
                if other.location != actor.location {
                    return Err("transfer unavailable (requires active co-located actors and sufficient funds)".into());
                }
                self.move_credits(actor.id, recipient, amount)?;
                people.push(recipient);
                EventKind::MoneyTransferred { amount }
            }
            Command::Dispatch {
                source,
                destination,
                amount,
            } => {
                let src = self
                    .institutions
                    .get(&source)
                    .ok_or("shipment unavailable")?
                    .clone();
                let dst = self
                    .institutions
                    .get(&destination)
                    .ok_or("shipment unavailable")?;
                if src.kind == InstitutionKind::CivicOffice
                    || src.kind.stores_water()
                    || dst.kind.stores_water()
                    || source == destination
                    || amount == 0
                    || src.officer != actor.id
                    || src.location != actor.location
                    || src.stock < amount
                    || !actor.memberships.contains(&src.operator)
                    || src.owner != dst.owner
                {
                    return Err(
                        "shipment unavailable (requires local officer, common owner, and stock)"
                            .into(),
                    );
                }
                institutions.extend([source, destination]);
                organizations.push(src.owner);
                location = src.location;
                self.schedule_shipment(source, destination, amount, actor.id)?
            }
            Command::Appoint {
                institution,
                successor,
            } => {
                let i = self
                    .institutions
                    .get(&institution)
                    .ok_or("appointment unavailable")?;
                let next = self
                    .people
                    .get(&successor)
                    .ok_or("appointment unavailable")?;
                if i.kind == InstitutionKind::CivicOffice
                    || i.officer != actor.id
                    || successor == actor.id
                    || !next.active
                    || !next.memberships.contains(&i.operator)
                    || next.employment != Some(institution)
                {
                    return Err(
                        "appointment unavailable (requires officer and eligible employee)".into(),
                    );
                }
                location = i.location;
                organizations.push(i.operator);
                self.institutions
                    .get_mut(&institution)
                    .ok_or("appointment unavailable")?
                    .officer = successor;
                people.push(successor);
                institutions.push(institution);
                EventKind::Appointed
            }
        };
        let delivered = matches!(kind, EventKind::ParcelDelivered { .. });
        let event = self.emit(
            kind,
            people,
            location,
            institutions,
            organizations,
            causes,
            audience,
        )?;
        if matches!(
            envelope.command,
            Command::Civic {
                action: CivicAction::GiveAccount,
                ..
            }
        ) {
            self.record_volunteered_account(event)?;
        }
        if delivered {
            self.resolve_clinic_opportunity(event)?;
        }
        self.next_command = self
            .next_command
            .checked_add(1)
            .ok_or("command allocator exhausted")?;
        if matches!(
            envelope.command,
            Command::Appoint { .. }
                | Command::BindPlayer { .. }
                | Command::District { .. }
                | Command::Companion { .. }
                | Command::ActivityContact { .. }
                | Command::Dispatch { .. }
        ) || (origin == Origin::External
            && matches!(envelope.command, Command::Inventory { .. }))
        {
            self.reconsider_routines()?;
        }
        let id = envelope.id;
        self.accepted.push(Accepted {
            tick: self.tick,
            origin,
            envelope,
            resident_spaces,
        });
        Ok(Receipt { command: id, event })
    }
    pub(crate) fn move_credits(
        &mut self,
        payer: PersonId,
        payee: PersonId,
        amount: u64,
    ) -> Result<()> {
        let sender = self.people.get(&payer).ok_or("payer unavailable")?;
        let receiver = self.people.get(&payee).ok_or("recipient unavailable")?;
        if payer == payee
            || !sender.active
            || !receiver.active
            || amount == 0
            || sender.balance < amount
        {
            return Err(
                "payment unavailable (requires distinct active actors and sufficient funds)".into(),
            );
        }
        let balance = receiver
            .balance
            .checked_add(amount)
            .ok_or("balance overflow")?;
        self.people
            .get_mut(&payee)
            .ok_or("recipient unavailable")?
            .balance = balance;
        self.people
            .get_mut(&payer)
            .ok_or("payer unavailable")?
            .balance -= amount;
        Ok(())
    }

    pub fn advance(&mut self, days: u64) -> Result<()> {
        if days > MAX_DAYS || self.tick.checked_add(days).is_none_or(|t| t > MAX_DAYS) {
            return Err(format!("campaign limit is {MAX_DAYS} days"));
        }
        // Daily autonomous commands, RNG and allocators participate in the same transaction.
        self.stage(|world| {
            for _ in 0..days {
                world.day()?;
            }
            Ok(())
        })
    }
    fn day(&mut self) -> Result<()> {
        let attendance = self.finish_routines()?;
        let day_events_start = self.events.len();
        self.tick = self.tick.checked_add(1).ok_or("clock overflow")?;
        // Phase 1: scheduled transport, including the authored fictional delay.
        // An actual in-transit delivery is delayed before arrivals. Only witnesses know its cause.
        if self.tick == self.scenario.incident_day && !self.shipments.is_empty() {
            let misplaced = self.random().is_multiple_of(2);
            let source = self.scenario.incident_source;
            let dispatch = self.shipments[0].dispatch;
            self.shipments[0].arrival = self.shipments[0]
                .arrival
                .checked_add(1)
                .ok_or("arrival overflow")?;
            let event = self.emit(
                EventKind::SupplyIncident { misplaced },
                vec![source],
                self.scenario.incident_location,
                vec![self.scenario.clinic],
                vec![],
                vec![dispatch],
                Audience::Restricted([source].into()),
            )?;
            self.claims.push(Claim {
                subject: "clinic delivery delay".into(),
                assertion: "The consignment was misplaced at the yard.".into(),
                source,
                tick: self.tick,
                confidence: 70,
                about: event,
                audience: Audience::Public,
            });
            self.claims.push(Claim {
                subject: "clinic delivery delay".into(),
                assertion: "The consignment was not misplaced; dispatch was delayed.".into(),
                source: self.scenario.courier,
                tick: self.tick,
                confidence: 65,
                about: event,
                audience: Audience::Restricted([self.scenario.courier].into()),
            });
        }
        let pending = std::mem::take(&mut self.shipments);
        for shipment in pending {
            if shipment.arrival == self.tick {
                let dst = self
                    .institutions
                    .get_mut(&shipment.destination)
                    .ok_or("missing destination")?;
                dst.stock = dst
                    .stock
                    .checked_add(shipment.amount)
                    .ok_or("stock overflow")?;
                let loc = dst.location;
                self.emit(
                    EventKind::ShipmentArrived {
                        amount: shipment.amount,
                    },
                    vec![shipment.courier],
                    loc,
                    vec![shipment.destination],
                    vec![],
                    vec![shipment.dispatch],
                    Audience::Public,
                )?;
            } else {
                self.shipments.push(shipment);
            }
        }
        // Phase 2: employment is distinct from membership; service consumes real supply.
        let factory = self.scenario.factory;
        let (crew, clinic_staff) =
            attendance.unwrap_or_else(|| (self.staff(factory), self.staff(self.scenario.clinic)));
        if !crew.is_empty() {
            let amount = self
                .scenario
                .production_per_day
                .checked_add(self.fabrication_bonus(&crew))
                .ok_or("production overflow")?;
            let f = self
                .institutions
                .get_mut(&factory)
                .ok_or("missing factory")?;
            f.stock = f.stock.checked_add(amount).ok_or("stock overflow")?;
            self.produced = self
                .produced
                .checked_add(amount)
                .ok_or("production overflow")?;
            let loc = f.location;
            self.emit(
                EventKind::Produced { amount },
                crew,
                loc,
                vec![factory],
                vec![],
                vec![],
                Audience::Public,
            )?;
        }
        let clinic = self.scenario.clinic;
        if !clinic_staff.is_empty() {
            let c = self.institutions.get_mut(&clinic).ok_or("missing clinic")?;
            let consumed = c.stock.min(self.scenario.service_per_day);
            let loc = c.location;
            c.stock -= consumed;
            self.consumed = self
                .consumed
                .checked_add(consumed)
                .ok_or("consumption overflow")?;
            let l = self
                .locations
                .get_mut(&loc)
                .ok_or("missing clinic location")?;
            let before = l.welfare;
            l.welfare = if consumed > 0 {
                l.welfare.saturating_add(2).min(100)
            } else {
                l.welfare.saturating_sub(1)
            };
            if consumed > 0 {
                self.emit(
                    EventKind::Service {
                        consumed,
                        welfare_before: before,
                        welfare_after: self.locations[&loc].welfare,
                    },
                    clinic_staff,
                    loc,
                    vec![clinic],
                    vec![],
                    vec![],
                    Audience::Public,
                )?;
            }
        }
        self.waterfront_day()?;
        self.quarter_day()?;
        self.review_day()?;
        self.update_public_sentiment(day_events_start)?;
        self.lending_day()?;
        self.cooperative_day()?;
        self.association_day()?;
        self.advance_crew_routes()?;
        // Phase 3: deterministic NPC decisions, stable ID order, using the command gateway.
        if self.tick.is_multiple_of(self.scenario.membership_period) {
            let people: Vec<_> = self
                .people
                .values()
                .filter(|p| p.active && self.player_character != Some(p.id))
                .map(|p| p.id)
                .collect();
            for id in people {
                let Some(command) = self.affiliation_intent(id) else {
                    continue;
                };
                self.apply(
                    Envelope {
                        id: self.next_command,
                        actor: id,
                        command,
                    },
                    Origin::Autonomous,
                )?;
            }
        }
        // Phase 4: authored abstract control transition, independent of popular support and ownership.
        if self.tick == self.scenario.control_day {
            let ids: Vec<_> = self.locations.keys().copied().collect();
            for id in ids {
                let l = self.locations.get_mut(&id).ok_or("missing location")?;
                let before = l.controller;
                l.controller = l.successor;
                let after = l.controller;
                if before == after {
                    continue;
                }
                self.emit(
                    EventKind::ControlChanged { before, after },
                    vec![],
                    id,
                    vec![],
                    vec![before, after],
                    vec![],
                    Audience::Public,
                )?;
            }
        }
        // A single clinic opportunity links to the first actual arrival.
        self.open_clinic_opportunity()?;
        let arrival = self
            .events
            .iter()
            .rev()
            .take_while(|e| e.tick == self.tick)
            .find(|e| {
                matches!(e.kind, EventKind::ShipmentArrived { .. })
                    && e.institutions.contains(&clinic)
            })
            .map(|e| e.id);
        if let Some(arrival) = arrival {
            self.resolve_clinic_opportunity(arrival)?;
        }
        // Standing delegated logistics continues after the one-time opportunity is resolved.
        let awaiting_courier = self.scenario.district.as_ref().is_some_and(|layout| {
            self.tick < layout.courier_day
                && matches!(self.opportunity, Some(Opportunity::Open { .. }))
        });
        if !awaiting_courier
            && self.institutions[&clinic].stock < self.scenario.service_per_day
            && !self.shipments.iter().any(|s| s.destination == clinic)
        {
            let courier = self.institutions[&factory].officer;
            let amount = self.institutions[&factory]
                .stock
                .min(self.scenario.service_per_day.saturating_mul(4));
            let command = Command::Dispatch {
                source: factory,
                destination: clinic,
                amount,
            };
            let employee = &self.people[&courier];
            if amount > 0
                && employee.active
                && employee.location == self.institutions[&factory].location
            {
                self.apply(
                    Envelope {
                        id: self.next_command,
                        actor: courier,
                        command,
                    },
                    Origin::Autonomous,
                )?;
            }
        }
        self.start_routines()
    }
    fn open_clinic_opportunity(&mut self) -> Result<()> {
        let clinic = self.scenario.clinic;
        let c = &self.institutions[&clinic];
        if self.opportunity.is_none() && c.stock < self.scenario.service_per_day {
            let cause = self.emit(
                EventKind::OpportunityOpened,
                vec![],
                c.location,
                vec![clinic],
                vec![],
                vec![],
                Audience::Public,
            )?;
            self.opportunity = Some(Opportunity::Open { cause });
        }
        Ok(())
    }

    fn resolve_clinic_opportunity(&mut self, arrival: EventId) -> Result<()> {
        if let Some(Opportunity::Open { cause }) = self.opportunity {
            let clinic = self.scenario.clinic;
            let resolution = self.emit(
                EventKind::OpportunityResolved,
                vec![],
                self.institutions[&clinic].location,
                vec![clinic],
                vec![],
                vec![cause, arrival],
                Audience::Public,
            )?;
            self.opportunity = Some(Opportunity::Resolved { cause, resolution });
        }
        Ok(())
    }

    fn schedule_shipment(
        &mut self,
        source: InstitutionId,
        destination: InstitutionId,
        amount: u64,
        courier: PersonId,
    ) -> Result<EventKind> {
        let arrival = self
            .tick
            .checked_add(self.scenario.shipment_days)
            .ok_or("clock overflow")?;
        self.check_stock_capacity(destination, amount)?;
        self.institutions
            .get_mut(&source)
            .ok_or("shipment source unavailable")?
            .withdraw_supplies(amount)?;
        self.shipments.push(Shipment {
            source,
            destination,
            amount,
            arrival,
            dispatch: EventId(self.next_event),
            courier,
        });
        Ok(EventKind::ShipmentDispatched { amount, arrival })
    }

    fn check_stock_capacity(&self, destination: InstitutionId, amount: u64) -> Result<()> {
        let inbound = checked_sum(
            self.shipments
                .iter()
                .filter(|s| s.destination == destination)
                .map(|s| s.amount),
        )?;
        self.institutions[&destination]
            .stock
            .checked_add(inbound)
            .and_then(|n| n.checked_add(amount))
            .ok_or("destination capacity overflow")?;
        Ok(())
    }

    fn available_employee(&self, p: &Person, id: InstitutionId) -> bool {
        p.active
            && self
                .character_condition(p.id)
                .is_none_or(|c| !c.impairment && c.fatigue < 90)
            && self.works_today(p)
            && !self.is_accompanying(p.id)
            && p.employment == Some(id)
            && p.location == self.institutions[&id].location
    }
    fn staff(&self, id: InstitutionId) -> Vec<PersonId> {
        self.people
            .values()
            .filter(|p| self.available_employee(p, id))
            .map(|p| p.id)
            .collect()
    }
    fn has_staff(&self, id: InstitutionId) -> bool {
        self.staff(id).into_iter().any(|person| {
            self.routine(person).is_none_or(|a| {
                a.performing
                    && a.task.is_some_and(|t| {
                        matches!(
                            t.place,
                            routines::Place::Reception | routines::Place::Treatment
                        )
                    })
            })
        })
    }
    /// SplitMix64 v1, specified wrapping arithmetic; serialized state, no platform entropy.
    fn random(&mut self) -> u64 {
        self.rng = self.rng.wrapping_add(0x9e3779b97f4a7c15);
        let mut z = self.rng;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
        z ^ (z >> 31)
    }
    #[allow(clippy::too_many_arguments)]
    fn emit(
        &mut self,
        kind: EventKind,
        participants: Vec<PersonId>,
        location: LocationId,
        institutions: Vec<InstitutionId>,
        organizations: Vec<OrgId>,
        causes: Vec<EventId>,
        audience: Audience,
    ) -> Result<EventId> {
        let id = EventId(self.next_event);
        self.next_event = self
            .next_event
            .checked_add(1)
            .ok_or("event allocator exhausted")?;
        let mut organizations = organizations;
        if let Some(rules) = &self.scenario.public_sentiment
            && rules.version == 2
            && let Some((institution, _)) = rules.outcome(&self.scenario, &kind, &institutions)
        {
            organizations.push(
                self.institutions
                    .get(&institution)
                    .ok_or("missing service operator")?
                    .operator,
            );
        }
        let event = Event {
            id,
            tick: self.tick,
            kind,
            participants,
            location,
            institutions,
            organizations,
            causes,
            audience,
        };
        if self.projects_social_state() {
            relationships::project_event(&self.scenario, &event, &mut self.social_experience);
        }
        if let Some(review) = aftermath::Review::from_outcome(&self.scenario, &event) {
            self.review = Some(review);
        }
        self.history.add(&event);
        self.events.push(event);
        Ok(id)
    }
}
fn checked_sum(mut values: impl Iterator<Item = u64>) -> Result<u64> {
    values.try_fold(0u64, |sum, n| {
        sum.checked_add(n).ok_or("quantity overflow".into())
    })
}
