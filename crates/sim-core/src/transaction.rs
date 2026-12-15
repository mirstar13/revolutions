//! Stage the mutable world while retaining the committed journal's allocations.
use super::{Result, World};
use std::mem;

struct JournalCheckpoint {
    events: usize,
    claims: usize,
    accepted: usize,
}

struct Transaction<'a> {
    original: &'a mut World,
    staged: World,
    checkpoint: Option<JournalCheckpoint>,
}

impl<'a> Transaction<'a> {
    fn begin(original: &'a mut World) -> Self {
        let events = mem::take(&mut original.events);
        let claims = mem::take(&mut original.claims);
        let accepted = mem::take(&mut original.accepted);
        let history = mem::take(&mut original.history);
        let checkpoint = Some(JournalCheckpoint {
            events: events.len(),
            claims: claims.len(),
            accepted: accepted.len(),
        });
        let mut staged = original.clone();
        staged.events = events;
        staged.claims = claims;
        staged.accepted = accepted;
        staged.history = history;
        Self {
            original,
            staged,
            checkpoint,
        }
    }

    fn commit(mut self) {
        mem::swap(self.original, &mut self.staged);
        self.checkpoint = None;
    }
}

impl Drop for Transaction<'_> {
    fn drop(&mut self) {
        let Some(checkpoint) = self.checkpoint.take() else {
            return;
        };
        for event in self.staged.events.drain(checkpoint.events..).rev() {
            self.staged.history.remove_last(&event);
        }
        self.staged.claims.truncate(checkpoint.claims);
        self.staged.accepted.truncate(checkpoint.accepted);
        self.original.events = mem::take(&mut self.staged.events);
        self.original.claims = mem::take(&mut self.staged.claims);
        self.original.accepted = mem::take(&mut self.staged.accepted);
        self.original.history = mem::take(&mut self.staged.history);
    }
}

impl World {
    // Inside this boundary, journal writes must append through the existing emit,
    // claim and command paths. Rollback removes only the newly added suffix.
    pub(super) fn stage<T>(&mut self, apply: impl FnOnce(&mut Self) -> Result<T>) -> Result<T> {
        let mut transaction = Transaction::begin(self);
        let result = apply(&mut transaction.staged)?;
        // Social projections are updated only by emit on this staged clone.
        // Import/export independently reconstructs them from the complete journal.
        transaction.staged.validate_committed_state()?;
        transaction.commit();
        Ok(result)
    }
}

#[cfg(test)]
#[path = "transaction_profile.rs"]
mod profile;
