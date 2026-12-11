//! Shared experiences are derived from events the two participants can remember.
use crate::*;
use std::collections::BTreeSet;

const JOURNAL_MEMORIES: usize = 6;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize)]
pub enum MemoryKind {
    WorkshopCrew,
    DeliveredClinicSupplies,
    AppointedDeputy,
    AskedToDeputize,
    BoughtAtCounter,
    SoldAtCounter,
    LostDelegation,
    EndedDelegation,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct SharedMemory {
    pub peer: PersonId,
    pub name: String,
    pub day: u64,
    pub kind: MemoryKind,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct RelationshipView {
    pub peer: PersonId,
    pub familiarity: u8,
    pub trust: u8,
    pub respect: u8,
    pub affection: u8,
    pub resentment: u8,
}

impl World {
    /// Directed ties survive in the indexed event ledger. Only known peers occupy entries.
    pub(crate) fn relationships(&self, actor: PersonId) -> Vec<RelationshipView> {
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
            let tie = ties.entry(peer).or_insert(RelationshipView {
                peer,
                familiarity: 0,
                trust: 0,
                respect: 0,
                affection: 0,
                resentment: 0,
            });
            let (trust, respect, affection) = match kind {
                MemoryKind::LostDelegation => {
                    tie.resentment = tie.resentment.saturating_add(5).min(100);
                    (0, 0, 0)
                }
                MemoryKind::EndedDelegation => (0, 0, 0),
                MemoryKind::WorkshopCrew => (1, 2, 1),
                MemoryKind::DeliveredClinicSupplies => (4, 3, 2),
                MemoryKind::AppointedDeputy => (4, 1, 0),
                MemoryKind::AskedToDeputize => (2, 3, 1),
                MemoryKind::BoughtAtCounter | MemoryKind::SoldAtCounter => (1, 0, 0),
            };
            tie.familiarity = tie.familiarity.saturating_add(3).min(100);
            tie.trust = tie.trust.saturating_add(trust).min(100);
            tie.respect = tie.respect.saturating_add(respect).min(100);
            tie.affection = tie.affection.saturating_add(affection).min(100);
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
                let kind = match event.kind {
                    EventKind::Produced { .. } if event.institutions == [self.scenario.factory] => {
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
                    _ => return None,
                };
                Some((event, kind))
            })
            .flat_map(move |(event, kind)| {
                event.participants.iter().filter_map(move |peer| {
                    (actor != *peer && event.audience.allows(*peer))
                        .then_some((event.tick, *peer, kind))
                })
            })
    }

    pub(crate) fn shared_memories(&self, actor: PersonId) -> Vec<SharedMemory> {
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
