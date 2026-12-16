//! Shared experiences are derived from events the two participants can remember.
use crate::*;
use std::collections::BTreeSet;

const JOURNAL_MEMORIES: usize = 6;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum MemoryKind {
    HelpedToSafety,
    AttemptedHelp,
    ForcedToRetreat,
    HeldCurfew,
    WorkshopCrew,
    DeliveredClinicSupplies,
    AppointedDeputy,
    AskedToDeputize,
    BoughtAtCounter,
    SoldAtCounter,
    LostDelegation,
    EndedDelegation,
    ResolvedIncident,
    AbandonedIncident,
    LeftIncident,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct SharedMemory {
    pub peer: PersonId,
    pub name: String,
    pub day: u64,
    pub kind: MemoryKind,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct RelationshipView {
    pub peer: PersonId,
    pub familiarity: u8,
    pub trust: u8,
    pub respect: u8,
    pub affection: u8,
    pub resentment: u8,
}

impl RelationshipView {
    fn new(peer: PersonId) -> Self {
        RelationshipView {
            peer,
            familiarity: 0,
            trust: 0,
            respect: 0,
            affection: 0,
            resentment: 0,
        }
    }
    fn remember(&mut self, kind: MemoryKind) {
        let (trust, respect, affection) = match kind {
            MemoryKind::HelpedToSafety => (5, 3, 1),
            MemoryKind::AttemptedHelp => (1, 1, 0),
            MemoryKind::ForcedToRetreat | MemoryKind::HeldCurfew => {
                let displaced = kind == MemoryKind::ForcedToRetreat;
                self.resentment = self
                    .resentment
                    .saturating_add(if displaced { 4 } else { 2 })
                    .min(100);
                (0, u8::from(displaced), 0)
            }
            MemoryKind::ResolvedIncident => (5, 3, 1),
            MemoryKind::LeftIncident => (0, 0, 0),
            MemoryKind::AbandonedIncident => {
                self.trust = self.trust.saturating_sub(2);
                self.resentment = self.resentment.saturating_add(2).min(100);
                (0, 0, 0)
            }
            MemoryKind::LostDelegation => {
                self.resentment = self.resentment.saturating_add(5).min(100);
                (0, 0, 0)
            }
            MemoryKind::EndedDelegation => (0, 0, 0),
            MemoryKind::WorkshopCrew => (1, 2, 1),
            MemoryKind::DeliveredClinicSupplies => (4, 3, 2),
            MemoryKind::AppointedDeputy => (4, 1, 0),
            MemoryKind::AskedToDeputize => (2, 3, 1),
            MemoryKind::BoughtAtCounter | MemoryKind::SoldAtCounter => (1, 0, 0),
        };
        self.familiarity = self.familiarity.saturating_add(3).min(100);
        self.trust = self.trust.saturating_add(trust).min(100);
        self.respect = self.respect.saturating_add(respect).min(100);
        self.affection = self.affection.saturating_add(affection).min(100);
    }
}

impl Event {
    // Only the intervention itself is remembered by the two assigned people.
    // Neither receives credit or blame for the other's encounter with Mira.
    fn memory_peers(&self, kind: MemoryKind) -> &[PersonId] {
        match kind {
            MemoryKind::HelpedToSafety
            | MemoryKind::AttemptedHelp
            | MemoryKind::ForcedToRetreat
            | MemoryKind::HeldCurfew => &self.participants[..1],
            _ => &self.participants,
        }
    }

    fn memory_kind(
        &self,
        scenario: &Scenario,
        actor: PersonId,
        current: bool,
    ) -> Option<MemoryKind> {
        let event = self;
        Some(match event.kind {
            EventKind::Produced { .. } if event.institutions == [scenario.factory] => {
                MemoryKind::WorkshopCrew
            }
            EventKind::ParcelDelivered { .. } => MemoryKind::DeliveredClinicSupplies,
            EventKind::StockPurchased { sale, .. } => {
                if actor == sale.merchant {
                    MemoryKind::SoldAtCounter
                } else {
                    MemoryKind::BoughtAtCounter
                }
            }
            EventKind::LendingOfficeChanged {
                action: LendingAction::Delegate { to },
                ..
            } => {
                if actor == to {
                    MemoryKind::AskedToDeputize
                } else {
                    MemoryKind::AppointedDeputy
                }
            }
            EventKind::LendingOfficeChanged {
                action: LendingAction::RevokeDelegate,
                ..
            } if event.participants.len() == 2 => {
                if event.participants[0] == actor {
                    MemoryKind::EndedDelegation
                } else {
                    MemoryKind::LostDelegation
                }
            }
            EventKind::EncounterChanged { encounter, action }
                if scenario
                    .consequences()
                    .is_some_and(|r| r.encounter == encounter) =>
            {
                let [_, marshal, worker] = self.participants[..] else {
                    return None;
                };
                match action {
                    EncounterAction::Escaped if actor == worker => MemoryKind::HelpedToSafety,
                    EncounterAction::Overrun if actor == worker => MemoryKind::AttemptedHelp,
                    EncounterAction::Escaped if actor == marshal => MemoryKind::ForcedToRetreat,
                    EncounterAction::Overrun if actor == marshal => MemoryKind::HeldCurfew,
                    _ => return None,
                }
            }
            EventKind::EncounterChanged {
                action: EncounterAction::Assist | EncounterAction::Delegate,
                ..
            } if current => MemoryKind::ResolvedIncident,
            EventKind::EncounterChanged {
                action: EncounterAction::Abandon,
                ..
            } if current => {
                if event.participants.first() == Some(&actor) {
                    MemoryKind::LeftIncident
                } else {
                    MemoryKind::AbandonedIncident
                }
            }
            _ => return None,
        })
    }
}

impl World {
    /// Directed ties survive in the indexed event ledger. Only known peers occupy entries.
    pub(crate) fn relationships(&self, actor: PersonId) -> Vec<RelationshipView> {
        if self.projects_social_state() {
            return self
                .social_experience
                .get(&actor)
                .into_iter()
                .flat_map(|record| record.peers.values().map(|peer| peer.tie.clone()))
                .collect();
        }
        if self
            .scenario
            .social_profiles
            .as_ref()
            .is_none_or(|profiles| profiles.version != 2)
        {
            return Vec::new();
        }
        let mut ties = BTreeMap::new();
        for (_, peer, kind) in self.shared_experiences(actor) {
            ties.entry(peer)
                .or_insert_with(|| RelationshipView::new(peer))
                .remember(kind);
        }
        ties.into_values().collect()
    }

    pub(crate) fn shared_experiences(
        &self,
        actor: PersonId,
    ) -> impl Iterator<Item = (u64, PersonId, MemoryKind)> {
        self.history
            .get(&Entity::Person(actor))
            .iter()
            .rev()
            .filter_map(move |id| {
                let event = &self.events[id.0 as usize - 1];
                if !event.audience.allows(actor) {
                    return None;
                }
                let kind =
                    event.memory_kind(&self.scenario, actor, self.projects_social_state())?;
                Some((event, kind))
            })
            .flat_map(move |(event, kind)| {
                event.memory_peers(kind).iter().filter_map(move |peer| {
                    (actor != *peer && event.audience.allows(*peer))
                        .then_some((event.tick, *peer, kind))
                })
            })
    }

    pub(crate) fn shared_memories(&self, actor: PersonId) -> Vec<SharedMemory> {
        if self.projects_social_state() {
            return self
                .social_experience
                .get(&actor)
                .into_iter()
                .flat_map(|record| record.recent.iter())
                .map(|memory| SharedMemory {
                    peer: memory.peer,
                    name: self.people[&memory.peer].name.clone(),
                    day: memory.day,
                    kind: memory.kind,
                })
                .collect();
        }
        let mut seen = BTreeSet::new();
        self.shared_experiences(actor)
            .filter(|&(_, peer, kind)| seen.insert((peer, kind)))
            .take(JOURNAL_MEMORIES)
            .map(|(day, peer, kind)| SharedMemory {
                peer,
                name: self.people[&peer].name.clone(),
                day,
                kind,
            })
            .collect()
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct PeerExperience {
    tie: RelationshipView,
    last_day: u64,
    experiences: BTreeMap<MemoryKind, EventId>,
    kind: MemoryKind,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct RecentExperience {
    peer: PersonId,
    day: u64,
    kind: MemoryKind,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct SocialExperience {
    work: i16,
    service: i16,
    autonomy: i16,
    peers: BTreeMap<PersonId, PeerExperience>,
    recent: Vec<RecentExperience>,
}

impl SocialExperience {
    pub(crate) fn evidence(&self) -> impl Iterator<Item = DeveloperMemory> + '_ {
        self.peers.iter().flat_map(|(&peer, link)| {
            link.experiences
                .iter()
                .map(move |(&kind, &cause)| DeveloperMemory { peer, kind, cause })
        })
    }

    pub(crate) fn apply_beliefs(&self, profile: &mut ResidentProfile) {
        let interval = 3 + i16::from(profile.temperament.map_or(0, |t| t.caution / 25));
        let shift = |position: i8, evidence: i16| {
            (i16::from(position) + (evidence / interval).clamp(-12, 12)).clamp(-100, 100) as i8
        };
        profile.beliefs.worker_representation =
            shift(profile.beliefs.worker_representation, self.work);
        profile.beliefs.public_services = shift(profile.beliefs.public_services, self.service);
        profile.beliefs.local_autonomy = shift(profile.beliefs.local_autonomy, self.autonomy);
    }
    pub(crate) fn recent_peers(&self, day: u64) -> impl Iterator<Item = PersonId> + '_ {
        self.peers
            .iter()
            .filter(move |(_, p)| day.saturating_sub(p.last_day) <= 14)
            .map(|(id, _)| *id)
    }
}

impl World {
    pub(crate) fn projects_social_state(&self) -> bool {
        self.scenario
            .social_profiles
            .as_ref()
            .is_some_and(|s| s.version == 3)
    }
    pub(crate) fn most_recent_peer(
        &self,
        actor: PersonId,
        kind: MemoryKind,
        eligible: impl Fn(PersonId) -> bool,
    ) -> Option<PersonId> {
        if self.projects_social_state() {
            return self
                .social_experience
                .get(&actor)?
                .peers
                .iter()
                .filter(|(peer, _)| eligible(**peer))
                .filter_map(|(peer, experience)| {
                    Some((
                        *experience.experiences.get(&kind)?,
                        std::cmp::Reverse(*peer),
                    ))
                })
                .max()
                .map(|(_, peer)| peer.0);
        }
        self.shared_experiences(actor)
            .find_map(|(_, peer, memory)| (kind == memory && eligible(peer)).then_some(peer))
    }
    pub(crate) fn latest_peer_memory(&self, actor: PersonId, peer: PersonId) -> Option<MemoryKind> {
        if self.projects_social_state() {
            return self
                .social_experience
                .get(&actor)?
                .peers
                .get(&peer)
                .map(|p| p.kind);
        }
        self.shared_experiences(actor)
            .find(|(_, id, _)| *id == peer)
            .map(|(_, _, kind)| kind)
    }
}

pub(crate) fn project_event(
    scenario: &Scenario,
    event: &Event,
    records: &mut BTreeMap<PersonId, SocialExperience>,
) {
    let (work, service, autonomy) = match event.kind {
        EventKind::IncidentInterpreted {
            autonomy_evidence, ..
        } => (0, 0, i16::from(autonomy_evidence)),
        EventKind::Produced { .. } if event.participants.len() > 1 => (1, 0, 0),
        EventKind::ParcelDelivered { .. } => (0, 2, 0),
        EventKind::Service { consumed, .. } => (
            0,
            if consumed >= scenario.service_per_day {
                1
            } else {
                -1
            },
            0,
        ),
        EventKind::EncounterChanged {
            action: EncounterAction::Assist | EncounterAction::Delegate,
            ..
        } => (1, 0, 1),
        EventKind::EncounterChanged {
            action: EncounterAction::Abandon,
            ..
        } => (0, 0, -1),
        _ => (0, 0, 0),
    };
    for &actor in event
        .participants
        .iter()
        .filter(|id| event.audience.allows(**id))
    {
        let kind = event.memory_kind(scenario, actor, true);
        if (work, service, autonomy) == (0, 0, 0) && kind.is_none() {
            continue;
        }
        let record = records.entry(actor).or_default();
        record.work = (record.work + work).clamp(-84, 84);
        record.service = (record.service + service).clamp(-84, 84);
        record.autonomy = (record.autonomy + autonomy).clamp(-84, 84);
        let Some(kind) = kind else {
            continue;
        };
        for &peer in event
            .memory_peers(kind)
            .iter()
            .rev()
            .filter(|id| **id != actor && event.audience.allows(**id))
        {
            let linked = record.peers.entry(peer).or_insert_with(|| PeerExperience {
                tie: RelationshipView::new(peer),
                last_day: event.tick,
                experiences: BTreeMap::new(),
                kind,
            });
            linked.tie.remember(kind);
            linked.last_day = event.tick;
            linked.experiences.insert(kind, event.id);
            linked.kind = kind;
            record.recent.retain(|m| m.peer != peer || m.kind != kind);
            record.recent.insert(
                0,
                RecentExperience {
                    peer,
                    day: event.tick,
                    kind,
                },
            );
            record.recent.truncate(JOURNAL_MEMORIES);
        }
    }
}
