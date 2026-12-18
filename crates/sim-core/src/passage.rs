//! A passage is an observed sweep of one body. The frontend resolves collision
//! and door motion. The authority owns the aperture, source, permissions and
//! destination. All three axes are signed district centimetres, feet at Y.
use crate::*;

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Placement {
    pub origin: [i32; 3],
    #[serde(default)]
    pub half_turn: bool,
}

impl Placement {
    pub(crate) fn local(&self, [x, _, z]: [i32; 3]) -> YardPoint {
        let sign = if self.half_turn { -1 } else { 1 };
        YardPoint {
            x: sign * (x - self.origin[0]),
            z: sign * (z - self.origin[2]),
        }
    }
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Opening {
    pub center: [i32; 3],
    pub normal_z: i32,
    pub width: i32,
    #[serde(default)]
    pub run: i32,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Geometry {
    pub rooms: BTreeMap<String, Placement>,
    pub lanes: Vec<neighborhood::StreetPath>,
    pub openings: BTreeMap<String, Opening>,
}

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Passage {
    pub connection: String,
    pub before: [i32; 3],
    pub after: [i32; 3],
    /// The leader supplies motion, never an arbitrary actor ID.
    pub follower: bool,
}

impl Geometry {
    pub(crate) fn install(self, map: &mut SpatialLayout) -> Result<()> {
        if self.openings.len() != map.connections.len()
            || self.rooms.len() + 1 != map.rooms.len()
            || map
                .rooms
                .iter()
                .any(|r| self.rooms.contains_key(&r.id) == (Some(&r.id) == map.exterior.as_ref()))
        {
            return Err("unfitted room or connection".into());
        }
        for (name, opening) in &self.openings {
            let link = map
                .connections
                .iter_mut()
                .find(|c| &c.id == name)
                .ok_or("missing passage")?;
            if !matches!(opening.normal_z, -1 | 1)
                || !(120..=500).contains(&opening.width)
                || !(0..=1200).contains(&opening.run)
            {
                return Err("invalid aperture".into());
            }
            for end in &mut link.ends {
                let [x, _, z] = opening.center;
                end.at = if Some(&end.space) == map.exterior.as_ref() {
                    YardPoint { x, z }
                } else {
                    self.rooms
                        .get(&end.space)
                        .ok_or("missing room placement")?
                        .local(opening.center)
                };
            }
        }
        map.geometry = Some(self);
        Ok(())
    }
}

impl SpatialLayout {
    pub fn same_scene(&self, a: &str, b: &str) -> bool {
        a == b || self.connected(a) && self.connected(b)
    }

    pub fn connected(&self, space: &str) -> bool {
        self.geometry
            .as_ref()
            .is_some_and(|g| g.rooms.contains_key(space) || self.exterior.as_deref() == Some(space))
    }

    /// Use the same signed plane test at acceptance and during journal audit.
    pub(crate) fn pass(
        &self,
        interiors: &mut BTreeMap<PersonId, String>,
        mover: PersonId,
        sample: &Passage,
    ) -> Result<&spatial::Site> {
        let outer = self.exterior.as_deref().ok_or("no exterior")?;
        let source = interiors.get(&mover).map_or(outer, String::as_str);
        let destination = self.sweep(source, &sample.connection, sample.before, sample.after)?;
        self.track(interiors, mover, &destination.space);
        Ok(destination)
    }

    pub(crate) fn sweep(
        &self,
        source: &str,
        connection: &str,
        before: [i32; 3],
        after: [i32; 3],
    ) -> Result<&spatial::Site> {
        let link = self
            .connections
            .iter()
            .find(|c| c.id == connection)
            .ok_or("unknown passage")?;
        let from = link
            .ends
            .iter()
            .position(|end| end.space == source)
            .ok_or("passage outside current space")?;
        let aperture = self
            .geometry
            .as_ref()
            .and_then(|g| g.openings.get(&link.id))
            .ok_or("no walking passage")?;
        let [x, y, z] = aperture.center.map(i64::from);
        let sign = i64::from(aperture.normal_z) * if from == 0 { 1 } else { -1 };
        let [ax, ay, az] = before.map(i64::from);
        let [bx, by, bz] = after.map(i64::from);
        let entry = (z - az) * sign;
        let exit = (bz - z) * sign;
        let floor = |sample_z: i64| {
            let run = i64::from(aperture.run);
            if run == 0 {
                return y;
            }
            let down = ((z - sample_z) * i64::from(aperture.normal_z)).clamp(0, run);
            y - down * y / run
        };
        // A 3 cm band absorbs rounding and edge jitter. Limit the sweep
        // before interpolating, including for untrusted i32 endpoints.
        if entry < 3
            || exit < 3
            || entry + exit > 90
            // Someone may sidestep along the jamb while within the band.
            // In that case both endpoints must still fit the aperture.
            || ((ax-bx).abs()>90 && (entry > 15 || exit > 15
                || (ax-x).abs().max((bx-x).abs())*2 > i64::from(aperture.width)-50))
            || (ay - by).abs() > 90
            || !(floor(az) - 20..=floor(az) + 100).contains(&ay)
            || !(floor(bz) - 20..=floor(bz) + 100).contains(&by)
            || ((ax - x) * exit + (bx - x) * entry).abs() * 2
                > (i64::from(aperture.width) - 50) * (entry + exit)
        {
            return Err("motion missed the opening".into());
        }
        Ok(&link.ends[1 - from])
    }
}

impl World {
    pub(crate) fn passage_mover(&self, leader: PersonId, sample: &Passage) -> Result<PersonId> {
        let map = self.spatial_layout().ok_or("missing passage layout")?;
        let link = map
            .connections
            .iter()
            .find(|c| c.id == sample.connection)
            .ok_or("unknown connection")?;
        if link
            .ends
            .iter()
            .any(|e| map.site(&e.space) != Some(map.district))
            && (leader != self.scenario.neutral_actor || sample.follower)
        {
            return Err("unavailable slip crossing".into());
        }
        if sample.follower {
            return self
                .scenario
                .companion
                .as_ref()
                .map(|c| c.resident)
                .ok_or_else(|| "no companion".into());
        }
        Ok(leader)
    }
}
