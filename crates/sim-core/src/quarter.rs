//! Residences and a contribution-based civic vote over a local reserve allocation.
use crate::*;
use std::collections::BTreeSet;

const REACH: i64 = 210;

pub(crate) fn inside_quarter(point: YardPoint) -> bool {
    (-3490..=-1681).contains(&point.x) && (3900..=5600).contains(&point.z)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum QuarterProject {
    WorkshopLamps,
    MeetingShelves,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum QuarterResolution {
    NoQuorum,
    ReserveShort,
    Built(QuarterProject),
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Residence {
    pub resident: PersonId,
    pub at: YardPoint,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub rest_days: Vec<u8>,
}

impl Residence {
    pub(crate) fn courtyard_path(&self) -> (YardPoint, YardPoint) {
        (
            YardPoint {
                x: self.at.x,
                z: self.at.z + 330,
            },
            YardPoint {
                x: self.at.x,
                z: self.at.z + 470,
            },
        )
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct QuarterLayout {
    pub version: u32,
    pub location: LocationId,
    pub closes_day: u64,
    pub quorum: u8,
    pub cost: u64,
    pub tie_breaker: QuarterProject,
    pub lamps_station: YardPoint,
    pub shelves_station: YardPoint,
    pub homes: Vec<Residence>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct QuarterContent {
    pub layout: QuarterLayout,
    pub location: Location,
}

impl QuarterContent {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("workers' quarter: {error}"))
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct ResidenceView {
    pub at: YardPoint,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub resident: Option<PersonId>,
}

#[derive(Debug, Clone, Serialize)]
pub struct QuarterView {
    pub name: String,
    pub homes: Vec<ResidenceView>,
    pub lamps_station: YardPoint,
    pub shelves_station: YardPoint,
    pub use_cm: i64,
    pub closes_day: u64,
    pub cost: u64,
    pub lamps_votes: u8,
    pub shelves_votes: u8,
    pub can_vote: bool,
    pub own_vote: Option<QuarterProject>,
    pub resolution: Option<QuarterResolution>,
}

#[derive(Default)]
struct Ballots {
    lamps: u8,
    shelves: u8,
    voters: BTreeSet<PersonId>,
    events: Vec<EventId>,
}

impl Ballots {
    fn record(&mut self, voter: PersonId, project: QuarterProject, event: EventId) -> Result<()> {
        if !self.voters.insert(voter) {
            return Err("a ballot already exists for this resident".into());
        }
        match project {
            QuarterProject::WorkshopLamps => self.lamps += 1,
            QuarterProject::MeetingShelves => self.shelves += 1,
        }
        self.events.push(event);
        Ok(())
    }
}

impl Scenario {
    pub fn with_quarter(mut self, content: QuarterContent) -> Result<Self> {
        if self.quarter.is_some() || content.location.id != content.layout.location {
            return Err("invalid workers' quarter location".into());
        }
        self.quarter = Some(content.layout);
        self.locations.push(content.location);
        self.validate()?;
        Ok(self)
    }
}

impl QuarterLayout {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let civic = scenario
            .civic
            .as_ref()
            .ok_or("quarter needs the civic plaza")?;
        let reserve = scenario
            .institutions
            .iter()
            .find(|i| i.id == civic.office)
            .ok_or("quarter needs a civic reserve")?;
        if self.version != 1
            || scenario.workshop.is_none()
            || self.location == reserve.location
            || !scenario.locations.iter().any(|location| {
                location.id == self.location && location.parent == Some(reserve.location)
            })
            || !(2..=MAX_DAYS).contains(&self.closes_day)
            || !(1..=reserve.stock).contains(&self.cost)
            || self.homes.is_empty()
            || self.homes.len() > 3
            || !(1..=self.homes.len()).contains(&usize::from(self.quorum))
            || self.lamps_station.near(self.shelves_station, 2 * REACH)
            || [self.lamps_station, self.shelves_station]
                .into_iter()
                .any(|at| !(-3220..=-2010).contains(&at.x) || !(5120..=5360).contains(&at.z))
        {
            return Err("invalid workers' quarter plan or charter".into());
        }
        for (index, home) in self.homes.iter().enumerate() {
            if !(-3230..=-2140).contains(&home.at.x)
                || home.at.z != 4190
                || home.rest_days.iter().any(|day| *day >= 7)
                || home.rest_days.iter().collect::<BTreeSet<_>>().len() != home.rest_days.len()
                || !scenario
                    .people
                    .iter()
                    .any(|person| person.id == home.resident && person.active)
                || self.homes[..index]
                    .iter()
                    .any(|other| other.resident == home.resident || other.at.near(home.at, 460))
            {
                return Err("invalid workers' quarter residence".into());
            }
        }
        Ok(())
    }

    fn resolution(&self, ballots: &Ballots, available: u64) -> (QuarterResolution, u64) {
        if ballots.lamps + ballots.shelves < self.quorum {
            return (QuarterResolution::NoQuorum, 0);
        }
        if available < self.cost {
            return (QuarterResolution::ReserveShort, 0);
        }
        let project = match ballots.lamps.cmp(&ballots.shelves) {
            std::cmp::Ordering::Greater => QuarterProject::WorkshopLamps,
            std::cmp::Ordering::Less => QuarterProject::MeetingShelves,
            std::cmp::Ordering::Equal => self.tie_breaker,
        };
        (QuarterResolution::Built(project), self.cost)
    }

    fn station(&self, project: QuarterProject) -> YardPoint {
        match project {
            QuarterProject::WorkshopLamps => self.lamps_station,
            QuarterProject::MeetingShelves => self.shelves_station,
        }
    }

    fn resident(&self, person: PersonId) -> bool {
        self.homes.iter().any(|home| home.resident == person)
    }

    pub(crate) fn validate_history(&self, world: &World) -> Result<()> {
        let reserve = world.quarter_reserve()?;
        let mut ballots = Ballots::default();
        let mut closed = false;
        for event in world.quarter_events(self.location) {
            match event.kind {
                EventKind::QuarterBallot { project } => {
                    let [voter] = event.participants.as_slice() else {
                        return Err("invalid quarter voter".into());
                    };
                    let [evidence] = event.causes.as_slice() else {
                        return Err("missing quarter ballot work record".into());
                    };
                    if closed
                        || event.tick > self.closes_day
                        || event.location != self.location
                        || event.institutions != [reserve]
                        || !self.resident(*voter)
                        || event.audience != Audience::Restricted([*voter].into())
                        || !world.quarter_work_event(&world.events[evidence.0 as usize - 1], *voter)
                    {
                        return Err("invalid quarter ballot record".into());
                    }
                    ballots.record(*voter, project, event.id)?;
                }
                EventKind::QuarterClosed {
                    resolution,
                    lamps_votes,
                    shelves_votes,
                    supplies_spent,
                } => {
                    if closed
                        || event.tick != self.closes_day
                        || event.location != self.location
                        || event.institutions != [reserve]
                        || !event.participants.is_empty()
                        || event.audience != Audience::Public
                        || event.causes != ballots.events
                        || (lamps_votes, shelves_votes) != (ballots.lamps, ballots.shelves)
                        || (resolution, supplies_spent)
                            != self.resolution(&ballots, world.reserve_before(reserve, event.id)?)
                    {
                        return Err("invalid quarter decision record".into());
                    }
                    closed = true;
                }
                _ => {}
            }
        }
        if closed != (world.tick >= self.closes_day) {
            return Err("quarter decision does not match the campaign clock".into());
        }
        if world.reserve_before(reserve, EventId(world.next_event))?
            != world.institutions[&reserve].stock
        {
            return Err("civic reserve stock does not match quarter and courier history".into());
        }
        Ok(())
    }
}

impl World {
    pub(crate) fn scheduled_home(&self, person: PersonId) -> Option<&Residence> {
        let day = (self.tick % 7) as u8;
        self.scenario
            .quarter
            .as_ref()?
            .homes
            .iter()
            .find(|home| home.resident == person && home.rest_days.contains(&day))
    }

    fn quarter_reserve(&self) -> Result<InstitutionId> {
        self.scenario
            .civic
            .as_ref()
            .map(|layout| layout.office)
            .ok_or("civic reserve unavailable".into())
    }

    fn reserve_before(&self, reserve: InstitutionId, before: EventId) -> Result<u64> {
        let initial = self
            .scenario
            .institutions
            .iter()
            .find(|i| i.id == reserve)
            .ok_or("civic reserve unavailable")?
            .stock;
        self.history
            .get(&Entity::Institution(reserve))
            .iter()
            .take_while(|id| **id < before)
            .map(|id| &self.events[id.0 as usize - 1])
            .try_fold(initial, |stock, event| {
                match event.kind {
                    EventKind::ShipmentDispatched { amount, .. }
                        if event.institutions.first() == Some(&reserve) =>
                    {
                        stock.checked_sub(amount)
                    }
                    EventKind::ShipmentArrived { amount } if event.institutions == [reserve] => {
                        stock.checked_add(amount)
                    }
                    EventKind::QuarterClosed { supplies_spent, .. } => {
                        stock.checked_sub(supplies_spent)
                    }
                    _ => Some(stock),
                }
                .ok_or_else(|| "invalid civic reserve balance before quarter decision".into())
            })
    }

    fn quarter_events(&self, location: LocationId) -> impl Iterator<Item = &Event> {
        self.history
            .get(&Entity::Location(location))
            .iter()
            .map(|id| &self.events[id.0 as usize - 1])
    }

    pub(crate) fn quarter_work_event(&self, event: &Event, person: PersonId) -> bool {
        matches!(
            event.kind,
            EventKind::WorkshopCompleted { .. } | EventKind::Produced { .. }
        ) && event.institutions == [self.scenario.factory]
            && event.participants.contains(&person)
    }

    pub(crate) fn quarter_work(&self, person: PersonId) -> Option<EventId> {
        self.history
            .get(&Entity::Person(person))
            .iter()
            .rev()
            .copied()
            .find(|id| self.quarter_work_event(&self.events[id.0 as usize - 1], person))
    }

    fn quarter_balances(
        &self,
        layout: &QuarterLayout,
    ) -> Result<(Ballots, Option<QuarterResolution>)> {
        let mut ballots = Ballots::default();
        let mut result = None;
        for event in self.quarter_events(layout.location) {
            match event.kind {
                EventKind::QuarterBallot { project } => {
                    let [voter] = event.participants.as_slice() else {
                        return Err("invalid quarter voter".into());
                    };
                    ballots.record(*voter, project, event.id)?;
                }
                EventKind::QuarterClosed { resolution, .. } => result = Some(resolution),
                _ => {}
            }
        }
        Ok((ballots, result))
    }

    pub(crate) fn quarter_view(&self, actor: Option<PersonId>) -> Result<Option<QuarterView>> {
        let Some(layout) = self.scenario.quarter.as_ref() else {
            return Ok(None);
        };
        let (ballots, result) = self.quarter_balances(layout)?;
        let own_vote = actor.and_then(|actor| {
            self.quarter_events(layout.location)
                .find_map(|event| match event.kind {
                    EventKind::QuarterBallot { project } if event.participants == [actor] => {
                        Some(project)
                    }
                    _ => None,
                })
        });
        Ok(Some(QuarterView {
            name: self.locations[&layout.location].name.clone(),
            homes: layout
                .homes
                .iter()
                .map(|home| ResidenceView {
                    at: home.at,
                    resident: actor
                        .is_none_or(|id| id == home.resident)
                        .then_some(home.resident),
                })
                .collect(),
            lamps_station: layout.lamps_station,
            shelves_station: layout.shelves_station,
            use_cm: REACH,
            closes_day: layout.closes_day,
            cost: layout.cost,
            lamps_votes: ballots.lamps,
            shelves_votes: ballots.shelves,
            can_vote: result.is_none()
                && actor.is_some_and(|id| {
                    layout.resident(id)
                        && own_vote.is_none()
                        && self.quarter_work(id).is_some()
                        && self.yard.as_ref().is_none_or(|yard| yard.health(id) > 0)
                }),
            own_vote,
            resolution: result,
        }))
    }

    pub(crate) fn quarter_ballot(
        &self,
        actor: &Person,
        project: QuarterProject,
        at: YardPoint,
        origin: Origin,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .quarter
            .as_ref()
            .ok_or("workers' quarter unavailable")?;
        let vote_open = match origin {
            Origin::External => self.tick < layout.closes_day,
            Origin::Autonomous => {
                self.tick == layout.closes_day && self.player_character != Some(actor.id)
            }
        };
        let (ballots, result) = self.quarter_balances(layout)?;
        if !vote_open
            || result.is_some()
            || !layout.resident(actor.id)
            || ballots.voters.contains(&actor.id)
            || self
                .yard
                .as_ref()
                .is_some_and(|yard| yard.health(actor.id) == 0)
        {
            return Err("quarter ballot unavailable to this resident".into());
        }
        at.require_contact(layout.station(project), REACH)?;
        let work = self
            .quarter_work(actor.id)
            .ok_or("contribute at the workshop before voting")?;
        Ok(LocalOutcome {
            kind: EventKind::QuarterBallot { project },
            location: layout.location,
            institutions: vec![self.quarter_reserve()?],
            causes: vec![work],
        })
    }

    pub(crate) fn quarter_day(&mut self) -> Result<()> {
        let Some(layout) = self
            .scenario
            .quarter
            .as_ref()
            .filter(|layout| layout.closes_day == self.tick)
            .cloned()
        else {
            return Ok(());
        };
        let (previous, _) = self.quarter_balances(&layout)?;
        for home in &layout.homes {
            let id = home.resident;
            if self.player_character == Some(id)
                || previous.voters.contains(&id)
                || !self.people[&id].active
                || self.yard.as_ref().is_some_and(|yard| yard.health(id) == 0)
                || self.quarter_work(id).is_none()
            {
                continue;
            }
            let project = if self
                .scenario
                .social_profiles
                .as_ref()
                .and_then(|profiles| profiles.resident(id))
                .is_some_and(|profile| profile.civic_engagement >= 60)
            {
                QuarterProject::MeetingShelves
            } else {
                QuarterProject::WorkshopLamps
            };
            self.apply(
                Envelope {
                    id: self.next_command,
                    actor: id,
                    command: Command::QuarterBallot {
                        project,
                        at: layout.station(project),
                    },
                },
                Origin::Autonomous,
            )?;
        }
        let reserve = self.quarter_reserve()?;
        let (ballots, _) = self.quarter_balances(&layout)?;
        let (resolution, supplies_spent) =
            layout.resolution(&ballots, self.institutions[&reserve].stock);
        if supplies_spent > 0 {
            self.institutions
                .get_mut(&reserve)
                .ok_or("civic reserve unavailable")?
                .withdraw_supplies(supplies_spent)?;
            self.consumed = self
                .consumed
                .checked_add(supplies_spent)
                .ok_or("project materials overflow")?;
        }
        self.emit(
            EventKind::QuarterClosed {
                resolution,
                lamps_votes: ballots.lamps,
                shelves_votes: ballots.shelves,
                supplies_spent,
            },
            vec![],
            layout.location,
            vec![reserve],
            vec![],
            ballots.events,
            Audience::Public,
        )?;
        Ok(())
    }
}
