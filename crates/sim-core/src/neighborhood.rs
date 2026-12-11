//! Public district routines, projected from durable identities and the strategic day.
use crate::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Activity {
    ClinicShift,
    WorkshopShift,
    Market,
    Canal,
    Home,
    Accompanying,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct StreetPath {
    pub activity: Activity,
    pub start: YardPoint,
    pub end: YardPoint,
    pub slots: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NeighborhoodLayout {
    pub version: u32,
    pub paths: Vec<StreetPath>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NeighborhoodContent {
    pub layout: NeighborhoodLayout,
    pub residents: Vec<Person>,
}

impl NeighborhoodContent {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("neighborhood: {error}"))
    }
}

impl NeighborhoodLayout {
    pub(crate) fn validate(&self) -> Result<()> {
        let expected = [
            Activity::ClinicShift,
            Activity::WorkshopShift,
            Activity::Market,
            Activity::Canal,
        ];
        if self.version != 1
            || self.paths.len() != expected.len()
            || expected.iter().any(|activity| {
                self.paths
                    .iter()
                    .filter(|p| p.activity == *activity)
                    .count()
                    != 1
            })
            || self.paths.iter().any(|path| {
                !(1..=6).contains(&path.slots)
                    || path.start == path.end
                    || [path.start, path.end]
                        .iter()
                        .any(|p| !(-900..=900).contains(&p.x) || !(900..=2400).contains(&p.z))
            })
        {
            return Err("invalid neighborhood street paths".into());
        }
        Ok(())
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct StreetResident {
    pub id: PersonId,
    pub name: String,
    pub activity: Activity,
    pub start: YardPoint,
    pub end: YardPoint,
    pub slot: u8,
    pub slots: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct NeighborhoodView {
    /// Public activity totals for active residents, excluding the playable protagonist.
    pub routines: BTreeMap<Activity, usize>,
    /// A bounded subset with physical representations. The rest remain in Rust.
    pub street: Vec<StreetResident>,
}

impl World {
    /// An offset determines two rotating off days. The authored core crew works every day.
    pub(crate) fn works_today(person: &Person, day: u64) -> bool {
        person
            .shift_offset
            .is_none_or(|offset| (day % 7 + u64::from(offset)) % 7 < 5)
    }

    pub(crate) fn resident_activity(&self, person: &Person) -> Activity {
        if self.is_accompanying(person.id) {
            return Activity::Accompanying;
        }
        if Self::works_today(person, self.tick) {
            if person.employment == Some(self.scenario.clinic)
                && person.location == self.institutions[&self.scenario.clinic].location
            {
                return Activity::ClinicShift;
            }
            if person.employment == Some(self.scenario.factory)
                && person.location == self.institutions[&self.scenario.factory].location
            {
                return Activity::WorkshopShift;
            }
        }
        match (self.tick + u64::from(person.id.0)) % 5 {
            0 | 1 => Activity::Home,
            2 | 3 => Activity::Market,
            _ => Activity::Canal,
        }
    }

    pub(crate) fn neighborhood_view(&self, actor: Option<PersonId>) -> Option<NeighborhoodView> {
        let layout = self.scenario.neighborhood.as_ref()?;
        let clinic = &self.institutions[&self.scenario.clinic];
        if actor.is_some_and(|id| self.people[&id].location != clinic.location) {
            return None;
        }
        let mut groups: BTreeMap<Activity, Vec<&Person>> = BTreeMap::new();
        for person in self
            .people
            .values()
            .filter(|p| p.active && p.id != self.scenario.neutral_actor)
        {
            groups
                .entry(self.resident_activity(person))
                .or_default()
                .push(person);
        }
        let mut street = Vec::new();
        for path in &layout.paths {
            let Some(group) = groups.get(&path.activity) else {
                continue;
            };
            // Rotate the observed subset each day. IDs and work participation remain independent of visibility.
            let offset = self.tick as usize % group.len();
            let rotation = group
                .iter()
                .cycle()
                .skip(offset)
                .take(group.len())
                .filter(|p| {
                    self.scenario
                        .companion
                        .as_ref()
                        .is_none_or(|layout| p.id != layout.resident)
                });
            for (slot, person) in (0..path.slots).zip(rotation) {
                street.push(StreetResident {
                    id: person.id,
                    name: person.name.clone(),
                    activity: path.activity,
                    start: path.start,
                    end: path.end,
                    slot,
                    slots: path.slots,
                });
            }
        }
        Some(NeighborhoodView {
            routines: groups
                .into_iter()
                .map(|(activity, group)| (activity, group.len()))
                .collect(),
            street,
        })
    }
}
