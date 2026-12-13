//! Content-addressed local spaces. Bounds use inclusive centimetres in the district frame.
use crate::*;

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SpatialRoom {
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
}

impl SpatialLayout {
    pub fn room_at(&self, location: LocationId, at: YardPoint) -> Option<&SpatialRoom> {
        if location != self.district {
            return None;
        }
        self.rooms.iter().find(|room| {
            (room.min.x..=room.max.x).contains(&at.x) && (room.min.z..=room.max.z).contains(&at.z)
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
                || room.building.trim().is_empty()
                || room.min.x > room.max.x
                || room.min.z > room.max.z
                || self.rooms[..index].iter().any(|other| {
                    other.id == room.id
                        || (other.min.x <= room.max.x
                            && room.min.x <= other.max.x
                            && other.min.z <= room.max.z
                            && room.min.z <= other.max.z)
                })
            {
                return Err("ambiguous room identity or bounds".into());
            }
        }
        Ok(())
    }
}

impl World {
    pub fn spatial_layout(&self) -> Option<&SpatialLayout> {
        self.scenario.spatial.as_ref()
    }
}
