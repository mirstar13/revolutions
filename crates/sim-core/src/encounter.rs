//! Locally witnessed, cooperative environmental incidents. The journal stores
//! consequential choices. Walking a route and handling equipment remain local.
use crate::*;
use std::collections::BTreeSet;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RelayPartner {
    pub person: PersonId,
    pub emitter: ItemId,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SignalRules {
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub restore_receivers: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub partner: Option<RelayPartner>,
    pub emitters: [ItemId; 2],
    pub rival_emitter: ItemId,
    pub shields: u8,
    pub radius_cm: u16,
}

/// Receiver charges consumed by confirmed contacts during one round.
#[derive(Debug, Default, Clone, Copy, Serialize)]
pub struct SignalScore {
    pub round: u32,
    pub doubles: bool,
    pub partner_hits: u8,
    pub disabled_receiver: Option<PersonId>,
    pub player_hits: u8,
    pub rival_hits: u8,
}

impl SignalScore {
    fn finished(self, rules: SignalRules) -> bool {
        self.player_hits >= rules.shields || self.rival_hits >= rules.shields
    }

    fn register(
        &mut self,
        rules: SignalRules,
        beat: u8,
        recipient: PersonId,
        actor: PersonId,
        rival: PersonId,
    ) -> Result<()> {
        if self.finished(rules) || beat != self.player_hits + self.rival_hits + 1 {
            return Err("expired or out-of-sequence signal contact".into());
        }
        if recipient == rival {
            self.player_hits += 1;
        } else if recipient == actor {
            self.rival_hits += 1;
        } else {
            return Err("receiver is outside the round".into());
        }
        if self.finished(rules) {
            self.disabled_receiver = Some(recipient);
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(transparent)]
pub struct EncounterId(pub u32);

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ShiftSites {
    pub space: String,
    pub notice: YardPoint,
    pub patrol: YardPoint,
    pub retreat: YardPoint,
    pub intake: YardPoint,
    pub threshold: YardPoint,
    pub safe: YardPoint,
    pub cabinet: ContainerId,
}

#[derive(Debug, Clone, Serialize)]
pub struct ShiftReport {
    pub id: EncounterId,
    pub notice: YardPoint,
    pub phase: Option<EncounterAction>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub report: Option<String>,
    /// A stowed issue can coexist with a carried load, but cannot be used.
    pub hands_free: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct EncounterDefinition {
    pub id: EncounterId,
    pub location: LocationId,
    pub helper: PersonId,
    pub name: String,
    pub briefing: String,
    pub task: String,
    pub desk: YardPoint,
    pub station: YardPoint,
    pub contact: StationContact,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub route: Vec<YardPoint>,
    // An observed carried load can open a handling incident.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub requires_load: Option<ItemId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signal: Option<SignalRules>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub witness: Option<PersonId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exit_fixture: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub inductors: Option<[ItemId; 2]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shift: Option<ShiftSites>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum EncounterAction {
    Discover,
    Tag {
        round: u32,
        beat: u8,
        recipient: PersonId,
        emitter: ItemId,
    },
    Begin,
    BeginRelay,
    Repelled,
    Overrun,
    Escaped,
    Assist,
    Delegate,
    Assign,
    Waypoint(u8),
    Interrupt,
    Resume,
    Abandon,
}

/// Geometry needed to maintain sight lines across the slip. No incident
/// history, decisions, briefing, equipment permissions or next action.
#[derive(Debug, Serialize)]
pub struct ShiftScenery<'a> {
    pub helper: PersonId,
    pub witness: PersonId,
    pub station: YardPoint,
    pub desk: YardPoint,
    pub shift: &'a ShiftSites,
    pub rail: FixtureView,
}

#[derive(Debug, Serialize)]
pub struct EncounterView<'a> {
    pub definition: &'a EncounterDefinition,
    pub helper_name: &'a str,
    pub phase: Option<EncounterAction>,
    pub available: bool,
    pub helper_duty: &'static str,
    pub next_waypoint: usize,
    pub helper_at: YardPoint,
    pub helper_room: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub score: Option<SignalScore>,
}

impl EncounterAction {
    pub(crate) fn worker(self, actor: PersonId, helper: PersonId) -> Option<PersonId> {
        match self {
            Self::Tag { recipient, .. } => Some(recipient),
            Self::Assist => Some(actor),
            Self::Overrun => Some(actor),
            Self::Repelled | Self::Delegate => Some(helper),
            _ => None,
        }
    }

    fn check(
        self,
        def: &EncounterDefinition,
        prior: Option<Self>,
        score: &mut SignalScore,
        actor: PersonId,
        at: YardPoint,
    ) -> Result<()> {
        if def.exit_fixture.is_some() {
            return match (prior, self) {
                (None, Self::Discover) if def.shift.is_some() => at.require_contact(
                    def.shift.as_ref().ok_or("missing notice")?.notice,
                    def.contact.radius(),
                ),
                (Some(Self::Discover), Self::Begin) if def.shift.is_some() => {
                    at.require_contact(def.desk, def.contact.radius())
                }
                (None, Self::Begin) => at.require_contact(def.desk, def.contact.radius()),
                (Some(Self::Begin), Self::Overrun) if def.shift.is_some() && at.z >= 525 => {
                    // A warning starts before z=400 and reaches at most 125 cm.
                    Err("outside the patrol warning area".into())
                }
                (Some(Self::Begin), Self::Repelled | Self::Overrun) => {
                    at.require_contact(def.station, 1600)
                }
                (Some(Self::Repelled), Self::Escaped) => {
                    at.require_contact(def.station, def.contact.radius())
                }
                _ => Err("pump house transition unavailable".into()),
            };
        }
        if let Some(rules) = def.signal {
            let active = matches!(
                prior,
                Some(Self::Begin | Self::BeginRelay | Self::Tag { .. })
            );
            match self {
                Self::Tag {
                    round,
                    beat,
                    recipient,
                    emitter,
                } if active && round == score.round => {
                    let partner_tag =
                        score.doubles && rules.partner.is_some_and(|p| p.emitter == emitter);
                    if (recipient == actor && emitter != rules.rival_emitter)
                        || (recipient != actor
                            && !rules.emitters.contains(&emitter)
                            && !partner_tag)
                    {
                        return Err("invalid signal source".into());
                    }
                    at.require_contact(def.station, i64::from(rules.radius_cm))?;
                    score.register(rules, beat, recipient, actor, def.helper)?;
                    score.partner_hits += u8::from(partner_tag);
                    return Ok(());
                }
                Self::BeginRelay if rules.partner.is_none() => {
                    return Err("no partner assigned".into());
                }
                Self::Begin | Self::BeginRelay
                    if prior.is_none() || prior == Some(Self::Abandon) || score.finished(rules) => {
                }
                Self::Abandon if active && !score.finished(rules) => (),
                _ => return Err("signal round unavailable".into()),
            }
        } else if !self.accepts(prior, def.route.len()) {
            return Err("incident transition unavailable".into());
        }
        at.require_contact(
            self.destination(def),
            if matches!(self, Self::Waypoint(_)) {
                35
            } else {
                def.contact.radius()
            },
        )
    }

    fn accepts(self, previous: Option<Self>, route_len: usize) -> bool {
        use EncounterAction::*;
        match self {
            Discover | Repelled | Overrun | Escaped | Tag { .. } | BeginRelay => false,
            Begin => previous.is_none(),
            Assign => route_len > 0 && matches!(previous, Some(Begin | Resume)),
            Waypoint(n) => {
                usize::from(n) < route_len
                    && previous == Some(if n == 0 { Assign } else { Waypoint(n - 1) })
            }
            Delegate if route_len > 0 => previous == Some(Waypoint((route_len - 1) as u8)),
            Interrupt => matches!(previous, Some(Begin | Resume | Assign | Waypoint(_))),
            Assist | Delegate => matches!(previous, Some(Begin | Resume)),
            Resume => previous == Some(Interrupt),
            Abandon => matches!(
                previous,
                Some(Begin | Resume | Interrupt | Assign | Waypoint(_))
            ),
        }
    }

    fn destination(self, def: &EncounterDefinition) -> YardPoint {
        if let Self::Waypoint(i) = self {
            return def.route.get(usize::from(i)).copied().unwrap_or(def.desk);
        }
        if self == Self::Assist || self == Self::Delegate && !def.route.is_empty() {
            def.station
        } else {
            def.desk
        }
    }
}

impl Scenario {
    pub(crate) fn validate_encounters(&self) -> Result<()> {
        let mut ids = BTreeSet::new();
        let mut helpers = BTreeSet::new();
        for def in &self.encounters {
            if let Some(sites) = &def.shift {
                let map = self.spatial.as_ref().ok_or("missing incident layout")?;
                if self.campaign.as_ref().is_none_or(|c| c.version < 6)
                    || map.site(&sites.space) != Some(def.location)
                    || !map
                        .exterior
                        .as_ref()
                        .is_some_and(|id| map.contains(id, sites.notice))
                    || ![
                        def.desk,
                        def.station,
                        sites.patrol,
                        sites.retreat,
                        sites.intake,
                        sites.threshold,
                        sites.safe,
                    ]
                    .into_iter()
                    .all(|at| map.contains(&sites.space, at))
                    || !map.connections.iter().any(|c| {
                        c.ends.iter().any(|end| {
                            end.space == sites.space
                                && (map.connected(&sites.space) || end.at == def.desk)
                        })
                    })
                    || !self.inventory.as_ref().is_some_and(|i| {
                        i.containers.iter().any(|c| {
                            c.id == sites.cabinet
                                && c.at == def.desk
                                && c.location == def.location
                                && c.contact == def.contact
                                && c.access
                                    == (ContainerAccess::Personal {
                                        resident: self.neutral_actor,
                                    })
                        })
                    })
                {
                    return Err("invalid Salt House assignment or site".into());
                }
            }
            if def.id.0 == 0
                || !ids.insert(def.id)
                || !helpers.insert(def.helper)
                || !self
                    .people
                    .iter()
                    .any(|p| p.id == def.helper && p.location == def.location)
                || def.requires_load.is_some_and(|id| {
                    id.0 == 0
                        || self
                            .inventory
                            .as_ref()
                            .is_some_and(|layout| !layout.items.iter().any(|item| item.id == id))
                })
                || def.route.len() > 16
                || def.route.iter().any(|at| {
                    self.spatial
                        .as_ref()
                        .is_some_and(|s| s.room_at(def.location, *at).is_none())
                })
                || def.signal.is_some_and(|r| {
                    !(1..=5).contains(&r.shields)
                        || !(300..=1000).contains(&r.radius_cm)
                        || !def.station.near(def.desk, i64::from(r.radius_cm))
                })
                || def.signal.and_then(|s| s.partner).is_some_and(|p| {
                    p.person == def.helper
                        || !self
                            .encounters
                            .iter()
                            .any(|d| d.helper == p.person && d.location == def.location)
                        || self.inventory.as_ref().is_some_and(|l| {
                            !l.items
                                .iter()
                                .any(|i| i.id == p.emitter && i.issued_to == Some(p.person))
                        })
                })
                || def.exit_fixture.is_some() != def.witness.is_some()
                || def.exit_fixture.is_some() != def.inductors.is_some()
                || def.inductors.is_some_and(|ids| {
                    ids[0] == ids[1]
                        || !ids.iter().all(|id| {
                            self.inventory.as_ref().is_some_and(|l| {
                                l.items.iter().any(|i| {
                                    i.id == *id
                                        && if let Some(sites) = &def.shift {
                                            i.initial_container == sites.cabinet
                                                && i.issued_to
                                                    == (*id == ids[1]).then_some(def.helper)
                                        } else {
                                            i.issued_to.is_some()
                                        }
                                })
                            })
                        })
                })
                || def.exit_fixture.as_ref().is_some_and(|id| {
                    def.signal.is_some()
                        || !self.furniture.iter().any(|f| {
                            f.id == *id && f.location == def.location && f.at == def.station
                        })
                })
                || def.witness.is_some_and(|id| {
                    id == def.helper
                        || !self
                            .people
                            .iter()
                            .any(|p| p.id == id && p.location == def.location)
                })
                || !def.contact.valid()
                || def.desk.near(def.station, 2 * def.contact.radius())
                || [&def.name, &def.briefing, &def.task]
                    .iter()
                    .any(|s| s.trim().is_empty())
            {
                return Err("invalid encounter definition or participant".into());
            }
        }
        Ok(())
    }
}

impl World {
    fn check_inductor(
        &self,
        def: &EncounterDefinition,
        actor: PersonId,
        action: EncounterAction,
    ) -> Result<()> {
        if let Some([player, marshal]) = def.inductors {
            let issued = match action {
                EncounterAction::Begin if def.shift.is_some() => true, // issued atomically on Begin
                EncounterAction::Begin | EncounterAction::Repelled => {
                    self.item_is_issued(actor, player)
                }
                EncounterAction::Overrun => self.item_is_issued(def.helper, marshal),
                _ => true,
            };
            if !issued {
                return Err("inductor not issued to participant".into());
            }
        }
        Ok(())
    }

    fn seal_encounter(&self, fixture: &str) -> Option<&EncounterDefinition> {
        self.scenario
            .encounters
            .iter()
            .find(|def| def.exit_fixture.as_deref() == Some(fixture))
    }

    /// District fixtures keep their original public record. The local shift
    /// seal carries the same knowledge boundary as the incident it belongs to.
    pub(crate) fn fixture_audience(&self, fixture: &str, actor: PersonId) -> Audience {
        let Some(def) = self.seal_encounter(fixture).filter(|d| d.shift.is_some()) else {
            return Audience::Public;
        };
        Audience::Restricted([actor, def.helper].into_iter().chain(def.witness).collect())
    }

    fn check_seal(
        &self,
        def: Option<&EncounterDefinition>,
        actor: PersonId,
        action: FurnitureAction,
        prior: Option<(PersonId, EncounterAction)>,
    ) -> Result<()> {
        match (def, action) {
            (Some(d), FurnitureAction::Induction { item, from })
                if prior.is_some_and(|(owner, phase)| {
                    owner == actor
                        && matches!(phase, EncounterAction::Begin | EncounterAction::Repelled)
                }) && d.inductors.is_some_and(|pair| pair[0] == item)
                    && self.item_is_issued(actor, item) =>
            {
                from.require_contact(d.station, 1600)
            }
            (Some(_), _) | (None, FurnitureAction::Induction { .. }) => {
                Err("fixture cannot receive this discharge".into())
            }
            _ => Ok(()),
        }
    }

    pub(crate) fn check_fixture_source(
        &self,
        id: &str,
        actor: PersonId,
        action: FurnitureAction,
    ) -> Result<()> {
        let def = self.seal_encounter(id);
        if def.is_some_and(|d| d.shift.is_some())
            && (self.player_character != Some(actor) || !self.hands_free(actor))
        {
            return Err("unavailable shift equipment".into());
        }
        let prior = def
            .and_then(|d| self.latest_encounter(d))
            .map(|(e, phase)| (e.participants[0], phase));
        self.check_seal(def, actor, action, prior)
    }

    fn latest_encounter(&self, def: &EncounterDefinition) -> Option<(&Event, EncounterAction)> {
        // Reading the quay notice is private to the reader. The marshal
        // and witness join the history only once Mira intervenes.
        let index = if def.shift.is_some() {
            self.scenario.neutral_actor
        } else {
            def.helper
        };
        self.history
            .people
            .get(&index)?
            .iter()
            .rev()
            .find_map(|id| {
                let event = self.events.get(id.0.checked_sub(1)? as usize)?;
                match event.kind {
                    EventKind::EncounterChanged { encounter, action } if encounter == def.id => {
                        Some((event, action))
                    }
                    _ => None,
                }
            })
    }

    fn signal_score(&self, def: &EncounterDefinition, actor: PersonId) -> SignalScore {
        let mut score = SignalScore::default();
        for id in self
            .history
            .people
            .get(&def.helper)
            .into_iter()
            .flatten()
            .rev()
        {
            if let Some(event) = self.events.get(id.0 as usize - 1)
                && let EventKind::EncounterChanged { encounter, action } = event.kind
                && encounter == def.id
            {
                match action {
                    EncounterAction::Tag { recipient, .. } if recipient == actor => {
                        score.rival_hits += 1
                    }
                    EncounterAction::Tag { emitter, .. } => {
                        score.player_hits += 1;
                        score.partner_hits += u8::from(
                            def.signal
                                .and_then(|s| s.partner)
                                .is_some_and(|p| p.emitter == emitter),
                        );
                    }
                    EncounterAction::Begin | EncounterAction::BeginRelay => {
                        score.doubles = action == EncounterAction::BeginRelay;
                        score.round = event.id.0;
                        break;
                    }
                    _ => (),
                }
            }
        }
        if let Some(rules) = def.signal
            && score.finished(rules)
        {
            score.disabled_receiver = Some(if score.player_hits == rules.shields {
                def.helper
            } else {
                actor
            });
        }
        score
    }

    fn hands_free(&self, actor: PersonId) -> bool {
        !self
            .inventory
            .as_ref()
            .is_some_and(|i| i.carried(actor).is_some())
            && !self
                .district_view(Some(actor))
                .is_some_and(|d| d.carrying > 0)
            && !self
                .waterfront_view(Some(actor))
                .is_some_and(|w| w.carrying_spare)
            && !self
                .yard
                .as_ref()
                .zip(self.scenario.yard.as_ref())
                .is_some_and(|(yard, map)| {
                    yard.view(map, Some(actor)).cartridge == Some(yard::CartridgeStatus::Carried)
                })
    }

    fn encounter_available(&self, actor: PersonId, def: &EncounterDefinition) -> bool {
        if def.shift.is_some() && !self.hands_free(actor) {
            return false;
        }
        def.requires_load
            .is_none_or(|id| self.inventory.as_ref().and_then(|i| i.carried(actor)) == Some(id))
    }

    /// The street gets a public contact, plus only information learned by this actor.
    /// The full action definition and cast are projected on the mounted floor only.
    pub fn shift_report(&self, actor: PersonId) -> Option<ShiftReport> {
        let (def, sites) = self
            .scenario
            .encounters
            .iter()
            .find_map(|d| d.shift.as_ref().map(|s| (d, s)))?;
        if actor != self.scenario.neutral_actor || !self.people.get(&actor)?.active {
            return None;
        }
        let phase = self
            .latest_encounter(def)
            .filter(|(e, _)| e.audience.allows(actor))
            .map(|(_, a)| a);
        let local = self.space(actor) == Some(&sites.space);
        let opened = def
            .exit_fixture
            .as_ref()
            .is_some_and(|id| self.broken_furniture.contains(id));
        let report = match phase {
            Some(EncounterAction::Escaped) => {
                Some("Mara escaped to the loading slip. The intake seal is broken.")
            }
            Some(EncounterAction::Overrun) if opened => Some(
                "The seal broke, but Orra overran you. Mara remains under curfew. Canal Clinic offers care.",
            ),
            Some(EncounterAction::Overrun) => {
                Some("Orra overran you. Mara remains under curfew. Canal Clinic offers care.")
            }
            Some(EncounterAction::Repelled) if opened => {
                Some("The rail is open. Call Mara through at the intake.")
            }
            Some(EncounterAction::Repelled) => {
                Some("Orra fell back. Break the intake seal to free Mara.")
            }
            Some(EncounterAction::Begin) if opened => {
                Some("The intake rail is open. Orra still stands between Mara and the slip.")
            }
            Some(EncounterAction::Begin) => {
                Some("Kestrel issued. Get past Orra and bring Mara out of Salt House.")
            }
            _ if phase.is_some()
                || local
                || self.history.people.get(&actor).is_some_and(|events| {
                    events.iter().any(|id| {
                        matches!(&self.events[id.0 as usize-1].kind,
                    EventKind::SpaceEntered { destination, .. } if destination == &sites.space)
                    })
                }) =>
            {
                Some(def.briefing.as_str())
            }
            _ => None,
        };
        Some(ShiftReport {
            id: def.id,
            notice: sites.notice,
            phase,
            report: report.map(str::to_owned),
            hands_free: self.hands_free(actor),
        })
    }

    pub fn shift_scenery(&self, actor: PersonId) -> Option<ShiftScenery<'_>> {
        let map = self.spatial_layout()?;
        if actor != self.scenario.neutral_actor || !map.connected(self.space(actor)?) {
            return None;
        }
        let def = self
            .scenario
            .encounters
            .iter()
            .find(|d| d.shift.is_some())?;
        let shift = def.shift.as_ref()?;
        let seal = def.exit_fixture.as_ref()?;
        let f = self.scenario.furniture.iter().find(|f| f.id == *seal)?;
        Some(ShiftScenery {
            helper: def.helper,
            witness: def.witness?,
            station: def.station,
            desk: def.desk,
            shift,
            rail: FixtureView {
                id: f.id.clone(),
                at: f.at,
                space: f.space.clone(),
                radius_cm: f.contact.radius_cm,
                profile: f.profile(),
                broken: self.broken_furniture.contains(seal),
            },
        })
    }

    pub fn encounter_views(&self, actor: PersonId) -> Result<Vec<EncounterView<'_>>> {
        let person = self
            .people
            .get(&actor)
            .filter(|p| p.active)
            .ok_or("actor unavailable")?;
        Ok(self
            .scenario
            .encounters
            .iter()
            .filter(|d| {
                if let Some(sites) = &d.shift {
                    self.space(actor) == Some(&sites.space) && actor == self.scenario.neutral_actor
                } else {
                    d.location == person.location
                }
            })
            .filter_map(|def| {
                let helper = self
                    .people
                    .get(&def.helper)
                    .filter(|p| p.active && p.location == def.location)?;
                let previous = self.latest_encounter(def);
                let phase = previous
                    .filter(|(e, _)| e.audience.allows(actor))
                    .map(|(_, a)| a);
                let next_waypoint = match phase {
                    Some(EncounterAction::Waypoint(i)) => usize::from(i) + 1,
                    _ => 0,
                };
                let helper_at = match phase {
                    Some(EncounterAction::Waypoint(i)) => def.route[usize::from(i)],
                    Some(EncounterAction::Delegate) if !def.route.is_empty() => def.station,
                    Some(EncounterAction::Repelled | EncounterAction::Escaped)
                        if def.shift.is_some() =>
                    {
                        def.shift.as_ref()?.retreat
                    }
                    _ => def.shift.as_ref().map_or(def.desk, |s| s.patrol),
                };
                let phase = phase.map(|a| match a {
                    EncounterAction::Waypoint(_) => EncounterAction::Assign,
                    EncounterAction::Tag { .. } => EncounterAction::Begin,
                    other => other,
                });
                let duty = if def.shift.is_some() {
                    match phase {
                        Some(EncounterAction::Begin) => "Patrol",
                        Some(EncounterAction::Repelled | EncounterAction::Escaped) => "Withdrawn",
                        _ => "Curfew watch",
                    }
                } else if self.winded(helper.id)
                    || self
                        .character_condition(helper.id)
                        .is_some_and(|c| c.impairment)
                    || phase == Some(EncounterAction::Interrupt)
                {
                    "Stand by"
                } else if matches!(
                    phase,
                    Some(EncounterAction::Begin | EncounterAction::Resume)
                ) {
                    "Assist"
                } else if phase == Some(EncounterAction::Assign) {
                    "Dispatched"
                } else if self.tick.is_multiple_of(2) == helper.id.0.is_multiple_of(2) {
                    "Inspect"
                } else {
                    "Staff desk"
                };
                Some(EncounterView {
                    definition: def,
                    helper_name: &helper.name,
                    phase,
                    available: (previous.is_none() || phase == Some(EncounterAction::Discover))
                        && self.encounter_available(actor, def),
                    helper_duty: duty,
                    next_waypoint,
                    helper_at,
                    helper_room: def.shift.as_ref().map(|s| s.space.as_str()).or_else(|| {
                        self.spatial_layout()
                            .and_then(|s| s.room_at(def.location, helper_at))
                            .map(|r| r.id.as_str())
                    }),
                    score: def.signal.map(|_| {
                        previous
                            .filter(|(e, _)| e.audience.allows(actor))
                            .and_then(|(e, _)| e.participants.first())
                            .map_or_else(SignalScore::default, |id| self.signal_score(def, *id))
                    }),
                })
            })
            .collect())
    }

    pub(crate) fn encounter_contact(
        &self,
        actor: &Person,
        id: EncounterId,
        action: EncounterAction,
        at: YardPoint,
    ) -> Result<(PersonId, Option<PersonId>, Option<EventId>)> {
        let def = self
            .scenario
            .encounters
            .iter()
            .find(|d| d.id == id)
            .ok_or("unknown incident")?;
        if def.shift.is_some()
            && (self.player_character != Some(actor.id) || actor.id != self.scenario.neutral_actor)
        {
            return Err("shift requires the assigned local actor".into());
        }
        if def.shift.is_some()
            && matches!(action, EncounterAction::Begin | EncounterAction::Repelled)
            && !self.hands_free(actor.id)
        {
            return Err("Free your hands before using the slip equipment.".into());
        }
        self.check_inductor(def, actor.id, action)?;
        let previous = self.latest_encounter(def);
        let signal = def.signal;
        let mut score = if signal.is_some() {
            self.signal_score(def, actor.id)
        } else {
            SignalScore::default()
        };
        let partner = signal.and_then(|s| s.partner);
        let team = action == EncounterAction::BeginRelay
            || (action != EncounterAction::Begin && score.doubles);
        let participant = partner.filter(|_| team);
        if participant.is_some_and(|p| {
            p.person == actor.id
                || self
                    .people
                    .get(&p.person)
                    .is_none_or(|a| !a.active || a.location != actor.location)
        }) {
            return Err("partner unavailable".into());
        }
        if action == EncounterAction::Begin
            && self.scenario.encounters.iter().any(|other| {
                other.signal.is_some_and(|rules| {
                    rules.partner.is_some_and(|p| p.person == def.helper)
                        && self.latest_encounter(other).is_some_and(|(event, phase)| {
                            let score = self.signal_score(other, event.participants[0]);
                            phase != EncounterAction::Abandon
                                && score.doubles
                                && !score.finished(rules)
                        })
                })
            })
        {
            return Err("helper is assigned to a relay".into());
        }
        if action == EncounterAction::BeginRelay {
            let busy = self
                .scenario
                .encounters
                .iter()
                .filter(|d| Some(d.helper) == participant.map(|p| p.person))
                .filter_map(|d| self.latest_encounter(d))
                .any(|(_, phase)| {
                    matches!(
                        phase,
                        EncounterAction::Begin
                            | EncounterAction::Resume
                            | EncounterAction::Assign
                            | EncounterAction::Waypoint(_)
                    )
                });
            if busy {
                return Err("partner is on another assignment".into());
            }
        }
        if let EncounterAction::Tag {
            emitter, recipient, ..
        } = action
        {
            let owner = if recipient == actor.id {
                def.helper
            } else {
                participant
                    .filter(|p| p.emitter == emitter)
                    .map_or(actor.id, |p| p.person)
            };
            if !self.item_is_issued(owner, emitter) {
                return Err("emitter not issued to participant".into());
            }
        }
        if action == EncounterAction::Escaped
            && !def
                .exit_fixture
                .as_ref()
                .is_some_and(|id| self.broken_furniture.contains(id))
        {
            return Err("the exit is sealed".into());
        }
        if def.witness.is_some_and(|id| {
            id == actor.id
                || self
                    .people
                    .get(&id)
                    .is_none_or(|p| !p.active || p.location != def.location)
        }) {
            return Err("shift worker unavailable".into());
        }
        if (actor.location != def.location && def.shift.is_none())
            || actor.id == def.helper
            || self
                .people
                .get(&def.helper)
                .is_none_or(|p| !p.active || p.location != def.location)
            || previous.is_some_and(|(e, _)| e.participants.first() != Some(&actor.id))
            || (action == EncounterAction::Begin && !self.encounter_available(actor.id, def))
            || !matches!(action, EncounterAction::Tag { .. })
                && !(def.shift.is_some() && action == EncounterAction::Overrun)
                && action
                    .worker(actor.id, def.helper)
                    .is_some_and(|worker| self.winded(worker))
        {
            return Err("incident unavailable for this participant or condition".into());
        }
        action.check(def, previous.map(|(_, a)| a), &mut score, actor.id, at)?;
        Ok((
            def.helper,
            participant.map(|p| p.person).or(def.witness),
            previous.map(|(e, _)| e.id),
        ))
    }

    /// One observed route point per strategic day while a task is delegated.
    /// The local frontend may instead report earlier arrivals through the same command.
    pub(crate) fn advance_crew_routes(&mut self) -> Result<()> {
        let steps: Vec<_> = self
            .scenario
            .encounters
            .iter()
            .filter_map(|def| {
                let (previous, phase) = self.latest_encounter(def)?;
                if previous.tick >= self.tick
                    || self.winded(def.helper)
                    || self
                        .character_condition(def.helper)
                        .is_some_and(|c| c.impairment)
                {
                    return None;
                }
                let index = match phase {
                    EncounterAction::Assign => 0,
                    EncounterAction::Waypoint(i) => usize::from(i) + 1,
                    _ => return None,
                };
                let owner = *previous.participants.first()?;
                if ![owner, def.helper].iter().all(|id| {
                    self.people
                        .get(id)
                        .is_some_and(|p| p.active && p.location == def.location)
                }) {
                    return None;
                }
                let (action, at) = def
                    .route
                    .get(index)
                    .map_or((EncounterAction::Delegate, def.station), |p| {
                        (EncounterAction::Waypoint(index as u8), *p)
                    });
                Some((
                    owner,
                    Command::Encounter {
                        encounter: def.id,
                        action,
                        at,
                    },
                ))
            })
            .collect();
        for (actor, command) in steps {
            self.apply(
                Envelope {
                    id: self.next_command,
                    actor,
                    command,
                },
                Origin::Autonomous,
            )?;
        }
        Ok(())
    }

    pub(crate) fn validate_encounter_history(&self) -> Result<()> {
        let mut previous = BTreeMap::new();
        let mut damaged = BTreeSet::new();
        let mut loads = BTreeMap::new();
        let mut scores = BTreeMap::new();
        let mut events = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::EncounterChanged { .. }));
        for input in &self.accepted {
            if let Command::Furniture { ref id, action, .. } = input.envelope.command {
                let def = self.seal_encounter(id);
                let prior = def
                    .and_then(|d| previous.get(&d.id))
                    .map(|(actor, phase, _)| (*actor, *phase));
                self.check_seal(def, input.envelope.actor, action, prior)?;
                if action == FurnitureAction::Rebuild {
                    damaged.remove(id);
                } else {
                    damaged.insert(id.clone());
                }
            }
            if let Command::Inventory { transfer, .. } = input.envelope.command
                && self
                    .scenario
                    .encounters
                    .iter()
                    .any(|d| d.requires_load == Some(transfer.item))
            {
                match transfer.action {
                    InventoryAction::Take | InventoryAction::Buy => {
                        loads.insert(transfer.item, input.envelope.actor);
                    }
                    InventoryAction::Store => {
                        loads.remove(&transfer.item);
                    }
                }
            }
            let Command::Encounter {
                encounter,
                action,
                at,
            } = input.envelope.command
            else {
                continue;
            };
            let def = self
                .scenario
                .encounters
                .iter()
                .find(|d| d.id == encounter)
                .ok_or("incident content missing")?;
            let actor = input.envelope.actor;
            let score: &mut SignalScore = scores.entry(encounter).or_default();
            let team = action == EncounterAction::BeginRelay
                || (action != EncounterAction::Begin && score.doubles);
            let partner = def.signal.and_then(|s| s.partner).filter(|_| team);
            let mut participants = vec![actor];
            let location = if action == EncounterAction::Discover {
                self.spatial_layout()
                    .ok_or("missing notice district")?
                    .district
            } else {
                participants.push(def.helper);
                participants.extend(partner.map(|p| p.person).or(def.witness));
                def.location
            };
            if let EncounterAction::Tag {
                emitter, recipient, ..
            } = action
            {
                let owner = if recipient == actor {
                    def.helper
                } else {
                    partner
                        .filter(|p| p.emitter == emitter)
                        .map_or(actor, |p| p.person)
                };
                if !self.item_is_issued(owner, emitter) {
                    return Err("invalid historical signal issue".into());
                }
            }
            self.check_inductor(def, actor, action)?;
            let prior = previous.get(&encounter).copied();
            let e = events.next().ok_or("missing incident event")?;
            action.check(
                def,
                prior.map(|(_, a, _)| a),
                scores.entry(encounter).or_default(),
                actor,
                at,
            )?;
            if action == EncounterAction::Escaped
                && !def
                    .exit_fixture
                    .as_ref()
                    .is_some_and(|id| damaged.contains(id))
                || prior.is_some_and(|(owner, _, _)| owner != actor)
                || (action == EncounterAction::Begin
                    && def
                        .requires_load
                        .is_some_and(|id| loads.get(&id) != Some(&actor)))
                || actor == def.helper
                || e.location != location
                || e.tick != input.tick
                || e.kind != (EventKind::EncounterChanged { encounter, action })
                || e.participants != participants
                || e.audience != Audience::Restricted(participants.into_iter().collect())
                || !e.causes.iter().copied().eq(prior.map(|(_, _, id)| id))
            {
                return Err("invalid incident history".into());
            }
            if def.signal.is_some()
                && matches!(action, EncounterAction::Begin | EncounterAction::BeginRelay)
            {
                scores.insert(
                    encounter,
                    SignalScore {
                        round: e.id.0,
                        doubles: team,
                        ..Default::default()
                    },
                );
            }
            previous.insert(encounter, (actor, action, e.id));
        }
        if events.next().is_some() {
            return Err("unjournaled incident".into());
        }
        Ok(())
    }
}
