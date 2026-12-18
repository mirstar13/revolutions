use crate::*;
use std::collections::{BTreeMap, BTreeSet};

fn unique<T: Ord>(ids: impl Iterator<Item = T>, expected: usize) -> bool {
    ids.collect::<BTreeSet<_>>().len() == expected
}

// Most journal reference lists have zero to three elements. Avoid allocating
// three trees per event while retaining bounded work for large participant sets.
fn unique_references<T: Ord>(ids: &[T]) -> bool {
    if ids.len() <= 8 {
        ids.iter().enumerate().all(|(i, id)| !ids[..i].contains(id))
    } else {
        unique(ids.iter(), ids.len())
    }
}

impl Scenario {
    pub fn validate(&self) -> Result<()> {
        if let Some(campaign) = &self.campaign {
            campaign.validate(self)?;
        }
        if let Some(layout) = &self.spatial {
            layout.validate(self)?;
        }
        self.validate_furniture()?;
        if let Some(stations) = self.exertion {
            stations.validate(self)?;
        }
        self.validate_encounters()?;
        if self.schema != SCHEMA {
            return Err("unsupported scenario schema".into());
        }
        if self.content_version.is_empty() || self.name.is_empty() {
            return Err("scenario needs name and content_version".into());
        }
        let organizations: BTreeSet<_> = self.organizations.iter().map(|o| o.id).collect();
        if organizations.is_empty()
            || organizations.contains(&OrgId(0))
            || organizations.len() != self.organizations.len()
        {
            return Err("invalid or duplicate organization ID".into());
        }
        for organization in &self.organizations {
            if organization
                .appearance
                .as_ref()
                .is_some_and(|appearance| !appearance.valid())
            {
                return Err("invalid faction emblem".into());
            }
        }
        let max_people = 10_000;
        let max_sites = if self.waterfront.is_some() {
            5
        } else if self.civic.is_some() {
            4
        } else {
            3
        };
        let extra_site = usize::from(self.campaign.as_ref().is_some_and(|c| c.version >= 6));
        if !(12..=max_people).contains(&self.people.len())
            || !(2..=max_sites + extra_site + usize::from(self.quarter.is_some()))
                .contains(&self.locations.len())
            || !(2..=max_sites).contains(&self.institutions.len())
        {
            return Err("fixture population or institution count out of bounds".into());
        }
        if let Some(neighborhood) = &self.neighborhood {
            if self.district.is_none() {
                return Err("neighborhood needs a district layout".into());
            }
            neighborhood.validate()?;
        } else if self
            .people
            .iter()
            .any(|person| person.shift_offset.is_some())
        {
            return Err("rotating shifts require a neighborhood layout".into());
        }
        if !unique(self.people.iter().map(|p| p.id), self.people.len())
            || !unique(self.locations.iter().map(|l| l.id), self.locations.len())
            || !unique(
                self.institutions.iter().map(|i| i.id),
                self.institutions.len(),
            )
        {
            return Err("duplicate entity ID".into());
        }
        let people = self.people.iter().map(|p| (p.id, p)).collect();
        let locations = self.locations.iter().map(|l| (l.id, l)).collect();
        let institutions = self.institutions.iter().map(|i| (i.id, i)).collect();
        validate_entities(&organizations, &people, &locations, &institutions)?;
        let bounded = |n: u64| (1..=MAX_DAYS).contains(&n);
        if !bounded(self.control_day)
            || !bounded(self.incident_day)
            || !bounded(self.membership_period)
            || !bounded(self.shipment_days)
            || !(1..=1000).contains(&self.service_per_day)
            || !(1..=1000).contains(&self.production_per_day)
        {
            return Err("scenario schedule/rates out of bounds".into());
        }
        let clinic = institutions.get(&self.clinic).ok_or("missing clinic")?;
        let factory = institutions.get(&self.factory).ok_or("missing factory")?;
        if clinic.kind != InstitutionKind::Clinic
            || factory.kind != InstitutionKind::Factory
            || self.clinic == self.factory
        {
            return Err("invalid clinic/factory roles".into());
        }
        if !people.contains_key(&self.incident_source)
            || !people.contains_key(&self.neutral_actor)
            || !locations.contains_key(&self.incident_location)
        {
            return Err("invalid scenario actor/location reference".into());
        }
        let courier = people.get(&self.courier).ok_or("missing courier")?;
        if factory.officer != self.courier
            || courier.location != factory.location
            || clinic.owner != factory.owner
            || !people[&self.neutral_actor].memberships.is_empty()
        {
            return Err("invalid courier, ownership, or neutral protagonist setup".into());
        }
        if let Some(yard) = &self.yard {
            yard.validate(self)?;
        }
        if let Some(district) = &self.district {
            district.validate(self)?;
        }
        if let Some(workshop) = &self.workshop {
            workshop.validate(self)?;
        }
        if let Some(companion) = &self.companion {
            companion.validate(self)?;
        }
        if let Some(civic) = &self.civic {
            civic.validate(self)?;
        }
        if let Some(waterfront) = &self.waterfront {
            waterfront.validate(self)?;
        } else if self.institutions.iter().any(|i| i.kind.stores_water()) {
            return Err("water inventories require a waterfront".into());
        }
        if let Some(profiles) = &self.social_profiles {
            profiles.validate(self)?;
        }
        if let Some(quarter) = &self.quarter {
            quarter.validate(self)?;
        }
        if let Some(inventory) = &self.inventory {
            inventory.validate(self)?;
        }
        if let Some(charter) = &self.lending_charter {
            charter.validate(self)?;
        }
        self.validate_charters()?;
        if let Some(charter) = &self.cooperative_charter {
            charter.validate(self)?;
        }
        if let Some(sentiment) = &self.public_sentiment {
            sentiment.validate()?;
        }
        checked_sum(
            self.people
                .iter()
                .map(|p| p.balance)
                .chain(self.workshop.iter().map(|layout| layout.opening_payroll)),
        )?;
        checked_sum(
            self.institutions
                .iter()
                .filter(|i| !i.kind.stores_water())
                .map(|i| i.stock),
        )?;
        Ok(())
    }
}
fn validate_entities(
    organizations: &BTreeSet<OrgId>,
    people: &BTreeMap<PersonId, &Person>,
    locations: &BTreeMap<LocationId, &Location>,
    institutions: &BTreeMap<InstitutionId, &Institution>,
) -> Result<()> {
    let org = |id: OrgId| organizations.contains(&id);
    if locations
        .get(&LocationId(1))
        .is_none_or(|l| l.parent.is_some())
    {
        return Err("location 1 must be the district root".into());
    }
    for (id, l) in locations {
        if id.0 == 0
            || l.id != *id
            || l.name.is_empty()
            || !org(l.controller)
            || !org(l.successor)
            || !l.support.factions.keys().eq(organizations.iter())
            || l.support
                .factions
                .values()
                .try_fold(u32::from(l.support.neutral), |sum, n| {
                    sum.checked_add(u32::from(*n))
                })
                != Some(10_000)
            || l.welfare > 100
            || l.condition > 100
        {
            return Err("invalid location identity, support or condition".into());
        }
        let mut visited = BTreeSet::new();
        let mut cursor = Some(*id);
        while let Some(next) = cursor {
            if !visited.insert(next) {
                return Err("location containment cycle".into());
            }
            cursor = locations
                .get(&next)
                .ok_or("dangling parent location")?
                .parent;
        }
        if !visited.contains(&LocationId(1)) {
            return Err("locations must descend from district 1".into());
        }
    }
    for (id, p) in people {
        if id.0 == 0
            || p.id != *id
            || p.name.is_empty()
            || !locations.contains_key(&p.location)
            || p.memberships.iter().any(|o| !org(*o))
            || p.employment.is_some_and(|i| !institutions.contains_key(&i))
            || p.shift_offset
                .is_some_and(|offset| offset > 6 || p.employment.is_none())
        {
            return Err("invalid person identity or reference".into());
        }
    }
    for (id, i) in institutions {
        let officer = people
            .get(&i.officer)
            .ok_or("dangling institution officer")?;
        if id.0 == 0
            || i.id != *id
            || i.name.is_empty()
            || !locations.contains_key(&i.location)
            || !org(i.owner)
            || !org(i.operator)
            || !officer.active
            || !officer.memberships.contains(&i.operator)
            || officer.employment != Some(*id)
        {
            return Err("invalid institution or officer eligibility".into());
        }
    }
    Ok(())
}
impl World {
    /// Verify stored projections against the complete journal at import/export boundaries.
    pub fn validate(&self) -> Result<()> {
        self.validate_projections()?;
        // Imported routine state, reservations and recorded contacts must be
        // reproducible even for a fresh, unbound tick-zero snapshot.
        if self.routines.is_some() {
            self.replay()?;
        }
        Ok(())
    }

    // The scenario constructor builds replay's starting point. Check its
    // invariants without recursively replaying the constructor itself.
    pub(crate) fn validate_projections(&self) -> Result<()> {
        self.validate_committed_state()?;
        let mut reconstructed = BTreeMap::new();
        if self.projects_social_state() {
            for event in &self.events {
                relationships::project_event(&self.scenario, event, &mut reconstructed);
            }
        }
        if reconstructed != self.social_experience {
            return Err("social experience disagrees with participant history".into());
        }
        Ok(())
    }

    pub(crate) fn validate_committed_state(&self) -> Result<()> {
        if self.schema != SCHEMA || self.rules != RULES {
            return Err("unsupported snapshot schema/rules".into());
        }
        self.scenario.validate()?;
        if self.review.is_some() && self.scenario.consequences().is_none() {
            return Err("unversioned civic file".into());
        }
        self.validate_routines()?;
        match (&self.scenario.yard, &self.yard) {
            (Some(layout), Some(yard)) => yard.validate(layout, &self.people, &self.events)?,
            (None, None) => {}
            _ => return Err("service-yard snapshot does not match scenario".into()),
        }
        if self.tick > MAX_DAYS {
            return Err("snapshot clock out of bounds".into());
        }
        let people = self.people.iter().map(|(id, p)| (*id, p)).collect();
        let locations = self.locations.iter().map(|(id, l)| (*id, l)).collect();
        let institutions = self.institutions.iter().map(|(id, i)| (*id, i)).collect();
        validate_entities(
            &self.organizations.keys().copied().collect(),
            &people,
            &locations,
            &institutions,
        )?;
        if self.scenario.people.iter().any(|baseline| {
            self.people
                .get(&baseline.id)
                .is_none_or(|current| current.shift_offset != baseline.shift_offset)
        }) {
            return Err("resident schedule diverges from scenario".into());
        }
        let expected_people: BTreeSet<_> = self.scenario.people.iter().map(|p| p.id).collect();
        let expected_locations: BTreeSet<_> =
            self.scenario.locations.iter().map(|l| l.id).collect();
        let expected_institutions: BTreeSet<_> =
            self.scenario.institutions.iter().map(|i| i.id).collect();
        if self.people.keys().copied().collect::<BTreeSet<_>>() != expected_people
            || self.locations.keys().copied().collect::<BTreeSet<_>>() != expected_locations
            || self.institutions.keys().copied().collect::<BTreeSet<_>>() != expected_institutions
        {
            return Err("snapshot identity manifest mismatch".into());
        }
        let mut expected_organizations: BTreeMap<_, _> = self
            .scenario
            .organizations
            .iter()
            .map(|org| (org.id, org.clone()))
            .collect();
        for &id in self.registry.keys() {
            let template = self
                .registry_charter(id)
                .ok_or("unknown association template in registry")?;
            expected_organizations.insert(id, template.organization_for(id)?);
        }
        let cooperative_id = self.scenario.cooperative_charter.as_ref().map(|charter| {
            let org = &charter.organization;
            if self.organizations.contains_key(&org.id) {
                expected_organizations.insert(org.id, org.clone());
            }
            org.id
        });
        if self.people.len() != self.scenario.people.len()
            || self.locations.len() != self.scenario.locations.len()
            || self.institutions.len() != self.scenario.institutions.len()
            || self.organizations != expected_organizations
        {
            return Err("snapshot identity manifest mismatch".into());
        }
        if self
            .scenario
            .institutions
            .iter()
            .any(|initial| self.institutions[&initial.id].kind != initial.kind)
        {
            return Err("institution inventory kind differs from scenario".into());
        }
        let opening_money = checked_sum(
            self.scenario.people.iter().map(|p| p.balance).chain(
                self.scenario
                    .workshop
                    .iter()
                    .map(|layout| layout.opening_payroll),
            ),
        )?;
        let current_money = checked_sum(
            self.people
                .values()
                .map(|p| p.balance)
                .chain(self.workshop.iter().map(WorkshopState::payroll)),
        )?;
        if self.initial_money != opening_money || self.initial_money != current_money {
            return Err("money conservation violated".into());
        }
        if self.initial_stock
            != checked_sum(
                self.scenario
                    .institutions
                    .iter()
                    .filter(|i| !i.kind.stores_water())
                    .map(|i| i.stock),
            )?
        {
            return Err("initial inventory mismatch".into());
        }
        let stock = checked_sum(
            self.institutions
                .values()
                .filter(|i| !i.kind.stores_water())
                .map(|i| i.stock)
                .chain(self.shipments.iter().map(|s| s.amount))
                .chain([
                    self.consumed,
                    self.district
                        .as_ref()
                        .map_or(0, DistrictState::carried_stock),
                ]),
        )?;
        if self.initial_stock.checked_add(self.produced) != Some(stock) {
            return Err("resource conservation violated".into());
        }
        if self.next_event
            != u32::try_from(self.events.len())
                .map_err(|_| "event count overflow")?
                .checked_add(1)
                .ok_or("event count overflow")?
            || self.next_command
                != u64::try_from(self.accepted.len())
                    .map_err(|_| "command count overflow")?
                    .checked_add(1)
                    .ok_or("command count overflow")?
        {
            return Err("allocator watermark mismatch".into());
        }
        self.validate_journal(cooperative_id)?;
        for s in &self.shipments {
            if !self.institutions.contains_key(&s.source)
                || !self.institutions.contains_key(&s.destination)
                || !self.people.contains_key(&s.courier)
                || s.amount == 0
                || s.arrival <= self.tick
                || !self.events.iter().any(|e| {
                    e.id == s.dispatch && matches!(e.kind, EventKind::ShipmentDispatched { .. })
                })
            {
                return Err("invalid shipment schedule or reference".into());
            }
        }
        match &self.opportunity {
            Some(Opportunity::Open { cause }) | Some(Opportunity::Resolved { cause, .. })
                if !self
                    .events
                    .iter()
                    .any(|e| e.id == *cause && e.kind == EventKind::OpportunityOpened) =>
            {
                return Err("invalid opportunity cause".into());
            }
            Some(Opportunity::Resolved { resolution, .. })
                if !self
                    .events
                    .iter()
                    .any(|e| e.id == *resolution && e.kind == EventKind::OpportunityResolved) =>
            {
                return Err("invalid opportunity resolution".into());
            }
            _ => {}
        }
        match (&self.scenario.waterfront, &self.waterfront) {
            (Some(layout), Some(waterfront)) => waterfront.validate(self, layout)?,
            (None, None) => {}
            _ => return Err("waterfront snapshot does not match scenario".into()),
        }
        if let Some(civic) = &self.scenario.civic {
            civic.validate_office(self)?;
        }
        if let Some(quarter) = &self.scenario.quarter {
            quarter.validate_history(self)?;
        }
        match (&self.scenario.companion, &self.companion) {
            (Some(layout), Some(companion)) => companion.validate(self, layout)?,
            (None, None) => {}
            _ => return Err("companion snapshot does not match scenario".into()),
        }
        match (&self.scenario.workshop, &self.workshop) {
            (Some(layout), Some(workshop)) => workshop.validate(self, layout)?,
            (None, None) => {}
            _ => return Err("workshop snapshot does not match scenario".into()),
        }
        match (&self.scenario.district, &self.district) {
            (Some(layout), Some(district)) => district.validate(self, layout)?,
            (None, None) => {}
            _ => return Err("district snapshot does not match scenario".into()),
        }
        Ok(())
    }

    pub(crate) fn validate_journal(&self, cooperative_id: Option<OrgId>) -> Result<()> {
        let mut history = HistoryIndex::default();
        let mut inventory_history = self.scenario.inventory.as_ref().map(InventoryState::new);
        let mut inventory_commands = self.scenario.inventory.as_ref().map(|_| {
            self.accepted
                .iter()
                .filter(|input| matches!(input.envelope.command, Command::Inventory { .. }))
        });
        let mut lending_history = self
            .scenario
            .lending_charter
            .as_ref()
            .map(|_| LendingState::default());
        let mut lending_commands = self.scenario.lending_charter.as_ref().map(|_| {
            self.accepted
                .iter()
                .filter(|input| matches!(input.envelope.command, Command::LendingOffice { .. }))
        });
        let mut last_tick = 0;
        for (index, e) in self.events.iter().enumerate() {
            if e.id.0 as usize != index + 1
                || e.tick < last_tick
                || e.tick > self.tick
                || !self.locations.contains_key(&e.location)
                || e.participants.iter().any(|p| !self.people.contains_key(p))
                || e.institutions
                    .iter()
                    .any(|i| !self.institutions.contains_key(i))
                || e.organizations
                    .iter()
                    .any(|o| !self.organizations.contains_key(o))
                || e.causes.iter().any(|c| c.0 == 0 || c.0 >= e.id.0)
            {
                return Err("invalid history identity, order or reference".into());
            }
            if matches!(
                e.kind,
                EventKind::TestimonyReceived { .. }
                    | EventKind::ReviewOpened
                    | EventKind::ReviewDecided { .. }
                    | EventKind::FindingPublished { .. }
                    | EventKind::IncidentInterpreted { .. }
            ) && self.scenario.consequences().is_none()
            {
                return Err("unversioned incident consequence".into());
            }
            if matches!(
                e.kind,
                EventKind::QuarterBallot { .. } | EventKind::QuarterClosed { .. }
            ) && self
                .scenario
                .quarter
                .as_ref()
                .is_none_or(|layout| e.location != layout.location)
            {
                return Err("history references a quarter outside the scenario".into());
            }
            if let Audience::Restricted(ids) = &e.audience
                && ids.iter().any(|id| !self.people.contains_key(id))
            {
                return Err("invalid history audience".into());
            }
            if !unique_references(&e.participants)
                || !unique_references(&e.organizations)
                || !unique_references(&e.institutions)
            {
                return Err("duplicate history participant".into());
            }
            if matches!(
                e.kind,
                EventKind::InventoryMoved { .. } | EventKind::StockPurchased { .. }
            ) {
                self.validate_item_event(
                    &mut inventory_history,
                    inventory_commands.as_mut().and_then(Iterator::next),
                    e,
                    lending_history
                        .as_ref()
                        .is_some_and(|state| state.opens_at(e.tick)),
                )?;
            }
            match e.kind {
                EventKind::EncounterChanged {
                    encounter,
                    action: EncounterAction::Begin,
                } => {
                    if let Some(def) = self
                        .scenario
                        .encounters
                        .iter()
                        .find(|d| d.id == encounter && d.shift.is_some())
                    {
                        inventory_history
                            .as_mut()
                            .ok_or("missing issue ledger")?
                            .issue_shift(
                                def,
                                *e.participants.first().ok_or("missing issue recipient")?,
                            )?;
                    }
                }
                EventKind::AssociationChanged { .. } if self.scenario.charters.is_empty() => {
                    return Err("association event without charters".into());
                }
                EventKind::SupportShifted { .. } if self.scenario.public_sentiment.is_none() => {
                    return Err("support change without public sentiment rules".into());
                }
                EventKind::CooperativeChanged { .. }
                    if cooperative_id.is_none_or(|id| e.organizations != [id]) =>
                {
                    return Err("cooperative event without its charter identity".into());
                }
                EventKind::LendingOfficeChanged { .. } => self.validate_lending_event(
                    &mut lending_history,
                    lending_commands.as_mut().and_then(Iterator::next),
                    e,
                )?,
                EventKind::LendingTermExpired { .. } => {
                    self.validate_lending_event(&mut lending_history, None, e)?
                }
                _ => {}
            }
            history.add(e);
            last_tick = e.tick;
        }
        if history != self.history {
            return Err("history index mismatch".into());
        }
        self.validate_encounter_history()?;
        self.validate_exertion_history()?;
        self.verify_furniture()?;
        self.validate_cooperative_history()?;
        self.validate_registry()?;
        self.validate_public_sentiment()?;
        if inventory_history != self.inventory
            || inventory_commands
                .as_mut()
                .is_some_and(|commands| commands.next().is_some())
        {
            return Err("inventory custody disagrees with transfer history".into());
        }
        if lending_history != self.lending_office
            || lending_history
                .as_ref()
                .is_some_and(|state| !state.term_is_current(self.tick))
            || lending_commands
                .as_mut()
                .is_some_and(|commands| commands.next().is_some())
        {
            return Err("lending office disagrees with its term history".into());
        }
        let mut previous_tick = 0;
        let mut bound_character = None;
        let mut interiors = BTreeMap::new();
        let connected = self
            .spatial_layout()
            .is_some_and(|map| map.geometry.is_some());
        let mut orders = companion::CompanionState::default();
        let mut crossings = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::SpaceEntered { .. }));
        let mut bindings = self
            .events
            .iter()
            .filter(|event| event.kind == EventKind::PlayerControlBound);
        for (index, a) in self.accepted.iter().enumerate() {
            if a.envelope.id != index as u64 + 1
                || a.tick < previous_tick
                || a.tick > self.tick
                || !self.people.contains_key(&a.envelope.actor)
            {
                return Err("invalid accepted input stream".into());
            }
            self.check_space(&interiors, &a.envelope, &a.resident_spaces)?;
            match a.envelope.command {
                Command::Companion { action, peer, .. }
                    if connected
                        && matches!(
                            action,
                            CompanionAction::Invite
                                | CompanionAction::Wait
                                | CompanionAction::Follow
                                | CompanionAction::Dismiss
                        ) =>
                {
                    orders.update_order(action, a.envelope.actor, peer)?;
                }
                Command::Passage(ref sample) => {
                    let leader = a.envelope.actor;
                    if a.origin != Origin::External || bound_character != Some(leader) {
                        return Err("unauthorized passage".into());
                    }
                    let mover = self.passage_mover(leader, sample)?;
                    let map = self.spatial_layout().ok_or("missing district")?;
                    let end = map.pass(&mut interiors, mover, sample)?;
                    if (sample.follower && !orders.follows(leader))
                        || (map.site(&end.space) != Some(map.district) && orders.follows(leader))
                    {
                        return Err("invalid companion permission at passage".into());
                    }
                    let mut party = vec![leader];
                    if sample.follower {
                        party.push(mover);
                    }
                    let event = crossings.next().ok_or("missing passage event")?;
                    if event.tick != a.tick
                        || event.location != map.district
                        || event.participants != party
                        || event.audience != Audience::Restricted(party.into_iter().collect())
                        || event.kind
                            != (EventKind::SpaceEntered {
                                connection: sample.connection.clone(),
                                destination: end.space.clone(),
                            })
                    {
                        return Err("invalid passage history".into());
                    }
                }
                Command::Cross {
                    ref connection,
                    ref destination,
                    at,
                }
                | Command::CrossTogether {
                    ref connection,
                    ref destination,
                    at,
                    ..
                } => {
                    let follower = self.party_contact(&a.envelope.command)?;
                    let party: Vec<_> = std::iter::once(a.envelope.actor)
                        .chain(follower.map(|p| p.0))
                        .collect();
                    let actor = &self.people[&a.envelope.actor];
                    let layout = self
                        .scenario
                        .spatial
                        .as_ref()
                        .ok_or("missing spatial layout")?;
                    layout.cross(
                        &mut interiors,
                        actor.id,
                        bound_character,
                        a.origin,
                        connection,
                        destination,
                        at,
                        follower,
                    )?;
                    let event = crossings.next().ok_or("missing crossing event")?;
                    if event.tick != a.tick
                        || event.location != layout.district
                        || event.participants != party
                        || event.audience != Audience::Restricted(party.into_iter().collect())
                        || event.kind
                            != (EventKind::SpaceEntered {
                                connection: connection.clone(),
                                destination: destination.clone(),
                            })
                    {
                        return Err("invalid crossing history".into());
                    }
                }
                Command::Association { .. } if self.scenario.charters.is_empty() => {
                    return Err("association command without charters".into());
                }
                Command::Association { .. }
                    if a.origin == Origin::Autonomous
                        && bound_character == Some(a.envelope.actor) =>
                {
                    return Err("autonomous charter action for controlled person".into());
                }
                Command::Cooperative { .. } => {
                    self.validate_cooperative_input(a, bound_character)?
                }
                Command::Join { organization } | Command::Leave { organization }
                    if Some(organization) == cooperative_id
                        || self.registry_charter(organization).is_some() =>
                {
                    return Err("organization membership bypasses its registry".into());
                }
                Command::LendingOffice { .. } => self.validate_lending_input(a, bound_character)?,
                Command::Inventory { .. } if self.scenario.inventory.is_none() => {
                    return Err("inventory command without an inventory layout".into());
                }
                Command::BindPlayer { character } => {
                    let before = a.envelope.actor;
                    let people = if character == before {
                        vec![before]
                    } else {
                        vec![before, character]
                    };
                    if a.origin != Origin::External
                        || before != bound_character.unwrap_or(self.scenario.neutral_actor)
                        || bound_character == Some(character)
                        || !self.people.contains_key(&character)
                        || bindings.next().is_none_or(|event| {
                            event.tick != a.tick
                                || event.participants != people
                                || event.audience
                                    != Audience::Restricted(people.into_iter().collect())
                        })
                    {
                        return Err("invalid local player assignment history".into());
                    }
                    if let Some(layout) = self.spatial_layout() {
                        layout.handover(&mut interiors, character, &a.resident_spaces);
                    }
                    bound_character = Some(character);
                }
                Command::Join { .. } | Command::Leave { .. }
                    if a.origin == Origin::Autonomous
                        && bound_character == Some(a.envelope.actor) =>
                {
                    return Err("autonomous affiliation command for controlled character".into());
                }
                Command::QuarterBallot { .. } => {
                    let quarter = self
                        .scenario
                        .quarter
                        .as_ref()
                        .ok_or("ballot without a quarter layout")?;
                    let timed = match a.origin {
                        Origin::External => a.tick < quarter.closes_day,
                        Origin::Autonomous => {
                            a.tick == quarter.closes_day
                                && bound_character != Some(a.envelope.actor)
                        }
                    };
                    if !timed {
                        return Err("invalid quarter ballot timing or actor".into());
                    }
                }
                _ => {}
            }
            previous_tick = a.tick;
        }
        if connected && self.companion.as_ref() != Some(&orders) {
            return Err("companion orders disagree with accepted inputs".into());
        }
        if interiors != self.interiors || crossings.next().is_some() {
            return Err("presence disagrees with crossing history".into());
        }
        if bound_character != self.player_character || bindings.next().is_some() {
            return Err("local player binding does not match history".into());
        }
        for c in &self.claims {
            if c.about.0 == 0
                || c.about.0 >= self.next_event
                || !self.people.contains_key(&c.source)
                || c.tick > self.tick
                || c.confidence > 100
            {
                return Err("invalid claim reference".into());
            }
            if let Audience::Restricted(ids) = &c.audience
                && ids.iter().any(|id| !self.people.contains_key(id))
            {
                return Err("invalid claim audience".into());
            }
        }
        Ok(())
    }
}

#[test]
fn journal_uniqueness_matches_tree_for_short_and_long_lists() {
    for size in 0..=32 {
        let mut ids: Vec<_> = (0..size).collect();
        assert!(unique_references(&ids));
        for duplicate in 0..size {
            ids.push(duplicate);
            assert!(!unique_references(&ids));
            ids.pop();
        }
    }
}
