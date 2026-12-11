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
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct SharedMemory {
    pub peer: PersonId,
    pub name: String,
    pub day: u64,
    pub kind: MemoryKind,
}

impl World {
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
