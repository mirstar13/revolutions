//! Content-addressed local spaces. Bounds use inclusive centimetres in the district frame.
use crate::*;

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SpatialRoom {
    #[serde(default, skip_serializing_if = "ground")]
    pub level: i16,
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
        if self.region.trim().is_empty()
            || self.settlement.trim().is_empty()
            || self.rooms.is_empty()
            || !source.locations.iter().any(|l| l.id == self.district)
        {
            return Err("invalid district spatial frame".into());
        }
        for (index, room) in self.rooms.iter().enumerate() {
            if room.id.trim().is_empty()
                || room.building.trim().is_empty() != (Some(&room.id) == self.exterior.as_ref())
                || room.min.x > room.max.x
                || room.min.z > room.max.z
                || self.rooms[..index].iter().any(|other| {
                    other.id == room.id
                        || (room.level == other.level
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

    fn contains(&self, id: &str, at: YardPoint) -> bool {
        self.rooms
            .iter()
            .any(|r| r.id == id && self.room_on(self.district, r.level, at) == Some(r))
    }
}

impl World {
    pub fn spatial_layout(&self) -> Option<&SpatialLayout> {
        self.scenario.spatial.as_ref()
    }
}
