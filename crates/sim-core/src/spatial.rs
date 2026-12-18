//! Content-addressed local spaces. Bounds use inclusive centimetres in the district frame.
use crate::*;

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SpatialRoom {
    #[serde(default, skip_serializing_if = "ground")]
    pub level: i16,
    /// Optional dedicated site within the district frame. Its stationary
    /// personnel belong here even while the space has no loaded scene.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub location: Option<LocationId>,
    pub id: String,
    pub building: String,
    pub min: YardPoint,
    pub max: YardPoint,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SpatialLayout {
    pub region: String,
    pub settlement: String,
    pub district: LocationId,
    pub rooms: Vec<SpatialRoom>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exterior: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub connections: Vec<Connection>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workshop_desk: Option<Site>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub geometry: Option<passage::Geometry>,
}

fn ground(level: &i16) -> bool {
    *level == 0
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Site {
    pub space: String,
    pub at: YardPoint,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Connection {
    pub id: String,
    pub ends: [Site; 2],
}

impl SpatialLayout {
    pub fn room_at(&self, location: LocationId, at: YardPoint) -> Option<&SpatialRoom> {
        self.room_on(location, 0, at)
    }

    pub fn room_on(&self, location: LocationId, level: i16, at: YardPoint) -> Option<&SpatialRoom> {
        if location != self.district {
            return None;
        }
        self.rooms.iter().find(|room| {
            room.level == level
                && (room.min.x..=room.max.x).contains(&at.x)
                && (room.min.z..=room.max.z).contains(&at.z)
        })
    }

    pub(crate) fn validate(&self, source: &Scenario) -> Result<()> {
        if self.geometry.is_some() != source.campaign.as_ref().is_some_and(|c| c.version == 8)
            || self.region.trim().is_empty()
            || self.settlement.trim().is_empty()
            || self.rooms.is_empty()
            || !source.locations.iter().any(|l| l.id == self.district)
        {
            return Err("invalid district spatial frame".into());
        }
        for (index, room) in self.rooms.iter().enumerate() {
            if room.location.is_some_and(|id| {
                source.campaign.as_ref().is_none_or(|c| c.version < 6)
                    || id == self.district
                    || !source.locations.iter().any(|l| l.id == id)
                    || self.rooms[..index].iter().any(|r| r.location == Some(id))
            }) || room.id.trim().is_empty()
                || room.building.trim().is_empty() != (Some(&room.id) == self.exterior.as_ref())
                || room.min.x > room.max.x
                || room.min.z > room.max.z
                || self.rooms[..index].iter().any(|other| {
                    other.id == room.id
                        || ((source.campaign.as_ref().is_none_or(|c| c.version < 4)
                            || (Some(&room.id) != self.exterior.as_ref()
                                && Some(&other.id) != self.exterior.as_ref()))
                            && room.level == other.level
                            && other.min.x <= room.max.x
                            && room.min.x <= other.max.x
                            && other.min.z <= room.max.z
                            && room.min.z <= other.max.z)
                })
            {
                return Err("ambiguous room identity or bounds".into());
            }
        }
        let valid_site = |site: &Site| self.contains(&site.space, site.at);
        if self
            .exterior
            .as_ref()
            .is_some_and(|id| !self.rooms.iter().any(|r| &r.id == id && r.level == 0))
            || (!self.connections.is_empty() && self.exterior.is_none())
            || self.connections.iter().enumerate().any(|(i, c)| {
                c.id.trim().is_empty()
                    || self.connections[..i].iter().any(|other| other.id == c.id)
                    || c.ends[0].space == c.ends[1].space
                    || !c.ends.iter().all(valid_site)
            })
            || self.workshop_desk.as_ref().is_some_and(|site| {
                !valid_site(site)
                    || !self
                        .connections
                        .iter()
                        .any(|c| c.ends.iter().any(|e| e.space == site.space))
                    || source.workshop.as_ref().is_none_or(|w| w.desk != site.at)
            })
        {
            return Err("invalid spatial connection or interaction site".into());
        }
        Ok(())
    }

    pub(crate) fn site(&self, space: &str) -> Option<LocationId> {
        self.rooms
            .iter()
            .find(|r| r.id == space)
            .map(|r| r.location.unwrap_or(self.district))
    }

    pub(crate) fn contains(&self, id: &str, at: YardPoint) -> bool {
        self.rooms.iter().any(|r| {
            r.id == id && (r.min.x..=r.max.x).contains(&at.x) && (r.min.z..=r.max.z).contains(&at.z)
        })
    }
}

impl World {
    pub fn spatial_layout(&self) -> Option<&SpatialLayout> {
        self.scenario.spatial.as_ref()
    }
}

impl SpatialLayout {
    // Both live submission and journal validation use the same directed contact check.
    #[allow(clippy::too_many_arguments)]
    pub(crate) fn cross(
        &self,
        interiors: &mut BTreeMap<PersonId, String>,
        actor: PersonId,
        bound: Option<PersonId>,
        origin: Origin,
        connection: &str,
        destination: &str,
        at: YardPoint,
        follower: Option<(PersonId, YardPoint)>,
    ) -> Result<&Site> {
        if self
            .geometry
            .as_ref()
            .is_some_and(|g| g.openings.contains_key(connection))
        {
            return Err("this connection requires motion".into());
        }
        let outside = self.exterior.as_deref().ok_or("no district exterior")?;
        let source = interiors.get(&actor).map_or(outside, String::as_str);
        if origin != Origin::External || bound != Some(actor) {
            return Err("unavailable connection".into());
        }
        let landing = self.traverse(source, connection, destination, at)?;
        if let Some((id, peer)) = follower {
            if self.site(destination) != Some(self.district) {
                return Err("Ask your companion to wait on the quay first.".into());
            }
            if interiors.get(&id) != interiors.get(&actor) || !peer.near(at, 210) {
                return Err("wait for your companion".into());
            }
            self.traverse(source, connection, destination, peer)
                .map_err(|_| "wait for your companion at the landing")?;
        }
        for id in std::iter::once(actor).chain(follower.map(|p| p.0)) {
            self.track(interiors, id, destination);
        }
        Ok(landing)
    }

    pub(crate) fn track(
        &self,
        interiors: &mut BTreeMap<PersonId, String>,
        id: PersonId,
        space: &str,
    ) {
        if self.exterior.as_deref() == Some(space) {
            interiors.remove(&id);
        } else {
            interiors.insert(id, space.into());
        }
    }

    pub(crate) fn handover(
        &self,
        interiors: &mut BTreeMap<PersonId, String>,
        controlled: PersonId,
        residents: &[(PersonId, String)],
    ) {
        for (id, space) in residents {
            if controlled == *id {
                self.track(interiors, *id, space);
            } else {
                // The resident controller takes the position back from here.
                interiors.remove(id);
            }
        }
    }

    pub(crate) fn traverse(
        &self,
        source: &str,
        connection: &str,
        destination: &str,
        at: YardPoint,
    ) -> Result<&Site> {
        let ends = &self
            .connections
            .iter()
            .find(|c| c.id == connection)
            .ok_or("unknown connection")?
            .ends;
        let i = usize::from(ends[1].space == source);
        if ends[i].space != source || ends[1 - i].space != destination || !self.contains(source, at)
        {
            return Err("unavailable connection".into());
        }
        at.require_contact(ends[i].at, 145)?;
        Ok(&ends[1 - i])
    }
}

impl World {
    // A follower is derived from the accepted order, never supplied by the frontend.
    pub(crate) fn party_contact(&self, command: &Command) -> Result<Option<(PersonId, YardPoint)>> {
        if let Command::CrossTogether { peer, .. } = command {
            let id = self
                .scenario
                .companion
                .as_ref()
                .ok_or("no companion")?
                .resident;
            if self.routines.is_none()
                || !self.people.get(&id).is_some_and(|p| {
                    p.active
                        && self
                            .spatial_layout()
                            .is_some_and(|l| p.location == l.district)
                })
            {
                return Err("companion unavailable".into());
            }
            return Ok(Some((id, *peer)));
        }
        Ok(None)
    }

    pub(crate) fn local_site(&self, actor: PersonId) -> Option<LocationId> {
        self.interiors
            .get(&actor)
            .and_then(|room| self.spatial_layout()?.site(room))
            .or_else(|| self.people.get(&actor).map(|p| p.location))
    }

    pub fn space(&self, actor: PersonId) -> Option<&str> {
        let layout = self.spatial_layout()?;
        if let Some(agent) = self.routine(actor) {
            return Some(&agent.position.space);
        }
        let location = self.people.get(&actor)?.location;
        if location != layout.district {
            return layout
                .rooms
                .iter()
                .find(|r| r.location == Some(location))
                .map(|r| r.id.as_str());
        }
        self.interiors
            .get(&actor)
            .map(String::as_str)
            .or(layout.exterior.as_deref())
    }

    /// Sample only the participants of a contact, never an entire district.
    /// Strategic votes, affiliations and delegated logistics keep their own
    /// charter rules. Recorded movement already has a separate contact log.
    pub(crate) fn resident_spaces(&self, input: &Envelope) -> Vec<(PersonId, String)> {
        let peer = match input.command {
            Command::Transfer { recipient, .. } => Some(recipient),
            Command::BindPlayer { character } => Some(character),
            Command::Inventory { .. }
            | Command::Furniture { .. }
            | Command::Workshop { .. }
            | Command::District { .. }
            | Command::Yard { .. }
            | Command::Quay { .. }
            | Command::ActivityContact { .. }
            | Command::Encounter { .. }
            | Command::Companion { .. }
            | Command::Civic { .. } => None,
            _ => return vec![],
        };
        std::iter::once(input.actor)
            .chain(peer.filter(|id| *id != input.actor))
            .filter_map(|id| self.routine(id).map(|a| (id, a.position.space.clone())))
            .collect()
    }

    pub(crate) fn check_space(
        &self,
        interiors: &BTreeMap<PersonId, String>,
        input: &Envelope,
        residents: &[(PersonId, String)],
    ) -> Result<()> {
        // A worker's strategic location describes their institution. A v5
        // resident with an explicit floor keeps that presence on handover.
        // Everyone else still needs the ordinary district location. The
        // directed source itself comes from the ordered crossing history.
        if matches!(
            input.command,
            Command::Cross { .. } | Command::CrossTogether { .. }
        ) && self.space(input.actor).is_none()
        {
            return Err("unavailable connection".into());
        }
        if let Command::Cross { destination, .. } | Command::CrossTogether { destination, .. } =
            &input.command
            && self
                .scenario
                .encounters
                .iter()
                .any(|d| d.shift.as_ref().is_some_and(|s| &s.space == destination))
            && input.actor != self.scenario.neutral_actor
        {
            return Err("unavailable slip crossing".into());
        }
        let mut interiors = std::borrow::Cow::Borrowed(interiors);
        for (id, space) in residents {
            let layout = self.spatial_layout().ok_or("no local layout")?;
            if self.routines.is_none() || !layout.rooms.iter().any(|room| room.id == *space) {
                return Err("unavailable resident space".into());
            }
            layout.track(interiors.to_mut(), *id, space);
        }
        if matches!(input.command, Command::RoutineStep(_) | Command::Passage(_)) {
            return Ok(());
        }
        if let Command::Transfer { recipient, .. } = input.command
            && interiors.get(&input.actor) != interiors.get(&recipient)
        {
            return Err("transfer requires actors in the same space".into());
        }
        if let Command::Encounter {
            encounter,
            action,
            at,
        } = &input.command
            && let Some(sites) = self
                .scenario
                .encounters
                .iter()
                .find(|d| d.id == *encounter)
                .and_then(|d| d.shift.as_ref())
        {
            let map = self.spatial_layout().ok_or("missing shift layout")?;
            let space = interiors.get(&input.actor);
            let here = if *action == EncounterAction::Discover {
                space.is_none()
                    && map
                        .exterior
                        .as_ref()
                        .is_some_and(|id| map.contains(id, *at))
            } else {
                space == Some(&sites.space) && map.contains(&sites.space, *at)
            };
            return if here && input.actor == self.scenario.neutral_actor {
                Ok(())
            } else {
                Err("incident outside the actor's space".into())
            };
        }
        if let Command::Furniture { id, at, action } = &input.command {
            let f = self
                .scenario
                .furniture
                .iter()
                .find(|f| f.id == *id)
                .ok_or("unknown fixture")?;
            if f.space.as_ref() != interiors.get(&input.actor)
                || f.space.as_ref().is_some_and(|room| {
                    self.spatial_layout().is_none_or(|l| !l.contains(room, *at)
                        || matches!(action, FurnitureAction::Induction { from, .. } if !l.contains(room, *from)))
                })
            {
                return Err("fixture in a different space".into());
            }
            return Ok(());
        }
        if self.campaign().is_some_and(|c| c.version == 8) {
            let here = interiors.get(&input.actor).map(String::as_str);
            if let Command::Companion { action, .. } = input.command {
                let peer = self
                    .scenario
                    .companion
                    .as_ref()
                    .ok_or("missing companion")?
                    .resident;
                if interiors.get(&peer) != interiors.get(&input.actor)
                    || action == CompanionAction::DeliverTogether && here != Some("clinic.intake")
                {
                    return Err("meet your companion at the same site".into());
                }
                if here.is_some()
                    && matches!(
                        action,
                        CompanionAction::Wait
                            | CompanionAction::Follow
                            | CompanionAction::HandParcel
                            | CompanionAction::TakeParcelBack
                            | CompanionAction::DeliverTogether
                    )
                {
                    return Ok(());
                }
            }
            if here.is_none()
                && matches!(
                    input.command,
                    Command::District {
                        action: DistrictAction::AskClinic | DistrictAction::DeliverParcel,
                        ..
                    } | Command::ActivityContact {
                        action: ActivityContact::FirstAid,
                        ..
                    }
                )
            {
                return Err("enter the clinic for service".into());
            }
            if here.is_none()
                && matches!(
                    input.command,
                    Command::Workshop { .. }
                        | Command::Inventory {
                            transfer: InventoryTransfer {
                                container: ContainerId(2 | 3),
                                ..
                            },
                            ..
                        }
                )
            {
                return Err("enter the room to use that station".into());
            }
        }
        let Some(space) = interiors.get(&input.actor) else {
            return Ok(());
        };
        // V4 shares district X/Z with street contacts. Restrict each projection
        // before the ordinary station, custody and reach checks run.
        if self.campaign().is_some_and(|c| c.version >= 4) {
            let at = match &input.command {
                Command::ActivityContact { action, at }
                    if match action {
                        ActivityContact::FirstAid => space == "clinic.intake",
                        ActivityContact::Work | ActivityContact::Rest => false,
                        _ => true,
                    } =>
                {
                    Some(at)
                }
                Command::District {
                    action: DistrictAction::AskClinic | DistrictAction::DeliverParcel,
                    at,
                } if space == "clinic.intake" => Some(at),
                Command::Inventory { transfer, at }
                    if matches!(
                        (space.as_str(), transfer.container),
                        ("court.1", ContainerId(2)) | ("court.2", ContainerId(3))
                    ) =>
                {
                    Some(at)
                }
                Command::Workshop { at, .. } if space == "workshop.office" => Some(at),
                _ => None,
            };
            if let Some(at) = at {
                return self
                    .spatial_layout()
                    .filter(|l| l.contains(space, *at))
                    .map(|_| ())
                    .ok_or_else(|| "outside room".into());
            }
        }
        match &input.command {
            Command::Cross { .. }
            | Command::CrossTogether { .. }
            | Command::BindPlayer { .. }
            | Command::Join { .. }
            | Command::Leave { .. }
            | Command::Transfer { .. }
            | Command::Dispatch { .. }
            | Command::Appoint { .. } => Ok(()),
            Command::Workshop { action, at }
                if *action != WorkshopAction::PackBatch
                    && self.spatial_layout().is_some_and(|layout| {
                        layout.contains(space, *at)
                            && layout
                                .workshop_desk
                                .as_ref()
                                .is_some_and(|desk| &desk.space == space)
                    }) =>
            {
                Ok(())
            }
            _ => Err("interaction unavailable in this space".into()),
        }
    }
}
