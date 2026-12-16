//! Reconstruct the docket during Civic Hall's existing ordered authority
//! check. Only earlier events are evidence. Import also regenerates timing
//! and autonomous choices through the ordinary external-input replay.
use super::*;

#[derive(Default)]
pub(crate) struct Audit {
    review: Option<Review>,
    first: Option<EventId>,
    decision: Option<EventId>,
    reports: usize,
    player: Option<PersonId>,
    interpretations: std::collections::BTreeSet<PersonId>,
    expected_readers: usize,
}

fn reports(world: &World) -> impl Iterator<Item = &Claim> {
    world
        .claims
        .iter()
        .filter(|c| matches!(c.subject.as_str(), TESTIMONY | NOTICE))
}

impl Audit {
    pub(crate) fn observe(&mut self, world: &World, e: &Event, officer: PersonId) -> Result<()> {
        use EventKind::*;
        match e.kind {
            SupportShifted { .. } => {
                if let Some(review) = &mut self.review
                    && let [cause] = e.causes[..]
                {
                    review.record_response(cause, e.id);
                }
            }
            PlayerControlBound => self.player = e.participants.last().copied(),
            EncounterChanged { .. } => {
                if let Some(review) = Review::from_outcome(&world.scenario, e) {
                    let rules = world
                        .scenario
                        .consequences()
                        .ok_or("missing incident rules")?;
                    if e.organizations != [rules.curfew_authority]
                        || self.review.replace(review).is_some()
                    {
                        return Err("invalid or duplicate incident outcome".into());
                    }
                }
            }
            IncidentInterpreted {
                perspective,
                autonomy_evidence,
            } => {
                self.interpretation(world, e, perspective, autonomy_evidence)?;
            }
            TestimonyReceived { .. }
            | ReviewOpened
            | ReviewDecided { .. }
            | FindingPublished { .. } => {
                self.transition(world, e, officer)?;
            }
            _ => {}
        }
        Ok(())
    }

    fn transition(&mut self, world: &World, e: &Event, officer: PersonId) -> Result<()> {
        use EventKind::*;
        let rules = world
            .scenario
            .consequences()
            .ok_or("missing incident rules")?;
        let review = self.review.as_mut().ok_or("review without incident")?;
        let outcome = &world.events[review.outcome.0 as usize - 1];
        let office = &world.institutions[&world
            .scenario
            .civic
            .as_ref()
            .ok_or("missing office")?
            .office];
        if review.published.is_some()
            || e.tick <= outcome.tick
            || self.player == Some(officer)
            || outcome.participants.contains(&officer)
            || e.location != office.location
            || e.institutions != [office.id]
            || (!matches!(e.kind, FindingPublished { .. } | TestimonyReceived { .. })
                && e.organizations != [office.operator])
            || (!matches!(e.kind, TestimonyReceived { .. }) && e.participants != [officer])
        {
            return Err("unauthorized civic review".into());
        }
        match e.kind {
            TestimonyReceived { encounter, account } if review.opened.is_some() => {
                let opened = review.opened.ok_or("no open case")?;
                let source = *outcome.participants.first().ok_or("missing intervenor")?;
                if review.volunteered.is_some()
                    || encounter != rules.encounter
                    || self.player != Some(source)
                    || e.participants != [source, officer]
                    || e.organizations != [office.operator]
                    || world.events[opened.0 as usize - 1].participants != [officer]
                    || e.causes != [outcome.id, opened]
                    || !outcome.audience.allows(source)
                    || e.audience != Audience::Restricted([source, officer].into())
                    || Account::firsthand(outcome) != Some(account)
                {
                    return Err("invalid volunteered account".into());
                }
                review.volunteered = Some(e.id);
            }
            TestimonyReceived { encounter, account } => {
                let [_, marshal, worker] = outcome.participants[..] else {
                    return Err("missing witnesses".into());
                };
                let index = usize::from(self.first.is_some());
                let source = [worker, marshal][index];
                let organizations: &[OrgId] = if source == marshal {
                    &[office.operator, rules.curfew_authority]
                } else {
                    &[office.operator]
                };
                if encounter != rules.encounter
                    || e.organizations != organizations
                    || review.received.is_some()
                    || self.player == Some(source)
                    || e.participants != [source, officer]
                    || account != Account::observed(outcome)?[index]
                    || e.causes != [outcome.id]
                    || !outcome.audience.allows(source)
                    || e.audience != Audience::Restricted([source, officer].into())
                {
                    return Err("invalid civic testimony".into());
                }
                if let Some(first) = self.first.take() {
                    if first.0 + 1 != e.id.0 || world.events[first.0 as usize - 1].tick != e.tick {
                        return Err("split testimony receipt".into());
                    }
                    review.received = Some([first, e.id]);
                    self.expected_readers += 2;
                } else {
                    self.first = Some(e.id);
                }
            }
            ReviewOpened => {
                let receipts = review.received.ok_or("review before receipt")?;
                if review.opened.is_some()
                    || e.causes != receipts
                    || e.audience != Audience::Public
                    || receipts.iter().any(|id| {
                        let receipt = &world.events[id.0 as usize - 1];
                        receipt.tick >= e.tick || !receipt.audience.allows(officer)
                    })
                {
                    return Err("invalid review assignment".into());
                }
                review.opened = Some(e.id);
            }
            ReviewDecided { finding } => {
                let opened = review.opened.ok_or("decision without assignment")?;
                let assignment = &world.events[opened.0 as usize - 1];
                if self.decision.is_some()
                    || !e
                        .causes
                        .iter()
                        .copied()
                        .eq(std::iter::once(opened).chain(review.volunteered))
                    || assignment.tick >= e.tick
                    || assignment.participants != [officer]
                    || e.audience != Audience::Restricted([officer].into())
                    || finding
                        != Finding::assess(
                            &world.events,
                            review.received.ok_or("missing testimony")?,
                            review.volunteered,
                            officer,
                        )?
                {
                    return Err("unsubstantiated decision".into());
                }
                self.decision = Some(e.id);
            }
            FindingPublished { finding } => {
                let decision = self.decision.take().ok_or("notice without finding")?;
                let prior = &world.events[decision.0 as usize - 1];
                if prior.tick != e.tick
                    || prior.kind != (ReviewDecided { finding })
                    || e.causes != [decision]
                    || e.audience != Audience::Public
                    || e.organizations != [office.operator, rules.curfew_authority]
                {
                    return Err("invalid public finding".into());
                }
                review.published = Some(e.id);
                if let Some(layout) = &world.scenario.companion
                    && self.player != Some(layout.resident)
                    && world.people[&layout.resident].active
                {
                    self.expected_readers += 1;
                }
            }
            _ => return Err("invalid review transition".into()),
        }
        if matches!(e.kind, TestimonyReceived { .. } | FindingPublished { .. }) {
            if reports(world).nth(self.reports) != Some(&report(e)?) {
                return Err("report disagrees with evidence".into());
            }
            self.reports += 1;
        }
        Ok(())
    }

    fn interpretation(
        &mut self,
        world: &World,
        e: &Event,
        perspective: Perspective,
        evidence: i8,
    ) -> Result<()> {
        let review = self.review.ok_or("interpretation without incident")?;
        let [a, b] = review.received.ok_or("interpretation without accounts")?;
        let (person, cause) = match perspective {
            Perspective::Worker => (world.events[a.0 as usize - 1].participants[0], a),
            Perspective::Marshal => (world.events[b.0 as usize - 1].participants[0], b),
            Perspective::NoticeReader => (
                world
                    .scenario
                    .companion
                    .as_ref()
                    .ok_or("no reader")?
                    .resident,
                review.published.ok_or("unpublished notice")?,
            ),
        };
        let report = &world.events[cause.0 as usize - 1];
        let profile = world.baseline_profile(person).ok_or("no profile")?;
        // Velin 7 has no earlier autonomy experience before this single reaction.
        if self.player == Some(person)
            || !self.interpretations.insert(person)
            || e.participants != [person]
            || e.location != world.people[&person].location
            || !e.institutions.is_empty()
            || !e.organizations.is_empty()
            || e.causes != [cause]
            || !report.audience.allows(person)
            || e.audience != Audience::Restricted([person].into())
            || e.tick != report.tick
            || evidence != perspective.evidence(&profile, report)?
        {
            return Err("invalid personal interpretation".into());
        }
        Ok(())
    }

    pub(crate) fn finish(self, world: &World) -> Result<()> {
        if self.interpretations.len() != self.expected_readers
            || self.review != world.review
            || self.first.is_some()
            || self.decision.is_some()
            || self.reports != reports(world).count()
        {
            return Err("civic file disagrees with incident history".into());
        }
        Ok(())
    }
}
