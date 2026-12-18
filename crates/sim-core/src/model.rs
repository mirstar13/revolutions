use crate::district::{DistrictAction, DistrictLayout};
use crate::yard::{YardAction, YardLayout, YardPoint};
use crate::{CivicAction, CivicLayout};
use crate::{CompanionAction, CompanionLayout};
use crate::{NeighborhoodLayout, WorkshopAction, WorkshopLayout};
use crate::{QuayAction, WaterfrontLayout};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

macro_rules! id {
    ($($name:ident),+) => {$ (
        #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
        #[serde(transparent)]
        pub struct $name(pub u32);
    )+};
}
id!(PersonId, OrgId, LocationId, InstitutionId, EventId);
id!(ItemId, ContainerId, OfficeId);

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Organization {
    pub id: OrgId,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub appearance: Option<FactionAppearance>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FactionAppearance {
    pub color_rgb: [u8; 3],
    pub emblem: String,
}
impl FactionAppearance {
    pub(crate) fn valid(&self) -> bool {
        !self.emblem.trim().is_empty()
            && self.emblem.chars().count() <= 3
            && !self.emblem.chars().any(char::is_control)
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Person {
    pub id: PersonId,
    pub name: String,
    pub location: LocationId,
    pub active: bool,
    pub balance: u64,
    pub memberships: BTreeSet<OrgId>,
    pub employment: Option<InstitutionId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shift_offset: Option<u8>,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PoliticalSupport {
    pub factions: BTreeMap<OrgId, u16>,
    pub neutral: u16,
}

// Keep the canonical v1 bytes of existing campaigns, including replay hashes.
mod support_wire {
    use super::*;
    use serde::{Deserializer, Serializer};

    pub fn serialize<S: Serializer>(
        s: &PoliticalSupport,
        serializer: S,
    ) -> Result<S::Ok, S::Error> {
        if s.factions
            .keys()
            .copied()
            .eq([OrgId(1), OrgId(2), OrgId(3)])
        {
            return [
                s.factions[&OrgId(1)],
                s.factions[&OrgId(2)],
                s.factions[&OrgId(3)],
                s.neutral,
            ]
            .serialize(serializer);
        }
        s.serialize(serializer)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<PoliticalSupport, D::Error> {
        #[derive(Deserialize)]
        #[serde(untagged, deny_unknown_fields)]
        enum Wire {
            Legacy([u16; 4]),
            Named {
                factions: BTreeMap<String, u16>,
                neutral: u16,
            },
        }
        match Wire::deserialize(d)? {
            Wire::Legacy([a, b, c, neutral]) => Ok(PoliticalSupport {
                factions: [(OrgId(1), a), (OrgId(2), b), (OrgId(3), c)].into(),
                neutral,
            }),
            Wire::Named { factions, neutral } => {
                let mut mapped = BTreeMap::new();
                for (key, value) in factions {
                    let id = key.parse::<u32>().map_err(serde::de::Error::custom)?;
                    if id.to_string() != key {
                        return Err(serde::de::Error::custom("invalid organization ID"));
                    }
                    mapped.insert(OrgId(id), value);
                }
                Ok(PoliticalSupport {
                    factions: mapped,
                    neutral,
                })
            }
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Location {
    pub id: LocationId,
    pub name: String,
    pub parent: Option<LocationId>,
    pub controller: OrgId,
    pub successor: OrgId,
    #[serde(with = "support_wire")]
    pub support: PoliticalSupport,
    pub welfare: u8,
    pub condition: u8,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum InstitutionKind {
    PumpHouse,
    MarketCistern,
    CivicOffice,
    Clinic,
    Factory,
}
impl InstitutionKind {
    pub(crate) fn stores_water(self) -> bool {
        matches!(self, Self::PumpHouse | Self::MarketCistern)
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Institution {
    pub id: InstitutionId,
    pub name: String,
    pub kind: InstitutionKind,
    pub location: LocationId,
    pub owner: OrgId,
    pub operator: OrgId,
    pub officer: PersonId,
    pub stock: u64,
}
impl Institution {
    /// Move local supply units into the caller's staged custody record.
    pub(crate) fn withdraw_supplies(&mut self, units: u64) -> crate::Result<()> {
        if self.kind.stores_water() || units == 0 {
            return Err("invalid supply withdrawal".into());
        }
        self.stock = self
            .stock
            .checked_sub(units)
            .ok_or("insufficient shipment stock")?;
        Ok(())
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Scenario {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub campaign: Option<crate::campaign::Campaign>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub spatial: Option<crate::SpatialLayout>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub encounters: Vec<crate::EncounterDefinition>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub furniture: Vec<crate::FurnitureFixture>,
    pub schema: u32,
    pub content_version: String,
    pub name: String,
    pub control_day: u64,
    pub incident_day: u64,
    pub incident_location: LocationId,
    pub incident_source: PersonId,
    pub clinic: InstitutionId,
    pub factory: InstitutionId,
    pub courier: PersonId,
    pub neutral_actor: PersonId,
    pub membership_period: u64,
    pub production_per_day: u64,
    pub service_per_day: u64,
    pub shipment_days: u64,
    pub organizations: Vec<Organization>,
    pub locations: Vec<Location>,
    pub people: Vec<Person>,
    pub institutions: Vec<Institution>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub yard: Option<YardLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub district: Option<DistrictLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub neighborhood: Option<NeighborhoodLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workshop: Option<WorkshopLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub companion: Option<CompanionLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub civic: Option<CivicLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub waterfront: Option<WaterfrontLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub social_profiles: Option<crate::SocialProfiles>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub quarter: Option<crate::QuarterLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub inventory: Option<crate::InventoryLayout>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lending_charter: Option<crate::LendingCharter>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cooperative_charter: Option<crate::CooperativeCharter>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub charters: Vec<crate::AssociationCharter>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub public_sentiment: Option<crate::PublicSentiment>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exertion: Option<crate::ExertionStations>,
}

/// The local trusted adapter binds the controller to a character; this is not remote authentication.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Controller {
    pub character: PersonId,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum Command {
    /// Recorded local physics observations. Only accepted by the clock gateway.
    RoutineStep(crate::routines::Frame),
    Passage(crate::Passage),
    CrossTogether {
        connection: String,
        destination: String,
        at: YardPoint,
        peer: YardPoint,
    },
    Cross {
        connection: String,
        destination: String,
        at: YardPoint,
    },
    Furniture {
        id: String,
        action: crate::FurnitureAction,
        at: YardPoint,
    },
    Association {
        organization: OrgId,
        action: crate::CharterAction,
    },
    Encounter {
        encounter: crate::EncounterId,
        action: crate::EncounterAction,
        at: YardPoint,
    },
    ActivityContact {
        action: crate::ActivityContact,
        at: YardPoint,
    },
    /// Trusted local session assignment, recorded at the current simulation tick.
    BindPlayer {
        character: PersonId,
    },
    Quay {
        action: QuayAction,
        at: YardPoint,
    },
    Civic {
        action: CivicAction,
        at: YardPoint,
    },
    QuarterBallot {
        project: crate::QuarterProject,
        at: YardPoint,
    },
    Inventory {
        transfer: crate::InventoryTransfer,
        at: YardPoint,
    },
    LendingOffice {
        office: OfficeId,
        action: crate::LendingAction,
        at: YardPoint,
    },
    Cooperative {
        action: crate::CooperativeAction,
        at: YardPoint,
    },
    Companion {
        action: CompanionAction,
        at: YardPoint,
        peer: YardPoint,
    },
    Workshop {
        action: WorkshopAction,
        at: YardPoint,
    },
    District {
        action: DistrictAction,
        at: YardPoint,
    },
    Yard {
        action: YardAction,
        at: YardPoint,
    },
    Join {
        organization: OrgId,
    },
    Leave {
        organization: OrgId,
    },
    Transfer {
        recipient: PersonId,
        amount: u64,
    },
    Dispatch {
        source: InstitutionId,
        destination: InstitutionId,
        amount: u64,
    },
    Appoint {
        institution: InstitutionId,
        successor: PersonId,
    },
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Envelope {
    pub id: u64,
    pub actor: PersonId,
    pub command: Command,
}
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Origin {
    External,
    Autonomous,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Accepted {
    pub tick: u64,
    pub origin: Origin,
    pub envelope: Envelope,
    /// Generated by the world for interactions with routine residents. No caller
    /// supplies this evidence. Independent replay derives and compares it.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub(crate) resident_spaces: Vec<(PersonId, String)>,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Receipt {
    pub command: u64,
    pub event: EventId,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum Entity {
    Person(PersonId),
    Organization(OrgId),
    Location(LocationId),
    Institution(InstitutionId),
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum EventKind {
    Routine {
        place: crate::routines::Place,
        position: crate::spatial::Site,
        outcome: crate::routines::Outcome,
        fatigue: u8,
    },
    FurnitureChanged {
        id: String,
        action: crate::FurnitureAction,
    },
    AssociationChanged {
        action: crate::CharterAction,
    },
    TestimonyReceived {
        encounter: crate::EncounterId,
        account: crate::Account,
    },
    IncidentInterpreted {
        perspective: crate::Perspective,
        autonomy_evidence: i8,
    },
    ReviewOpened,
    ReviewDecided {
        finding: crate::Finding,
    },
    FindingPublished {
        finding: crate::Finding,
    },
    EncounterChanged {
        encounter: crate::EncounterId,
        action: crate::EncounterAction,
    },
    ExertionChanged {
        action: crate::ActivityContact,
    },
    PlayerControlBound,
    SpaceEntered {
        connection: String,
        destination: String,
    },
    InventoryMoved {
        transfer: crate::InventoryTransfer,
    },
    StockPurchased {
        transfer: crate::InventoryTransfer,
        sale: crate::SaleTerms,
    },
    LendingOfficeChanged {
        office: OfficeId,
        action: crate::LendingAction,
    },
    LendingTermExpired {
        office: OfficeId,
        holder: PersonId,
    },
    CooperativeChanged {
        action: crate::CooperativeAction,
        phase: crate::CooperativePhase,
    },
    SupportShifted {
        organization: OrgId,
        points: i16,
    },
    QuarterBallot {
        project: crate::QuarterProject,
    },
    QuarterClosed {
        resolution: crate::QuarterResolution,
        lamps_votes: u8,
        shelves_votes: u8,
        supplies_spent: u64,
    },
    QuayInteraction {
        action: QuayAction,
    },
    QuayCrewStarted,
    QuayFreightCrewOpened,
    QuayWaterDay {
        pumped: u64,
        piped: u64,
        served: u64,
        welfare_after: u8,
    },
    CivicStewardship {
        before: PersonId,
        after: PersonId,
    },
    CompanionOrderChanged {
        action: CompanionAction,
        at: YardPoint,
    },
    ParcelHanded {
        from: PersonId,
        to: PersonId,
    },
    WorkshopClaimed,
    WorkshopPacked,
    WorkshopCompleted {
        units: u64,
        wage: u64,
    },
    WorkshopCancelled,
    ClinicBriefing,
    ParcelCollected {
        units: u64,
    },
    ParcelDelivered {
        units: u64,
    },
    YardInteraction {
        action: YardAction,
    },
    Founded,
    Joined {
        organization: OrgId,
    },
    Left {
        organization: OrgId,
    },
    MoneyTransferred {
        amount: u64,
    },
    ShipmentDispatched {
        amount: u64,
        arrival: u64,
    },
    ShipmentArrived {
        amount: u64,
    },
    Appointed,
    Produced {
        amount: u64,
    },
    Service {
        consumed: u64,
        welfare_before: u8,
        welfare_after: u8,
    },
    ControlChanged {
        before: OrgId,
        after: OrgId,
    },
    SupplyIncident {
        misplaced: bool,
    },
    OpportunityOpened,
    OpportunityResolved,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum Audience {
    Public,
    Restricted(BTreeSet<PersonId>),
}
impl Audience {
    pub fn allows(&self, actor: PersonId) -> bool {
        matches!(self, Self::Public)
            || matches!(self, Self::Restricted(ids) if ids.contains(&actor))
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Event {
    pub id: EventId,
    pub tick: u64,
    pub kind: EventKind,
    pub participants: Vec<PersonId>,
    pub location: LocationId,
    pub institutions: Vec<InstitutionId>,
    pub organizations: Vec<OrgId>,
    pub causes: Vec<EventId>,
    pub audience: Audience,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Claim {
    pub subject: String,
    pub assertion: String,
    pub source: PersonId,
    pub tick: u64,
    pub confidence: u8,
    pub about: EventId,
    pub audience: Audience,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Shipment {
    pub source: InstitutionId,
    pub destination: InstitutionId,
    pub amount: u64,
    pub arrival: u64,
    pub dispatch: EventId,
    pub courier: PersonId,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum Opportunity {
    Open { cause: EventId },
    Resolved { cause: EventId, resolution: EventId },
}
/// Persisted deterministic lookup tables; rebuilt and compared when loading.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HistoryIndex {
    pub people: BTreeMap<PersonId, Vec<EventId>>,
    pub organizations: BTreeMap<OrgId, Vec<EventId>>,
    pub locations: BTreeMap<LocationId, Vec<EventId>>,
    pub institutions: BTreeMap<InstitutionId, Vec<EventId>>,
}
impl HistoryIndex {
    pub fn add(&mut self, e: &Event) {
        for id in &e.participants {
            self.people.entry(*id).or_default().push(e.id);
        }
        for id in &e.organizations {
            self.organizations.entry(*id).or_default().push(e.id);
        }
        self.locations.entry(e.location).or_default().push(e.id);
        for id in &e.institutions {
            self.institutions.entry(*id).or_default().push(e.id);
        }
    }
    pub(crate) fn remove_last(&mut self, e: &Event) {
        fn pop<K: Ord>(map: &mut BTreeMap<K, Vec<EventId>>, key: K, id: EventId) {
            if let std::collections::btree_map::Entry::Occupied(mut entry) = map.entry(key) {
                let removed = entry.get_mut().pop();
                debug_assert_eq!(removed, Some(id));
                if entry.get().is_empty() {
                    entry.remove();
                }
            }
        }

        for &id in &e.participants {
            pop(&mut self.people, id, e.id);
        }
        for &id in &e.organizations {
            pop(&mut self.organizations, id, e.id);
        }
        pop(&mut self.locations, e.location, e.id);
        for &id in &e.institutions {
            pop(&mut self.institutions, id, e.id);
        }
    }
    pub fn get(&self, entity: &Entity) -> &[EventId] {
        match entity {
            Entity::Person(id) => self.people.get(id),
            Entity::Organization(id) => self.organizations.get(id),
            Entity::Location(id) => self.locations.get(id),
            Entity::Institution(id) => self.institutions.get(id),
        }
        .map(Vec::as_slice)
        .unwrap_or_default()
    }
}
