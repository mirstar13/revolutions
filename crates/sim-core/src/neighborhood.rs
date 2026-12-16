//! Public district routines, projected from durable identities and the strategic day.
use crate::*;

const COURTYARD_TALK_CM: i64 = 210;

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
    #[serde(skip_serializing_if = "Option::is_none")]
    pub talk_cm: Option<i64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct NeighborhoodView {
    /// Public activity totals for active residents, excluding the playable protagonist.
    pub routines: BTreeMap<Activity, usize>,
    /// A bounded subset with physical representations. The rest remain in Rust.
    pub street: Vec<StreetResident>,
}

impl World {
    /// Rotating shifts and authored quarter days off share the attendance rule.
    pub(crate) fn works_today(&self, person: &Person) -> bool {
        self.scheduled_home(person.id).is_none()
            && person
                .shift_offset
                .is_none_or(|offset| (self.tick % 7 + u64::from(offset)) % 7 < 5)
    }

    pub(crate) fn resident_activity(&self, person: &Person) -> Activity {
        if self.is_accompanying(person.id) {
            return Activity::Accompanying;
        }
        if self.scheduled_home(person.id).is_some() {
            return Activity::Home;
        }
        if self.works_today(person) {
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
        for person in self.people.values().filter(|p| {
            p.active
                && !self
                    .spatial_layout()
                    .is_some_and(|l| l.rooms.iter().any(|r| r.location == Some(p.location)))
                && p.id != self.scenario.neutral_actor
                && self.player_character != Some(p.id)
        }) {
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
                .filter(|p| self.routine(p.id).is_none())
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
                    talk_cm: None,
                });
            }
        }
        let home_walkers: Vec<_> = groups
            .get(&Activity::Home)
            .into_iter()
            .flatten()
            .filter_map(|person| {
                if self.routine(person.id).is_some_and(|a| !a.courtyard_day) {
                    return None;
                }
                let home = self.scheduled_home(person.id)?;
                let (start, end) = home.courtyard_path();
                Some(StreetResident {
                    id: person.id,
                    name: person.name.clone(),
                    activity: Activity::Home,
                    start,
                    end,
                    slot: 0,
                    slots: 1,
                    talk_cm: Some(COURTYARD_TALK_CM),
                })
            })
            .collect();
        let street_limit: usize = layout
            .paths
            .iter()
            .map(|path| usize::from(path.slots))
            .sum();
        street.truncate(street_limit.saturating_sub(home_walkers.len()));
        street.extend(home_walkers);
        Some(NeighborhoodView {
            routines: groups
                .into_iter()
                .map(|(activity, group)| (activity, group.len()))
                .collect(),
            street,
        })
    }

    /// Ask a resident on the same courtyard route that the local adapter displays.
    pub fn courtyard_dialogue(
        &self,
        listener: PersonId,
        speaker: PersonId,
        at: YardPoint,
        peer: YardPoint,
    ) -> Result<DialogueLine> {
        if self.interiors.contains_key(&listener)
            || self.interiors.contains_key(&speaker)
            || listener == speaker
            || !self
                .people
                .get(&listener)
                .is_some_and(|person| person.active)
            || self
                .yard
                .as_ref()
                .is_some_and(|yard| yard.health(listener) == 0)
            || !crate::quarter::inside_quarter(at)
            || !at.near(peer, COURTYARD_TALK_CM)
        {
            return Err("move closer to talk to a courtyard resident".into());
        }
        let resident = self
            .neighborhood_view(Some(listener))
            .and_then(|view| {
                view.street
                    .into_iter()
                    .find(|resident| resident.id == speaker && resident.talk_cm.is_some())
            })
            .ok_or("resident is away from the courtyard")?;
        let nearest = YardPoint {
            x: resident.start.x,
            z: peer.z.clamp(resident.start.z, resident.end.z),
        };
        if !peer.near(nearest, 20) {
            return Err("resident is away from that spot".into());
        }
        let text = match self.latest_peer_memory(speaker, listener) {
            Some(MemoryKind::HelpedToSafety) => "You helped me reach the slip.",
            Some(MemoryKind::AttemptedHelp) => "I remember you trying to get me out.",
            Some(MemoryKind::ForcedToRetreat) => "I had to give up my post when you came through.",
            Some(MemoryKind::HeldCurfew) => "I was on curfew duty when I stopped you.",
            Some(MemoryKind::ResolvedIncident) => "Thanks for seeing that job through with me.",
            Some(MemoryKind::AbandonedIncident) => "You left before we could finish that job.",
            Some(MemoryKind::LeftIncident) => "I left before we could finish that job.",
            Some(MemoryKind::LostDelegation) => {
                "I still remember when you took me off cabinet duty."
            }
            Some(MemoryKind::EndedDelegation) => {
                "We used to share cabinet duty. We should talk about that."
            }
            Some(MemoryKind::AskedToDeputize) => {
                "You asked me to help run the lending cabinet. I remember."
            }
            Some(MemoryKind::AppointedDeputy) => {
                "Thanks for helping me look after the lending cabinet."
            }
            Some(MemoryKind::DeliveredClinicSupplies) => {
                "I remember bringing those supplies to the clinic with you."
            }
            Some(MemoryKind::WorkshopCrew) => {
                "We've worked on the same workshop crew. I'm off duty today."
            }
            Some(MemoryKind::SoldAtCounter) => {
                "You bought the bench tools from my counter. I hope they're serving you well."
            }
            Some(MemoryKind::BoughtAtCounter) => {
                "I remember buying the bench tools from your counter."
            }
            None => "I'm spending my day off at home. See you around the quarter.",
        };
        Ok(DialogueLine {
            speaker: resident.name,
            text,
        })
    }
}
