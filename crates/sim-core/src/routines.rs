//! Velin v5 through v8. One reservation and at most one suspended assignment per resident.
//! The caller supplies observations only for the mounted space. Strategic skips
//! run the same state machine with distance-based travel in all spaces.
use crate::{spatial::Site, *};
use std::collections::{BTreeSet, VecDeque};

pub const SECONDS: u8 = 3;
pub const INTERVALS: u8 = 80;
const CLOSE: u8 = 58;
// In centimetres per interval. Unknown collision detours may take longer.
const TRAVEL_CM: u32 = 390;

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq, PartialOrd, Ord)]
pub enum Place {
    Bed,
    Locker,
    Breakfast,
    Courtyard,
    Packing,
    Desk,
    Break,
    Reception,
    Treatment,
    Waiting,
    Market,
    Canal,
    Plaza,
    Arcade,
}
use Place::*;

impl Place {
    fn duration(self) -> u8 {
        match self {
            Packing => 16,
            Desk => 22,
            Reception | Treatment => 32,
            Breakfast | Locker => 2,
            // A short visit before the next day's conversational courtyard
            // shift. Leave the rest of the night free once it is complete.
            Courtyard => 3,
            Break => 4,
            Waiting => INTERVALS,
            Bed => 8,
            _ => 5,
        }
    }
    fn job(self) -> bool {
        matches!(self, Packing | Desk | Reception | Treatment)
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
struct Resident {
    person: PersonId,
    start: Place,
    home: Option<Place>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    locker: Option<ContainerId>,
    public: Place,
    work: Place,
}

impl Resident {
    fn clinic_staff(person: PersonId) -> Self {
        Self {
            person,
            start: Market,
            home: None,
            locker: None,
            public: Market,
            work: Treatment,
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub(crate) struct Plan {
    places: BTreeMap<Place, Site>,
    buildings: BTreeMap<String, LocationId>,
    public_areas: BTreeMap<Place, LocationId>,
    residents: Vec<Resident>,
}

// This is an allowlist for construction and validation only. A new edition
// needs its own source, fingerprint and explicit campaign version.
pub(crate) fn definition(version: u32) -> Result<&'static Plan> {
    static V5: std::sync::OnceLock<Result<Plan>> = std::sync::OnceLock::new();
    static V6: std::sync::OnceLock<Result<Plan>> = std::sync::OnceLock::new();
    static V8: std::sync::OnceLock<Result<Plan>> = std::sync::OnceLock::new();
    let (cache, source, digest) = match version {
        5 => (
            &V5,
            include_str!("../../../scenarios/velin_v5_routines.toml"),
            "ed50b30a7e01d9a625c3d0474159aca33561449e5206b6e1e0b46549424ff4b4",
        ),
        8 => (
            &V8,
            include_str!("../../../scenarios/velin_v8_routines.toml"),
            "8f9bb3b2df60836326f6de0dd283871285d10ef579676ce92b6c60d7c6d31763",
        ),
        6 | 7 => (
            &V6,
            include_str!("../../../scenarios/velin_v6_routines.toml"),
            "072d41df2d8b727fb66f33e3412c6b29536cddb58127ec1a25415265e8ecc377",
        ),
        _ => return Err(format!("unsupported resident routine version {version}")),
    };
    cache
        .get_or_init(|| {
            let source = source.replace("\r\n", "\n");
            if format!("{:x}", Sha256::digest(source.as_bytes())) != digest {
                return Err(format!(
                    "compiled Velin v{version} routine definition changed"
                ));
            }
            toml::from_str(&source).map_err(|e| e.to_string())
        })
        .as_ref()
        .map_err(Clone::clone)
}
impl Plan {
    // The target may be in a different building when an activity fails or
    // is interrupted. Index the last committed position, never the employer.
    fn location(&self, map: &SpatialLayout, position: &Site) -> Result<LocationId> {
        let room = map
            .rooms
            .iter()
            .find(|r| r.id == position.space)
            .ok_or("unknown resident space")?;
        if !room.building.is_empty() {
            return self
                .buildings
                .get(&room.building)
                .copied()
                .ok_or("unknown resident building".into());
        }
        for (place, location) in &self.public_areas {
            if position.at.near(self.places[place].at, 45) {
                return Ok(*location);
            }
        }
        Ok(map.district)
    }

    pub(crate) fn validate(&self, version: u32, s: &Scenario) -> Result<()> {
        if self != definition(version)? {
            return Err(format!(
                "routine definition does not match Velin v{version}"
            ));
        }
        let map = s.spatial.as_ref().ok_or("missing routine district")?;
        if map
            .rooms
            .iter()
            .any(|r| !r.building.is_empty() && !self.buildings.contains_key(&r.building))
            || self
                .buildings
                .values()
                .chain(self.public_areas.values())
                .any(|&id| !s.locations.iter().any(|l| l.id == id))
            || self.public_areas.keys().any(|p| {
                self.places
                    .get(p)
                    .is_none_or(|site| Some(&site.space) != map.exterior.as_ref())
            })
            || self
                .places
                .values()
                .any(|site| !map.contains(&site.space, site.at))
        {
            return Err("unsupported routine plan or contact".into());
        }
        for r in &self.residents {
            if let Some(locker) = r.locker {
                let site = &self.places[&Locker];
                let container = s
                    .inventory
                    .as_ref()
                    .and_then(|i| i.containers.iter().find(|c| c.id == locker))
                    .ok_or("missing home locker")?;
                if r.home
                    .is_none_or(|place| self.places[&place].space != site.space)
                    || container.access != (ContainerAccess::Personal { resident: r.person })
                    || !site.at.near(container.at, container.contact.radius() - 45)
                {
                    return Err("unavailable home locker".into());
                }
            }
            let institution = if matches!(r.work, Desk | Packing) {
                s.factory
            } else {
                s.clinic
            };
            if !s
                .people
                .iter()
                .any(|p| p.id == r.person && p.active && p.employment == Some(institution))
                || (r.home.is_some()
                    && s.quarter
                        .as_ref()
                        .and_then(|q| q.homes.get(1))
                        .is_none_or(|h| h.resident != r.person))
            {
                return Err("missing routine employment or residence".into());
            }
        }
        Ok(())
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub enum Reason {
    MorningMeal,
    Stow,
    Duty,
    Officer,
    NoSupplies,
    Fatigue,
    Resuming,
    OffDuty,
    ReturnHome,
    Occupied,
    Blocked,
    Reassigned,
    Closed,
    Incapacitated,
}
#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub enum Outcome {
    Completed,
    Interrupted(Reason),
    Failed(Reason),
    Resumed,
}
#[derive(Clone, Copy, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct Task {
    pub place: Place,
    pub progress: u8,
    since_rest: u8,
}
impl Task {
    fn new(place: Place) -> Self {
        Self {
            place,
            progress: 0,
            since_rest: 0,
        }
    }
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct Agent {
    pub position: Site,
    pub courtyard_day: bool,
    pub task: Option<Task>,
    pub suspended: Option<Task>,
    pub reason: Reason,
    pub performing: bool,
    pub last: Option<(Place, Outcome)>,
    pub attended: bool,
    pub crossings: u32,
    pub completions: u32,
    pub failures: u32,
    pub interruptions: u32,
    pub resumptions: u32,
    pub travel: u8,
    #[serde(default, skip_serializing_if = "is_zero")]
    offstage_travel: u8,
    retry: u8,
    attempts: u8,
    ate: bool,
    returned: bool,
    social: bool,
    abandoned: bool,
}
fn is_zero(i: &u8) -> bool {
    *i == 0
}
impl Agent {
    /// Travel since the last safe checkpoint. The local executor consumes this
    /// distance along a clear path when the floor is next brought on screen.
    pub fn offstage_cm(&self) -> u32 {
        u32::from(self.offstage_travel) * TRAVEL_CM
    }

    fn new(position: Site) -> Self {
        Self {
            position,
            courtyard_day: false,
            task: None,
            suspended: None,
            reason: Reason::OffDuty,
            performing: false,
            last: None,
            attended: false,
            crossings: 0,
            completions: 0,
            failures: 0,
            interruptions: 0,
            resumptions: 0,
            travel: 0,
            offstage_travel: 0,
            retry: 0,
            attempts: 0,
            ate: false,
            returned: false,
            social: false,
            abandoned: false,
        }
    }
    fn release(&mut self) {
        self.task = None;
        self.performing = false;
        self.travel = 0;
        self.offstage_travel = 0;
    }
    fn reserve(&mut self, task: Task, reason: Reason) {
        self.release();
        self.task = Some(task);
        self.reason = reason;
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, Eq, PartialEq, Default)]
pub struct Clock {
    pub interval: u8,
    pub agents: BTreeMap<PersonId, Agent>,
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub struct Frame {
    pub day: u64,
    pub interval: u8,
    pub space: String,
    pub samples: BTreeMap<PersonId, Sample>,
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub struct Sample {
    pub place: Place,
    pub at: YardPoint,
    pub status: Contact,
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub enum Contact {
    Moving,
    Blocked,
    Arrived,
    Cross(String),
    // The reserved task determines the link. A resident cannot choose a destination.
    Passage { before: [i32; 3], after: [i32; 3] },
}

#[derive(Clone, Debug, Serialize)]
pub struct Goal<'a> {
    pub contact: &'a Site,
    pub connection: Option<&'a str>,
    pub destination: &'a Site,
    pub required: u8,
}

impl SpatialLayout {
    // All four links are bidirectional. Stable manifest order breaks equal ties.
    fn leg<'a>(&'a self, source: &'a str, target: &'a Site, place: Place) -> Result<Goal<'a>> {
        let mut goal = Goal {
            contact: target,
            connection: None,
            destination: target,
            required: place.duration(),
        };
        if source == target.space {
            return Ok(goal);
        }
        let mut queue = VecDeque::from([target.space.as_str()]);
        let mut seen = BTreeSet::from([&*target.space]);
        while let Some(space) = queue.pop_front() {
            for c in &self.connections {
                for i in 0..2 {
                    if c.ends[i].space != space {
                        continue;
                    }
                    let other = &c.ends[1 - i];
                    if other.space == source {
                        goal.contact = other;
                        goal.connection = Some(&c.id);
                        return Ok(goal);
                    }
                    if seen.insert(other.space.as_str()) {
                        queue.push_back(&other.space);
                    }
                }
            }
        }
        Err("unreachable routine site".into())
    }
}

type Attendance = (Vec<PersonId>, Vec<PersonId>);

impl World {
    // Scenario validation precedes construction, restoration and replay.
    // Execute the campaign's own immutable contacts, including in history.
    fn routine_plan(&self) -> Result<&Plan> {
        self.campaign()
            .and_then(|c| c.routines.as_ref())
            .ok_or_else(|| "missing campaign routine definition".into())
    }

    pub fn routines(&self) -> Option<&Clock> {
        self.routines.as_ref()
    }
    pub fn routine(&self, id: PersonId) -> Option<&Agent> {
        self.routines()?.agents.get(&id)
    }
    /// Only the visible case in this resident's hands, never stored contents.
    pub fn held_case(&self, id: PersonId) -> Option<ItemId> {
        self.inventory.as_ref()?.carried(id)
    }

    fn stow(&self, r: &Resident) -> Option<InventoryTransfer> {
        let container = r.locker?;
        let item = self.held_case(r.person)?;
        let view = self.inventory_view(Some(r.person))?;
        view.containers
            .iter()
            .any(|c| c.id == container && c.can_store)
            .then_some(InventoryTransfer {
                item,
                container,
                action: InventoryAction::Store,
            })
    }
    pub(crate) fn reconsider_routines(&mut self) -> Result<()> {
        if let Some(mut clock) = self.routines.take() {
            self.choose(&mut clock)?;
            self.routines = Some(clock);
        }
        Ok(())
    }

    pub fn goal(&self, id: PersonId) -> Result<Option<Goal<'_>>> {
        let Some(agent) = self.routine(id) else {
            return Ok(None);
        };
        let Some(task) = agent.task else {
            return Ok(None);
        };
        let site = &self.routine_plan()?.places[&task.place];
        Ok(Some(self.spatial_layout().ok_or("no map")?.leg(
            &agent.position.space,
            site,
            task.place,
        )?))
    }

    pub(crate) fn start_routines(&mut self) -> Result<()> {
        if self.campaign().is_none_or(|c| c.routines.is_none()) {
            return Ok(());
        }
        let mut clock = self.routines.take().unwrap_or_default();
        clock.interval = 0;
        let layout = self.routine_plan()?;
        for a in clock.agents.values_mut() {
            // Shift duties expire at closing. A late arrival home must not
            // wake up or lose the bed reservation at the accounting boundary.
            if !a.performing || !a.task.is_some_and(|t| matches!(t.place, Bed | Break)) {
                a.release();
            }
            a.suspended = None;
            a.attended = false;
            a.ate = false;
            a.returned = false;
            a.social = false;
            a.attempts = 0;
            a.retry = 0;
            a.abandoned = false;
        }
        for r in &layout.residents {
            // A scheduled day in the courtyard retains the existing conversational
            // street projection once the resident has returned from work.
            let courtyard_day = r.home.is_some()
                && self.scheduled_home(r.person).is_some()
                && clock.agents.get(&r.person).is_some_and(|a| {
                    a.position.space == layout.places[&r.public].space
                        && a.position.at.near(layout.places[&r.public].at, 150)
                });
            let start = if self.tick == 0 { r.start } else { r.public };
            let a = clock
                .agents
                .entry(r.person)
                .or_insert_with(|| Agent::new(layout.places[&start].clone()));
            a.courtyard_day = courtyard_day;
        }
        self.choose(&mut clock)?;
        self.routines = Some(clock);
        Ok(())
    }

    fn duty(&self, r: &Resident) -> Option<Place> {
        let p = &self.people[&r.person];
        if !p.active
            || !self.works_today(p)
            || self.is_accompanying(p.id)
            || self.player_character == Some(p.id)
        {
            return None;
        }
        let job = p.employment?;
        if p.location != self.institutions.get(&job)?.location {
            return None;
        }
        if job == self.scenario.clinic {
            Some(if self.institutions[&job].officer == p.id {
                Reception
            } else {
                Treatment
            })
        } else if job == self.scenario.factory {
            Some(r.work)
        } else {
            None
        }
    }

    fn outcome(
        &mut self,
        id: PersonId,
        a: &mut Agent,
        place: Place,
        outcome: Outcome,
        fatigue: u8,
    ) -> Result<()> {
        let location = self
            .routine_plan()?
            .location(self.spatial_layout().ok_or("missing map")?, &a.position)?;
        let mut condition = self
            .character_condition(id)
            .ok_or("no resident condition")?;
        condition.fatigue = fatigue;
        self.conditions.insert(id, condition);
        a.last = Some((place, outcome));
        match outcome {
            Outcome::Failed(_) => a.failures += 1,
            Outcome::Completed => a.completions += 1,
            Outcome::Interrupted(_) => a.interruptions += 1,
            Outcome::Resumed => a.resumptions += 1,
        }
        self.emit(
            EventKind::Routine {
                place,
                position: a.position.clone(),
                outcome,
                fatigue,
            },
            vec![id],
            location,
            vec![],
            vec![],
            vec![],
            Audience::Restricted([id].into()),
        )?;
        Ok(())
    }

    fn fail(&mut self, id: PersonId, a: &mut Agent, place: Place, why: Reason) -> Result<()> {
        a.release();
        a.reason = why;
        a.attempts += 1;
        a.retry = 3;
        if a.attempts >= 2 {
            a.abandoned = true;
            a.suspended = None;
        }
        self.outcome(
            id,
            a,
            place,
            Outcome::Failed(why),
            self.character_condition(id).ok_or("no condition")?.fatigue,
        )
    }

    fn choose(&mut self, clock: &mut Clock) -> Result<()> {
        let shift = clock.interval < CLOSE;
        // A successor outside the usual cohort takes the public post, even
        // when they were previously only a lightweight street presentation.
        let mut roster = self.routine_plan()?.residents.clone();
        let officer = self.institutions[&self.scenario.clinic].officer;
        if !roster.iter().any(|r| r.person == officer)
            && self.player_character != Some(officer)
            && !self.is_accompanying(officer)
        {
            roster.push(Resident::clinic_staff(officer));
            let market = &self.routine_plan()?.places[&Market];
            clock.agents.entry(officer).or_insert_with(|| {
                let mut start = market.clone();
                if let Some(companion) = self
                    .scenario
                    .companion
                    .as_ref()
                    .filter(|c| c.resident == officer)
                {
                    start.at = companion.post;
                }
                Agent::new(start)
            });
        }
        // A temporary officer can still be standing behind the desk when
        // relieved. Keep their existing body through the rest of the day so
        // they can clear the station. Reserve one physical slot for a follower.
        for (&id, a) in &mut clock.agents {
            if roster.iter().any(|r| r.person == id) {
                continue;
            }
            if clock.interval != 0
                && roster.len() < 7
                && self.player_character != Some(id)
                && !self.is_accompanying(id)
            {
                roster.push(Resident::clinic_staff(id));
            } else if let Some(task) = a.task {
                let fatigue = self.character_condition(id).ok_or("no condition")?.fatigue;
                self.outcome(
                    id,
                    a,
                    task.place,
                    Outcome::Interrupted(Reason::Reassigned),
                    fatigue,
                )?;
            }
        }
        clock
            .agents
            .retain(|id, _| roster.iter().any(|r| r.person == *id));
        // Revoke invalid reservations before selecting replacements.
        for r in &roster {
            let Some(a) = clock.agents.get_mut(&r.person) else {
                continue;
            };
            let job = self.duty(r);
            let stock = self.institutions[&self.scenario.clinic].stock;
            if job == Some(Reception) && a.reason == Reason::Occupied {
                // A failed claim on a different seat does not bar promotion.
                a.retry = 0;
                a.abandoned = false;
                a.attempts = 0;
            }
            if let Some(task) = a.task {
                let condition = self.character_condition(r.person).ok_or("no condition")?;
                let why = if condition.impairment || condition.incapacitated() {
                    Some(Reason::Incapacitated)
                } else if self.player_character == Some(r.person)
                    || (task.place.job() && Some(task.place) != job)
                    || (task.place == Locker && self.stow(r).is_none())
                    || (task.place == r.public && job == Some(Reception) && shift && !a.attended)
                {
                    Some(Reason::Reassigned)
                } else if task.place.job() && !shift {
                    Some(Reason::Closed)
                } else if task.place == Treatment && stock == 0 {
                    Some(Reason::NoSupplies)
                } else if task.place == Waiting && (stock > 0 || !shift || job != Some(Treatment)) {
                    Some(Reason::Reassigned)
                } else {
                    None
                };
                if let Some(reason) = why {
                    a.release();
                    if reason == Reason::NoSupplies {
                        a.suspended = Some(task);
                    }
                    self.outcome(
                        r.person,
                        a,
                        task.place,
                        Outcome::Interrupted(reason),
                        condition.fatigue,
                    )?;
                }
            }
            if a.suspended.is_some_and(|t| Some(t.place) != job || !shift) {
                a.suspended = None;
            }
        }
        let mut reserved: BTreeSet<_> = clock
            .agents
            .values()
            .filter_map(|a| a.task.map(|t| t.place))
            .collect();
        for r in &roster {
            let id = r.person;
            let Some(a) = clock.agents.get_mut(&id) else {
                continue;
            };
            if a.courtyard_day || a.task.is_some() || a.abandoned || a.retry > 0 {
                continue;
            }
            let condition = self.character_condition(id).ok_or("missing condition")?;
            if self.player_character == Some(id) {
                a.reason = Reason::Reassigned;
                continue;
            }
            if condition.incapacitated() || condition.impairment {
                a.reason = Reason::Incapacitated;
                continue;
            }
            let job = self.duty(r);
            let (place, reason) = if condition.fatigue >= 70 && !a.attended {
                (Break, Reason::Fatigue)
            } else if self.stow(r).is_some() {
                (Locker, Reason::Stow)
            } else if !a.ate && r.home.is_some() && clock.interval < 10 {
                (Breakfast, Reason::MorningMeal)
            } else if let Some(work) = job.filter(|_| shift && !a.attended) {
                if work == Treatment && self.institutions[&self.scenario.clinic].stock == 0 {
                    (Waiting, Reason::NoSupplies)
                } else {
                    (
                        work,
                        if work == Reception {
                            Reason::Officer
                        } else {
                            Reason::Duty
                        },
                    )
                }
            } else if let Some(home) = r.home.filter(|_| !a.returned) {
                (home, Reason::ReturnHome)
            } else if !a.social
                && (r.home.is_none()
                    || self.scenario.quarter.as_ref().is_some_and(|q| {
                        q.homes.iter().any(|h| {
                            h.resident == id && h.rest_days.contains(&(((self.tick + 1) % 7) as u8))
                        })
                    }))
            {
                (r.public, Reason::OffDuty)
            } else {
                a.reason = Reason::OffDuty;
                continue;
            };
            if !reserved.insert(place) {
                // Having already left the room, wait for an actual vacancy
                // instead of repeatedly applying for the same occupied post.
                if a.social && matches!(place, Treatment | Waiting) {
                    a.reason = Reason::Occupied;
                    continue;
                }
                self.fail(id, a, place, Reason::Occupied)?;
                if matches!(place, Treatment | Waiting)
                    && a.position.space == self.routine_plan()?.places[&place].space
                    && !a.abandoned
                    && reserved.insert(r.public)
                {
                    a.retry = 0;
                    a.reserve(Task::new(r.public), Reason::Occupied);
                }
                continue;
            }
            if let Some(task) = a.suspended.filter(|t| t.place == place) {
                a.suspended = None;
                a.reserve(task, Reason::Resuming);
                self.outcome(id, a, place, Outcome::Resumed, condition.fatigue)?;
            } else {
                a.reserve(Task::new(place), reason);
            }
        }
        Ok(())
    }

    fn perform(&mut self, id: PersonId, a: &mut Agent, mut task: Task) -> Result<()> {
        let place = task.place;
        task.progress += 1;
        let fatigue = self
            .character_condition(id)
            .ok_or("missing condition")?
            .fatigue;
        let load = if place == Packing { 9 } else { 0 };
        task.since_rest += 1;
        let effort = fatigue.saturating_add(load * task.since_rest).min(100);
        if effort >= 70 && task.progress < place.duration() && place.job() {
            // A sustained packing stint uses the same winded threshold as the pawn.
            task.since_rest = 0;
            a.suspended = Some(task);
            a.release();
            self.outcome(id, a, place, Outcome::Interrupted(Reason::Fatigue), effort)?;
        } else if task.progress >= place.duration() {
            a.release();
            a.attempts = 0;
            let after = match place {
                Breakfast => {
                    a.ate = true;
                    fatigue
                }
                Bed => {
                    a.returned = true;
                    0
                }
                Break => 0,
                Waiting | Locker => fatigue,
                p if p.job() => {
                    a.attended = true;
                    if place == Packing {
                        effort
                    } else {
                        fatigue.saturating_add(18).min(100)
                    }
                }
                _ => {
                    a.social = true;
                    fatigue.saturating_sub(12)
                }
            };
            self.outcome(id, a, place, Outcome::Completed, after)?;
        } else {
            // Partial effort derives from progress until a durable condition change.
            a.task = Some(task)
        }
        Ok(())
    }

    fn progress(&mut self, id: PersonId, a: &mut Agent, sample: Option<&Sample>) -> Result<()> {
        let Some(task) = a.task else {
            a.retry = a.retry.saturating_sub(1);
            return Ok(());
        };
        let map = self.spatial_layout().ok_or("missing map")?;
        let goal = map.leg(
            &a.position.space,
            &self.routine_plan()?.places[&task.place],
            task.place,
        )?;
        let at = if let Some(s) = sample {
            let walking = goal.connection.filter(|id| {
                map.geometry
                    .as_ref()
                    .is_some_and(|g| g.openings.contains_key(*id))
            });
            if task.place != s.place
                || !map.contains(&a.position.space, s.at)
                || !s.at.near(a.position.at, 750 + i64::from(a.offstage_cm()))
            {
                return Err("invalid resident checkpoint".into());
            }
            a.position.at = s.at;
            a.offstage_travel = 0;
            match &s.status {
                Contact::Blocked => return self.fail(id, a, task.place, Reason::Blocked),
                Contact::Moving => {
                    a.performing = false;
                    a.travel += 1;
                    if a.travel >= 24 {
                        self.fail(id, a, task.place, Reason::Blocked)?;
                    }
                    return Ok(());
                }
                Contact::Arrived if goal.connection.is_none() => {
                    s.at.require_contact(goal.contact.at, 45)?
                }
                Contact::Passage { before, after } if walking.is_some() => {
                    let link = walking.ok_or("no scheduled passage")?;
                    let target = map.sweep(&a.position.space, link, *before, *after)?;
                    let geometry = map.geometry.as_ref().ok_or("no room placement")?;
                    let local = |space: &str, p: [i32; 3]| {
                        geometry
                            .rooms
                            .get(space)
                            .map_or(YardPoint { x: p[0], z: p[2] }, |room| room.local(p))
                    };
                    if s.at != local(&a.position.space, *before) {
                        return Err("unobserved resident passage".into());
                    }
                    let mut end = target.clone();
                    end.at = local(&target.space, *after);
                    if !map.contains(&end.space, end.at) {
                        return Err("outside destination".into());
                    }
                    a.position = end;
                    a.crossings += 1;
                    a.travel = 0;
                    return Ok(());
                }
                Contact::Cross(name)
                    if walking.is_none() && Some(name.as_str()) == goal.connection =>
                {
                    s.at.require_contact(goal.contact.at, 70)?
                }
                _ => return Err("unexpected routine contact".into()),
            }
            s.at
        } else {
            // Preserve a known safe anchor until the next logical arrival.
            if !a.performing {
                a.offstage_travel += 1;
                if !a
                    .position
                    .at
                    .near(goal.contact.at, i64::from(a.offstage_cm()))
                {
                    return Ok(());
                }
            }
            goal.contact.at
        };
        a.travel = 0;
        a.offstage_travel = 0;
        if let Some(link) = goal.connection {
            let c = map
                .connections
                .iter()
                .find(|c| c.id == link)
                .ok_or("missing link")?;
            let dest = &c.ends[usize::from(c.ends[0].space == a.position.space)].space;
            a.position = map.traverse(&a.position.space, link, dest, at)?.clone();
            a.crossings += 1;
        } else if !a.performing {
            a.position.at = at;
            a.performing = true;
        } else {
            self.perform(id, a, task)?;
        }
        Ok(())
    }

    fn interval(&mut self, frame: Option<&Frame>) -> Result<()> {
        let mut clock = self.routines.take().ok_or("no district clock")?;
        let mut used = 0;
        let mut stowing = None;
        for (&id, a) in &mut clock.agents {
            let local = frame.filter(|f| {
                a.task.is_some()
                    && self
                        .spatial_layout()
                        .is_some_and(|layout| layout.same_scene(&f.space, &a.position.space))
            });
            let sample = if let Some(f) = local {
                used += 1;
                Some(f.samples.get(&id).ok_or("missing physical resident")?)
            } else {
                None
            };
            let completed = a.completions;
            self.progress(id, a, sample)?;
            if a.completions != completed && a.last == Some((Locker, Outcome::Completed)) {
                // There is one reservable locker site. Reinstall the clock
                // before submitting so ordinary room and custody checks apply.
                stowing = Some((id, a.position.at));
            }
        }
        if frame.is_some_and(|f| used != f.samples.len()) {
            return Err("unexpected physical resident".into());
        }
        clock.interval += 1;
        self.routines = Some(clock);
        if let Some((actor, at)) = stowing {
            let transfer = self
                .routine_plan()?
                .residents
                .iter()
                .find(|r| r.person == actor)
                .and_then(|r| self.stow(r))
                .ok_or("locker no longer available")?;
            self.apply(
                Envelope {
                    id: self.next_command,
                    actor,
                    command: Command::Inventory { transfer, at },
                },
                Origin::Autonomous,
            )?;
        }
        self.reconsider_routines()
    }

    pub fn step_routines(&mut self, frame: Frame) -> Result<()> {
        let actor = self.player_controller().character;
        if self.tick >= MAX_DAYS
            || frame.day != self.tick
            || self
                .routines()
                .is_none_or(|c| c.interval != frame.interval || c.interval >= INTERVALS)
            || self.space(actor) != Some(&frame.space)
            || self.player_character != Some(actor)
        {
            return Err("unavailable or stale district interval".into());
        }
        self.stage(|w| {
            w.interval(Some(&frame))?;
            // A clock sample needs a replay input but no biographical event.
            let id = w.next_command;
            w.next_command = id.checked_add(1).ok_or("command allocator exhausted")?;
            w.accepted.push(Accepted {
                tick: w.tick,
                origin: Origin::External,
                resident_spaces: Vec::new(),
                envelope: Envelope {
                    id,
                    actor,
                    command: Command::RoutineStep(frame),
                },
            });
            Ok(())
        })
    }

    pub(crate) fn finish_routines(&mut self) -> Result<Option<Attendance>> {
        let Some(clock) = self.routines() else {
            return Ok(None);
        };
        for _ in clock.interval..INTERVALS {
            self.interval(None)?;
        }
        let present = |institution| {
            self.staff(institution)
                .into_iter()
                .filter(|&id| self.routine(id).is_none_or(|a| a.attended))
                .collect()
        };
        Ok(Some((
            present(self.scenario.factory),
            present(self.scenario.clinic),
        )))
    }

    pub(crate) fn validate_routines(&self) -> Result<()> {
        let enabled = self.campaign().is_some_and(|c| c.version >= 5);
        if enabled != self.routines.is_some() {
            return Err("routine clock version mismatch".into());
        }
        let Some(clock) = self.routines() else {
            return Ok(());
        };
        let map = self.spatial_layout().ok_or("missing district")?;
        let mut occupied = BTreeSet::new();
        if clock.interval > INTERVALS || clock.agents.len() > 8 {
            return Err("district budget exceeded".into());
        }
        for (&id, a) in &clock.agents {
            if !self.people.contains_key(&id)
                || !map.contains(&a.position.space, a.position.at)
                || a.offstage_travel > INTERVALS
                || a.task
                    .is_some_and(|t| !occupied.insert(t.place) || t.progress >= t.place.duration())
                || a.suspended
                    .is_some_and(|t| !t.place.job() || t.progress >= t.place.duration())
                || a.performing
                    && self.goal(id)?.is_none_or(|g| {
                        g.connection.is_some() || !a.position.at.near(g.contact.at, 45)
                    })
            {
                return Err("invalid resident reservation or presence".into());
            }
        }
        Ok(())
    }
}
