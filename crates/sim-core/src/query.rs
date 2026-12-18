use crate::*;
use serde::Serialize;

/// Developer is a trusted local tooling capability, never supplied by an untrusted player session.
#[derive(Debug, Clone, Copy)]
pub enum ViewContext {
    Actor(PersonId),
    Developer,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ReportView {
    pub subject: String,
    pub assertion: String,
    pub source: PersonId,
    pub tick: u64,
    pub confidence: u8,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub developer_about: Option<EventId>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub developer_audience: Option<Audience>,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct HistoryView {
    pub tick: u64,
    pub kind: EventKind,
    pub participants: Vec<PersonId>,
    pub location: LocationId,
    pub institutions: Vec<InstitutionId>,
    pub organizations: Vec<OrgId>,
    /// Only privileged developer views receive event IDs and causal links.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub developer_id: Option<EventId>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub developer_causes: Option<Vec<EventId>>,
}
#[derive(Debug, Serialize)]
pub struct DeveloperMemory {
    pub peer: PersonId,
    pub kind: MemoryKind,
    pub cause: EventId,
}

#[derive(Debug, Serialize)]
pub struct DeveloperLegends<'a> {
    pub institutions: &'a BTreeMap<InstitutionId, Vec<EventId>>,
    pub locations: &'a BTreeMap<LocationId, Vec<EventId>>,
    pub memories: BTreeMap<PersonId, Vec<DeveloperMemory>>,
    pub people: &'a BTreeMap<PersonId, Vec<EventId>>,
    pub organizations: &'a BTreeMap<OrgId, Vec<EventId>>,
}
#[derive(Debug, Clone, Serialize)]
pub struct PersonView {
    pub id: PersonId,
    pub name: String,
    pub active: bool,
    pub location: LocationId,
    pub memberships: Vec<OrgId>,
    pub employment: Option<InstitutionId>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scheduled_activity: Option<Activity>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub winded: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub condition: Option<CharacterCondition>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mobility_percent: Option<u8>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub profile: Option<ResidentProfile>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub relationships: Vec<RelationshipView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub initial_beliefs: Option<PoliticalPositions>,
}
#[derive(Debug, Clone, Serialize)]
pub struct LocationView {
    pub id: LocationId,
    pub name: String,
    pub parent: Option<LocationId>,
    pub controller: OrgId,
    pub support: PoliticalSupport,
    pub welfare: u8,
    pub condition: u8,
}
#[derive(Debug, Clone, Serialize)]
pub struct SnapshotView {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub shift: Option<ShiftReport>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub furniture: Vec<FixtureView>,
    pub tick: u64,
    pub actor: Option<PersonId>,
    pub people: Vec<PersonView>,
    pub organizations: Vec<Organization>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub faction_platforms: Vec<FactionPlatform>,
    pub locations: Vec<LocationView>,
    pub institutions: Vec<Institution>,
    pub reports: Vec<ReportView>,
    pub own_balance: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub exertion_stations: Option<ExertionStations>,
    pub opportunity: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub yard: Option<YardView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub district: Option<DistrictView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub neighborhood: Option<NeighborhoodView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub workshop: Option<WorkshopView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub companion: Option<CompanionView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub civic: Option<CivicView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub waterfront: Option<WaterfrontView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub quarter: Option<QuarterView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub inventory: Option<InventoryView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lending_office: Option<LendingView>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cooperative: Option<CooperativeView>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub associations: Vec<AssociationView>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub memories: Vec<SharedMemory>,
}
impl World {
    /// Begin another observer run using this campaign's authored scenario.
    pub fn developer_reseed(&self, seed: u64) -> Result<Self> {
        Self::new(self.scenario.clone(), seed)
    }

    pub fn seed(&self) -> u64 {
        self.seed
    }

    /// The reserved backing buffers of the primary event and accepted input journals.
    pub fn developer_journal_buffer_bytes(&self) -> usize {
        self.events.capacity() * std::mem::size_of::<Event>()
            + self.accepted.capacity() * std::mem::size_of::<Accepted>()
    }

    /// Full-history event references for the trusted, spoiler-enabled developer export.
    pub fn developer_legends(&self) -> DeveloperLegends<'_> {
        DeveloperLegends {
            institutions: &self.history.institutions,
            locations: &self.history.locations,
            memories: self
                .social_experience
                .iter()
                .filter_map(|(&person, record)| {
                    let memories: Vec<_> = record.evidence().collect();
                    (!memories.is_empty()).then_some((person, memories))
                })
                .collect(),
            people: &self.history.people,
            organizations: &self.history.organizations,
        }
    }

    fn authorize(&self, ctx: ViewContext) -> Result<Option<PersonId>> {
        match ctx {
            ViewContext::Developer => Ok(None),
            ViewContext::Actor(id) => {
                self.people
                    .get(&id)
                    .filter(|p| p.active)
                    .ok_or("actor view unavailable")?;
                Ok(Some(id))
            }
        }
    }
    pub fn snapshot(&self, ctx: ViewContext) -> Result<SnapshotView> {
        let actor = self.authorize(ctx)?;
        let profiles = self.scenario.social_profiles.as_ref();
        let mut platforms = profiles.map_or_else(Vec::new, |profiles| profiles.platforms.clone());
        if let Some(charter) = &self.scenario.cooperative_charter
            && self.organizations.contains_key(&charter.organization.id)
        {
            platforms.push(FactionPlatform {
                organization: charter.organization.id,
                positions: charter.positions,
            });
        }
        let visible_site = actor.and_then(|id| self.local_site(id));
        let furniture = self
            .scenario
            .furniture
            .iter()
            .filter(|f| {
                actor.is_none_or(|id| {
                    (visible_site == Some(f.location)
                        && f.space.as_ref() == self.interiors.get(&id))
                        || self.spatial_layout().is_some_and(|map| {
                            map.geometry.is_some()
                                && f.location == map.district
                                && id == self.scenario.neutral_actor
                        })
                })
            })
            .map(|f| FixtureView {
                space: f.space.clone(),
                id: f.id.clone(),
                at: f.at,
                radius_cm: f.contact.radius_cm,
                profile: f.profile(),
                broken: self.broken_furniture.contains(&f.id),
            })
            .collect();
        Ok(SnapshotView {
            shift: actor.and_then(|id| self.shift_report(id)),
            furniture,
            tick: self.tick,
            exertion_stations: self.scenario.exertion,
            actor,
            people: self
                .people
                .values()
                .map(|p| PersonView {
                    id: p.id,
                    name: p.name.clone(),
                    active: p.active,
                    mobility_percent: if actor.is_none() || actor == Some(p.id) {
                        self.character_condition(p.id)
                            .map(CharacterCondition::mobility_percent)
                    } else {
                        None
                    },
                    condition: if actor.is_none() || actor == Some(p.id) {
                        self.character_condition(p.id)
                    } else {
                        None
                    },
                    winded: self
                        .scenario
                        .exertion
                        .filter(|_| actor.is_none() || actor == Some(p.id))
                        .map(|_| self.winded(p.id)),
                    location: p.location,
                    memberships: p.memberships.iter().copied().collect(),
                    employment: p.employment,
                    scheduled_activity: (actor.is_none()
                        && self.scenario.neighborhood.is_some()
                        && self.player_character != Some(p.id)
                        && p.active)
                        .then(|| self.resident_activity(p)),
                    profile: actor
                        .is_none_or(|id| id == p.id)
                        .then(|| self.current_profile(p.id))
                        .flatten(),
                    initial_beliefs: profiles
                        .filter(|s| s.version >= 2 && actor.is_none_or(|id| id == p.id))
                        .and_then(|_| self.baseline_profile(p.id))
                        .map(|profile| profile.beliefs),
                    relationships: if actor.is_none_or(|id| id == p.id) {
                        self.relationships(p.id)
                    } else {
                        Vec::new()
                    },
                })
                .collect(),
            organizations: self.organizations.values().cloned().collect(),
            faction_platforms: platforms,
            locations: self
                .locations
                .values()
                .map(|l| LocationView {
                    id: l.id,
                    name: l.name.clone(),
                    parent: l.parent,
                    controller: l.controller,
                    support: l.support.clone(),
                    welfare: l.welfare,
                    condition: l.condition,
                })
                .collect(),
            institutions: self.institutions.values().cloned().collect(),
            reports: self
                .claims
                .iter()
                .filter(|c| actor.is_none_or(|a| c.audience.allows(a)))
                .map(|c| ReportView {
                    subject: c.subject.clone(),
                    assertion: c.assertion.clone(),
                    source: c.source,
                    tick: c.tick,
                    confidence: c.confidence,
                    developer_about: actor.is_none().then_some(c.about),
                    developer_audience: actor.is_none().then(|| c.audience.clone()),
                })
                .collect(),
            yard: self
                .yard
                .as_ref()
                .zip(self.scenario.yard.as_ref())
                .filter(|(_, layout)| {
                    actor.is_none_or(|id| self.people[&id].location == layout.location)
                })
                .map(|(yard, layout)| yard.view(layout, actor)),
            district: self.district_view(actor),
            neighborhood: self.neighborhood_view(actor),
            workshop: self.workshop_view(actor),
            companion: self.companion_view(actor),
            civic: self.civic_view(actor),
            waterfront: self.waterfront_view(actor),
            quarter: self.quarter_view(actor)?,
            inventory: self.inventory_view(actor),
            lending_office: self.lending_view(actor),
            cooperative: self.cooperative_view(actor),
            associations: self.association_views(),
            memories: actor.map_or_else(Vec::new, |id| self.shared_memories(id)),
            own_balance: actor.map(|a| self.people[&a].balance),
            opportunity: self.opportunity.as_ref().map(|o| {
                match o {
                    Opportunity::Open { .. } => "Clinic needs supplies",
                    Opportunity::Resolved { .. } => "Clinic supply opportunity resolved",
                }
                .into()
            }),
        })
    }
    /// Returns only visible records; no raw IDs, hidden causes, hidden counts or pagination metadata in actor views.
    pub fn history(&self, ctx: ViewContext, entity: Entity) -> Result<Vec<HistoryView>> {
        let actor = self.authorize(ctx)?;
        let exists = match &entity {
            Entity::Person(id) => self.people.contains_key(id),
            Entity::Organization(id) => self.organizations.contains_key(id),
            Entity::Location(id) => self.locations.contains_key(id),
            Entity::Institution(id) => self.institutions.contains_key(id),
        };
        if !exists {
            return Err("entity unavailable".into());
        }
        let ids = self.history.get(&entity);
        Ok(ids
            .iter()
            .filter_map(|id| self.events.get(id.0 as usize - 1))
            .filter(|e| actor.is_none_or(|a| e.audience.allows(a)))
            .map(|e| HistoryView {
                tick: e.tick,
                kind: e.kind.clone(),
                participants: e.participants.clone(),
                location: e.location,
                institutions: e.institutions.clone(),
                organizations: e.organizations.clone(),
                developer_id: actor.is_none().then_some(e.id),
                developer_causes: actor.is_none().then(|| e.causes.clone()),
            })
            .collect())
    }
}
