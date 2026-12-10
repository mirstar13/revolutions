//! East Quay uses its own water inventory and a replayable repair order.
use crate::*;

const USE_CM: i64 = 210;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct WaterfrontLayout {
    pub version: u32,
    pub pump_house: InstitutionId,
    pub market_cistern: InstitutionId,
    pub controls: YardPoint,
    pub spares: YardPoint,
    pub signal_a: YardPoint,
    pub signal_b: YardPoint,
    pub market: YardPoint,
    pub crew_day: u64,
    pub full_rate: u64,
    pub standby_rate: u64,
    pub market_demand: u64,
    pub pipe_rate: u64,
    pub storage: u64,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct WaterfrontContent {
    pub layout: WaterfrontLayout,
    pub quay: Location,
    pub pump_house: Institution,
    pub market_cistern: Institution,
}

impl WaterfrontContent {
    pub fn parse(text: &str) -> Result<Self> {
        toml::from_str(text).map_err(|error| format!("waterfront: {error}"))
    }
}

impl WaterfrontLayout {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let find = |id| scenario.institutions.iter().find(|i| i.id == id);
        let pump = find(self.pump_house).ok_or("missing pump house")?;
        let market = find(self.market_cistern).ok_or("missing market cistern")?;
        let points = [
            self.controls,
            self.spares,
            self.signal_a,
            self.signal_b,
            self.market,
        ];
        if self.version != 1
            || scenario.civic.is_none()
            || pump.kind != InstitutionKind::PumpHouse
            || market.kind != InstitutionKind::MarketCistern
            || pump.location != market.location
            || pump.owner != market.owner
            || pump.officer == market.officer
            || pump.stock > self.storage
            || market.stock > self.storage
            || !(1..=90).contains(&self.crew_day)
            || !(1..self.market_demand).contains(&self.standby_rate)
            || !(self.market_demand..=self.full_rate).contains(&self.pipe_rate)
            || !(self.full_rate..=1000).contains(&self.storage)
            || scenario
                .institutions
                .iter()
                .filter(|i| i.kind.stores_water())
                .count()
                != 2
            || points.iter().any(|point| !inside_quay(*point))
            || points.iter().enumerate().any(|(i, point)| {
                points[..i]
                    .iter()
                    .any(|other| point.near(*other, 2 * USE_CM))
            })
        {
            return Err("invalid waterfront sites, stations, or water rates".into());
        }
        Ok(())
    }
}

pub(crate) fn inside_quay(point: YardPoint) -> bool {
    (1750..=4140).contains(&point.x) && (4170..=5610).contains(&point.z)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum QuayAction {
    TakeSpare,
    ReturnSpare,
    InstallSpare,
    SetSignalA,
    SetSignalB,
    StartStandby,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PumpMode {
    Offline,
    Standby,
    CrewStandby,
    Full,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
enum Spare {
    AtDepot,
    Carried(PersonId),
    Installed,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct WaterfrontState {
    mode: PumpMode,
    spare: Spare,
    signal_a: bool,
    signal_b: bool,
    last_served: u64,
}

impl Default for WaterfrontState {
    fn default() -> Self {
        Self {
            mode: PumpMode::Offline,
            spare: Spare::AtDepot,
            signal_a: false,
            signal_b: false,
            last_served: 0,
        }
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct WaterfrontView {
    pub layout: WaterfrontLayout,
    pub mode: PumpMode,
    pub spare_available: bool,
    pub carrying_spare: bool,
    pub signal_a: bool,
    pub signal_b: bool,
    pub pump_stock: u64,
    pub market_stock: u64,
    pub last_served: u64,
    pub welfare: u8,
    pub use_cm: i64,
}

#[derive(Debug, PartialEq, Eq)]
struct Flow {
    pumped: u64,
    piped: u64,
    served: u64,
    pump_stock: u64,
    market_stock: u64,
    welfare: u8,
}

impl WaterfrontState {
    fn record(&mut self, action: QuayAction, actor: PersonId) -> Result<()> {
        match action {
            QuayAction::TakeSpare if self.spare == Spare::AtDepot => {
                self.spare = Spare::Carried(actor)
            }
            QuayAction::ReturnSpare if self.spare == Spare::Carried(actor) => {
                self.spare = Spare::AtDepot
            }
            QuayAction::InstallSpare if self.spare == Spare::Carried(actor) => {
                self.spare = Spare::Installed;
                self.mode = PumpMode::Full;
            }
            QuayAction::SetSignalA if self.mode == PumpMode::Offline && !self.signal_a => {
                self.signal_a = true
            }
            QuayAction::SetSignalB if self.mode == PumpMode::Offline && !self.signal_b => {
                self.signal_b = true
            }
            QuayAction::StartStandby
                if self.mode == PumpMode::Offline && self.signal_a && self.signal_b =>
            {
                self.mode = PumpMode::Standby;
            }
            _ => return Err("that waterfront step is unavailable".into()),
        }
        Ok(())
    }

    fn flow(&self, layout: &WaterfrontLayout, pump: u64, market: u64, welfare: u8) -> Result<Flow> {
        let rate = match self.mode {
            PumpMode::Offline => 0,
            PumpMode::Standby | PumpMode::CrewStandby => layout.standby_rate,
            PumpMode::Full => layout.full_rate,
        };
        let free_pump = layout
            .storage
            .checked_sub(pump)
            .ok_or("pump storage exceeded")?;
        let free_market = layout
            .storage
            .checked_sub(market)
            .ok_or("market storage exceeded")?;
        let pumped = rate.min(free_pump);
        let piped = layout.pipe_rate.min(pump + pumped).min(free_market);
        let served = layout.market_demand.min(market + piped);
        let welfare = if served == layout.market_demand {
            welfare.saturating_add(2).min(100)
        } else if served == 0 {
            welfare.saturating_sub(2)
        } else {
            welfare
        };
        Ok(Flow {
            pumped,
            piped,
            served,
            pump_stock: pump + pumped - piped,
            market_stock: market + piped - served,
            welfare,
        })
    }

    pub(crate) fn validate(&self, world: &World, layout: &WaterfrontLayout) -> Result<()> {
        let pump = &world.institutions[&layout.pump_house];
        let market = &world.institutions[&layout.market_cistern];
        let initial = |id| {
            world
                .scenario
                .institutions
                .iter()
                .find(|i| i.id == id)
                .ok_or("water institution absent at genesis")
        };
        let initial_pump = initial(pump.id)?;
        let initial_market = initial(market.id)?;
        for (now, before) in [(pump, initial_pump), (market, initial_market)] {
            if now.kind != before.kind
                || now.location != before.location
                || now.owner != before.owner
            {
                return Err("water institution changed identity".into());
            }
        }
        if world
            .institutions
            .values()
            .filter(|i| i.kind.stores_water())
            .count()
            != 2
        {
            return Err("invalid water inventory ownership".into());
        }
        let mut history = Self::default();
        let mut pump_stock = initial_pump.stock;
        let mut market_stock = initial_market.stock;
        let mut welfare = world
            .scenario
            .locations
            .iter()
            .find(|loc| loc.id == pump.location)
            .ok_or("missing quay location")?
            .welfare;
        let mut day = 0;
        for event in &world.events {
            match event.kind {
                EventKind::QuayInteraction { action } => {
                    let [actor] = event.participants.as_slice() else {
                        return Err("invalid quay worker".into());
                    };
                    history.record(action, *actor)?;
                }
                EventKind::QuayCrewStarted => {
                    if history.mode != PumpMode::Offline || event.tick < layout.crew_day {
                        return Err("out-of-order quay maintenance".into());
                    }
                    history.mode = PumpMode::CrewStandby;
                }
                EventKind::QuayWaterDay {
                    pumped,
                    piped,
                    served,
                    welfare_after,
                } => {
                    day += 1;
                    let actual = history.flow(layout, pump_stock, market_stock, welfare)?;
                    if event.tick != day
                        || (pumped, piped, served, welfare_after)
                            != (actual.pumped, actual.piped, actual.served, actual.welfare)
                    {
                        return Err("water totals diverge from service history".into());
                    }
                    (pump_stock, market_stock, welfare) =
                        (actual.pump_stock, actual.market_stock, actual.welfare);
                    history.last_served = served;
                }
                _ => continue,
            }
            if event.location != pump.location || event.institutions != [pump.id, market.id] {
                return Err("invalid water history sites".into());
            }
        }
        if history != *self
            || day != world.tick
            || pump_stock != pump.stock
            || market_stock != market.stock
            || welfare != world.locations[&pump.location].welfare
        {
            return Err("waterfront snapshot diverges from history".into());
        }
        Ok(())
    }
}

impl World {
    pub(crate) fn waterfront_view(&self, actor: Option<PersonId>) -> Option<WaterfrontView> {
        let (state, layout) = self
            .waterfront
            .as_ref()
            .zip(self.scenario.waterfront.as_ref())?;
        let pump = &self.institutions[&layout.pump_house];
        Some(WaterfrontView {
            layout: layout.clone(),
            mode: state.mode,
            spare_available: state.spare == Spare::AtDepot,
            carrying_spare: matches!(state.spare, Spare::Carried(holder) if actor == Some(holder)),
            signal_a: state.signal_a,
            signal_b: state.signal_b,
            pump_stock: pump.stock,
            market_stock: self.institutions[&layout.market_cistern].stock,
            last_served: state.last_served,
            welfare: self.locations[&pump.location].welfare,
            use_cm: USE_CM,
        })
    }

    pub(crate) fn apply_quay(
        &mut self,
        actor: &Person,
        action: QuayAction,
        at: YardPoint,
    ) -> Result<LocalOutcome> {
        let layout = self
            .scenario
            .waterfront
            .as_ref()
            .ok_or("waterfront unavailable")?;
        let state = self.waterfront.as_mut().ok_or("waterfront unavailable")?;
        let target = match action {
            QuayAction::TakeSpare | QuayAction::ReturnSpare => layout.spares,
            QuayAction::SetSignalA => layout.signal_a,
            QuayAction::SetSignalB => layout.signal_b,
            _ => layout.controls,
        };
        if !inside_quay(at)
            || !at.near(target, USE_CM)
            || self
                .yard
                .as_ref()
                .is_some_and(|yard| yard.health(actor.id) == 0)
        {
            return Err("move to the waterfront station before acting".into());
        }
        state.record(action, actor.id)?;
        let pump = &self.institutions[&layout.pump_house];
        Ok(LocalOutcome {
            kind: EventKind::QuayInteraction { action },
            location: pump.location,
            institutions: vec![pump.id, layout.market_cistern],
            causes: vec![],
        })
    }

    pub(crate) fn waterfront_day(&mut self) -> Result<()> {
        let Some((state, layout)) = self
            .waterfront
            .as_mut()
            .zip(self.scenario.waterfront.as_ref())
        else {
            return Ok(());
        };
        let pump = &self.institutions[&layout.pump_house];
        let market = &self.institutions[&layout.market_cistern];
        let (pump_id, market_id, site) = (pump.id, market.id, pump.location);
        let crew = &self.people[&pump.officer];
        let crew_started = state.mode == PumpMode::Offline
            && self.tick >= layout.crew_day
            && crew.active
            && crew.location == site
            && Self::works_today(crew, self.tick)
            && self
                .yard
                .as_ref()
                .is_none_or(|yard| yard.health(crew.id) > 0);
        let crew_id = crew.id;
        if crew_started {
            state.mode = PumpMode::CrewStandby;
        }
        let flow = state.flow(
            layout,
            pump.stock,
            market.stock,
            self.locations[&site].welfare,
        )?;
        state.last_served = flow.served;
        self.institutions
            .get_mut(&pump_id)
            .ok_or("pump unavailable")?
            .stock = flow.pump_stock;
        self.institutions
            .get_mut(&market_id)
            .ok_or("cistern unavailable")?
            .stock = flow.market_stock;
        self.locations
            .get_mut(&site)
            .ok_or("quay unavailable")?
            .welfare = flow.welfare;
        if crew_started {
            self.emit(
                EventKind::QuayCrewStarted,
                vec![crew_id],
                site,
                vec![pump_id, market_id],
                vec![],
                vec![],
                Audience::Public,
            )?;
        }
        self.emit(
            EventKind::QuayWaterDay {
                pumped: flow.pumped,
                piped: flow.piped,
                served: flow.served,
                welfare_after: flow.welfare,
            },
            vec![],
            site,
            vec![pump_id, market_id],
            vec![],
            vec![],
            Audience::Public,
        )?;
        Ok(())
    }
}
