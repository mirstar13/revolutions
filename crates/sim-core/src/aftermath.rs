//! One written return from each assigned post. The review is a cursor over
//! immutable evidence, never a second copy of the incident or its accounts.
use crate::*;

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
#[serde(deny_unknown_fields)]
pub(crate) struct Rules {
    version: u32,
    encounter: EncounterId,
    curfew_authority: OrgId,
    exit_confirmed_bp: i16,
    access_disputed_bp: i16,
}

pub(crate) fn rules() -> Result<&'static Rules> {
    static CONTENT: std::sync::OnceLock<Result<Rules>> = std::sync::OnceLock::new();
    CONTENT
        .get_or_init(|| {
            let rules: Rules = toml::from_str(include_str!("../../../scenarios/velin_v7.toml"))
                .map_err(|e| format!("Velin v7: {e}"))?;
            if rules.version != 1
                || ![rules.exit_confirmed_bp, rules.access_disputed_bp]
                    .into_iter()
                    .all(|points| (-100..0).contains(&points))
            {
                return Err("unsupported incident response rules".into());
            }
            Ok(rules)
        })
        .as_ref()
        .map_err(Clone::clone)
}

impl Rules {
    pub(crate) fn validate(&self, scenario: &Scenario) -> Result<()> {
        let def = scenario
            .encounters
            .iter()
            .find(|d| d.id == self.encounter && d.shift.is_some())
            .ok_or("missing assigned posts")?;
        if !scenario
            .people
            .iter()
            .any(|p| p.id == def.helper && p.memberships.contains(&self.curfew_authority))
        {
            return Err("invalid curfew assignment".into());
        }
        Ok(())
    }
}

impl Scenario {
    pub(crate) fn consequences(&self) -> Option<Rules> {
        self.campaign.as_ref()?.consequences
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
#[serde(deny_unknown_fields)]
pub(crate) struct Review {
    outcome: EventId,
    received: Option<[EventId; 2]>,
}

impl Review {
    pub(crate) fn from_outcome(scenario: &Scenario, event: &Event) -> Option<Self> {
        if let EventKind::EncounterChanged {
            encounter,
            action: EncounterAction::Escaped | EncounterAction::Overrun,
        } = event.kind
            && encounter == scenario.consequences()?.encounter
        {
            Some(Self {
                outcome: event.id,
                received: None,
            })
        } else {
            None
        }
    }
}

const TESTIMONY: &str = "Salt House · private testimony";

fn testimony(outcome: &Event, receipt: &Event) -> Result<Claim> {
    let [source, _] = receipt.participants[..] else {
        return Err("invalid return".into());
    };
    let [_, marshal, worker] = outcome.participants[..] else {
        return Err("missing witnesses".into());
    };
    let escaped = matches!(
        outcome.kind,
        EventKind::EncounterChanged {
            action: EncounterAction::Escaped,
            ..
        }
    );
    let assertion = match (source, escaped) {
        (id, true) if id == worker => {
            "Mira called me through. I reached the slip. I think she was right to intervene."
        }
        (id, false) if id == worker => "Mira tried to help. I stayed inside the intake.",
        (id, true) if id == marshal => {
            "I fell back when Mira confronted me. I consider that interference with curfew."
        }
        (id, false) if id == marshal => {
            "I stopped Mira at my post. I believe the curfew still applied."
        }
        _ => return Err("invalid testimony source".into()),
    };
    Ok(Claim {
        source,
        subject: TESTIMONY.into(),
        assertion: assertion.into(),
        confidence: 85,
        about: receipt.id,
        tick: receipt.tick,
        audience: receipt.audience.clone(),
    })
}

impl World {
    fn review_officer(&self, outcome: &Event) -> Option<&Institution> {
        let office = self
            .institutions
            .get(&self.scenario.civic.as_ref()?.office)?;
        let officer = self.people.get(&office.officer)?;
        (officer.active
            && self.player_character != Some(officer.id)
            && !outcome.participants.contains(&officer.id)
            && officer.employment == Some(office.id)
            && officer.memberships.contains(&office.operator)
            && !self
                .character_condition(officer.id)
                .is_some_and(CharacterCondition::incapacitated)
            && self
                .yard
                .as_ref()
                .is_none_or(|yard| yard.health(officer.id) > 0))
        .then_some(office)
    }

    pub(crate) fn review_day(&mut self) -> Result<()> {
        let Some(mut review) = self.review else {
            return Ok(());
        };
        if review.received.is_some() {
            return Ok(());
        }
        let rules = self
            .scenario
            .consequences()
            .ok_or("missing incident rules")?;
        let outcome = &self.events[review.outcome.0 as usize - 1];
        let Some(office) = self.review_officer(outcome).cloned() else {
            return Ok(());
        };
        let [_, marshal, worker] = outcome.participants[..] else {
            return Err("missing assigned posts".into());
        };
        if [worker, marshal]
            .iter()
            .any(|id| !self.people[id].active || self.player_character == Some(*id))
        {
            return Ok(());
        }
        let mut receive = |source| -> Result<EventId> {
            let receipt = self.emit(
                EventKind::TestimonyReceived {
                    encounter: rules.encounter,
                },
                vec![source, office.officer],
                office.location,
                vec![office.id],
                vec![office.operator],
                vec![review.outcome],
                Audience::Restricted([source, office.officer].into()),
            )?;
            self.claims.push(testimony(
                &self.events[review.outcome.0 as usize - 1],
                &self.events[receipt.0 as usize - 1],
            )?);
            Ok(receipt)
        };
        review.received = Some([receive(worker)?, receive(marshal)?]);
        self.review = Some(review);
        Ok(())
    }
}

/// Fold into the existing civic history pass with the holder at the time,
/// independent of today's office, support, or social projection.
#[derive(Default)]
pub(crate) struct Audit {
    review: Option<Review>,
    first: Option<EventId>,
    accounts: usize,
}

impl Audit {
    pub(crate) fn observe(
        &mut self,
        world: &World,
        event: &Event,
        officer: PersonId,
    ) -> Result<()> {
        if let Some(review) = Review::from_outcome(&world.scenario, event)
            && self.review.replace(review).is_some()
        {
            return Err("duplicate incident outcome".into());
        }
        let EventKind::TestimonyReceived { encounter } = event.kind else {
            return Ok(());
        };
        let review = self.review.as_mut().ok_or("testimony without outcome")?;
        let outcome = &world.events[review.outcome.0 as usize - 1];
        let [_, marshal, worker] = outcome.participants[..] else {
            return Err("invalid outcome participants".into());
        };
        let source = if self.first.is_none() {
            worker
        } else {
            marshal
        };
        let office = &world.institutions[&world
            .scenario
            .civic
            .as_ref()
            .ok_or("missing office")?
            .office];
        if review.received.is_some()
            || encounter
                != world
                    .scenario
                    .consequences()
                    .ok_or("missing rules")?
                    .encounter
            || event.tick <= outcome.tick
            || outcome.participants.contains(&officer)
            || event.participants != [source, officer]
            || event.location != office.location
            || event.institutions != [office.id]
            || event.organizations != [office.operator]
            || event.causes != [outcome.id]
            || event.audience != Audience::Restricted([source, officer].into())
            || !outcome.audience.allows(source)
            || world
                .claims
                .iter()
                .filter(|c| c.subject == TESTIMONY)
                .nth(self.accounts)
                != Some(&testimony(outcome, event)?)
        {
            return Err("invalid civic testimony".into());
        }
        self.accounts += 1;
        if let Some(first) = self.first.take() {
            if first.0 + 1 != event.id.0 || world.events[first.0 as usize - 1].tick != event.tick {
                return Err("split testimony receipt".into());
            }
            review.received = Some([first, event.id]);
        } else {
            self.first = Some(event.id);
        }
        Ok(())
    }

    pub(crate) fn finish(self, world: &World) -> Result<()> {
        if self.review != world.review
            || self.first.is_some()
            || self.accounts
                != world
                    .claims
                    .iter()
                    .filter(|c| c.subject == TESTIMONY)
                    .count()
        {
            return Err("civic file disagrees with incident history".into());
        }
        Ok(())
    }
}
