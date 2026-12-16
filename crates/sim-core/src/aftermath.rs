//! One written return from each assigned post. The review is a cursor over
//! immutable evidence, never a second copy of the incident or its accounts.
use crate::*;

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
#[serde(deny_unknown_fields)]
pub(crate) struct Rules {
    version: u32,
    pub(crate) encounter: EncounterId,
    pub(crate) curfew_authority: OrgId,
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
    opened: Option<EventId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    volunteered: Option<EventId>,
    published: Option<EventId>,
    response: Option<EventId>,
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
                opened: None,
                volunteered: None,
                published: None,
                response: None,
            })
        } else {
            None
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
pub enum Account {
    ReachedSlip,
    RemainedInside,
    Withdrew,
    StoppedIntervention,
    CalledThrough,
    TurnedBack,
}

impl Account {
    fn observed(outcome: &Event) -> Result<[Self; 2]> {
        match outcome.kind {
            EventKind::EncounterChanged {
                action: EncounterAction::Escaped,
                ..
            } => Ok([Self::ReachedSlip, Self::Withdrew]),
            EventKind::EncounterChanged {
                action: EncounterAction::Overrun,
                ..
            } => Ok([Self::RemainedInside, Self::StoppedIntervention]),
            _ => Err("no terminal observation".into()),
        }
    }

    fn firsthand(outcome: &Event) -> Option<Self> {
        match outcome.kind {
            EventKind::EncounterChanged {
                action: EncounterAction::Escaped,
                ..
            } => Some(Self::CalledThrough),
            EventKind::EncounterChanged {
                action: EncounterAction::Overrun,
                ..
            } => Some(Self::TurnedBack),
            _ => None,
        }
    }

    pub(crate) fn assertion(self) -> &'static str {
        match self {
            Self::CalledThrough => "I called the worker through after the marshal withdrew.",
            Self::TurnedBack => "The marshal stopped me. I could not get the worker out.",
            Self::ReachedSlip => {
                "Mira called me through. I reached the slip. I think she was right to intervene."
            }
            Self::RemainedInside => "Mira tried to help. I stayed inside the intake.",
            Self::Withdrew => {
                "I fell back when Mira confronted me. I consider that interference with curfew."
            }
            Self::StoppedIntervention => {
                "I stopped Mira at my post. I believe the curfew still applied."
            }
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
pub enum Finding {
    ExitConfirmed,
    AccessUnresolved,
}

impl Finding {
    // The officer reads the returned statements. The private encounter stays restricted.
    fn assess(
        events: &[Event],
        received: [EventId; 2],
        volunteered: Option<EventId>,
        officer: PersonId,
    ) -> Result<Self> {
        let read = |id: EventId| {
            let e = &events[id.0 as usize - 1];
            if let EventKind::TestimonyReceived { account, .. } = e.kind
                && e.audience.allows(officer)
            {
                Some(account)
            } else {
                None
            }
        };
        let (finding, corroboration) = match received.map(read) {
            [Some(Account::ReachedSlip), Some(Account::Withdrew)] => {
                (Self::ExitConfirmed, Account::CalledThrough)
            }
            [
                Some(Account::RemainedInside),
                Some(Account::StoppedIntervention),
            ] => (Self::AccessUnresolved, Account::TurnedBack),
            _ => return Err("insufficient evidence for finding".into()),
        };
        if volunteered.is_some_and(|id| read(id) != Some(corroboration)) {
            return Err("inconsistent additional account".into());
        }
        Ok(finding)
    }

    fn notice(self) -> &'static str {
        match self {
            Self::ExitConfirmed => {
                "Exit confirmed. Review closed. The worker reports reaching the slip after a Directorate curfew stop."
            }
            Self::AccessUnresolved => {
                "Access unresolved. Review closed. The worker reports remaining inside under Directorate curfew."
            }
        }
    }

    pub(crate) fn response(self, scenario: &Scenario, event: &Event) -> Option<(OrgId, i16)> {
        let rules = scenario.consequences()?;
        let [_, authority] = event.organizations[..] else {
            return None;
        };
        if event.audience != Audience::Public || authority != rules.curfew_authority {
            return None;
        }
        let points = match self {
            Self::ExitConfirmed => rules.exit_confirmed_bp,
            Self::AccessUnresolved => rules.access_disputed_bp,
        };
        Some((authority, points))
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize, Eq, PartialEq)]
pub enum Perspective {
    Worker,
    Marshal,
    NoticeReader,
}

impl Perspective {
    // A personal experience weighs more than reading a notice. A commitment
    // to autonomy or public service can make the report more salient.
    // SocialExperience applies the existing caution divisor and belief caps.
    fn evidence(self, profile: &ResidentProfile, cause: &Event) -> Result<i8> {
        use Account::*;
        let base: i8 = match (self, &cause.kind) {
            (
                Self::Worker,
                EventKind::TestimonyReceived {
                    account: ReachedSlip,
                    ..
                },
            ) => 7,
            (
                Self::Worker,
                EventKind::TestimonyReceived {
                    account: RemainedInside,
                    ..
                },
            ) => 5,
            (
                Self::Marshal,
                EventKind::TestimonyReceived {
                    account: Withdrew, ..
                },
            ) => -7,
            (
                Self::Marshal,
                EventKind::TestimonyReceived {
                    account: StoppedIntervention,
                    ..
                },
            ) => -5,
            (Self::NoticeReader, EventKind::FindingPublished { finding }) => {
                let weight = if *finding == Finding::ExitConfirmed {
                    2
                } else {
                    3
                };
                if profile.beliefs.local_autonomy < 0 {
                    -weight
                } else {
                    weight
                }
            }
            _ => return Err("unsupported incident interpretation".into()),
        };
        let affinity = profile.beliefs.local_autonomy.signum();
        let priority = matches!(
            profile.aspiration,
            Some(Aspiration::LocalAutonomy | Aspiration::PublicService)
        );
        Ok(base + affinity + base.signum() * i8::from(priority))
    }
}

const TESTIMONY: &str = "Salt House · private testimony";
const NOTICE: &str = "Salt House · Civic Hall finding";

fn report(event: &Event) -> Result<Claim> {
    let (subject, assertion, confidence) = match event.kind {
        EventKind::TestimonyReceived { account, .. } => (TESTIMONY, account.assertion(), 85),
        EventKind::FindingPublished { finding } => (NOTICE, finding.notice(), 90),
        _ => return Err("missing report source".into()),
    };
    Ok(Claim {
        source: *event.participants.first().ok_or("missing author")?,
        subject: subject.into(),
        assertion: assertion.into(),
        confidence,
        about: event.id,
        tick: event.tick,
        audience: event.audience.clone(),
    })
}

impl World {
    fn review_officer(&self, review: Review) -> Option<&Institution> {
        let office = self
            .institutions
            .get(&self.scenario.civic.as_ref()?.office)?;
        let officer = self.people.get(&office.officer)?;
        let outcome = &self.events[review.outcome.0 as usize - 1];
        // Civic stewardship transfers the office, not the previous holder's
        // confidential correspondence. Never auto-decide for a player.
        (self.available_employee(officer, office.id)
            && self.player_character != Some(officer.id)
            && !outcome.participants.contains(&officer.id)
            && officer.memberships.contains(&office.operator)
            && review.received.is_none_or(|ids| {
                ids.iter()
                    .all(|id| self.events[id.0 as usize - 1].audience.allows(officer.id))
            })
            && !self
                .character_condition(officer.id)
                .is_some_and(CharacterCondition::incapacitated)
            && self
                .yard
                .as_ref()
                .is_none_or(|yard| yard.health(officer.id) > 0))
        .then_some(office)
    }

    // The command supplies intent and physical contact only. A preview is
    // available to the intervening player while the assigned office can read it.
    pub(crate) fn account_offer(&self, actor: PersonId) -> Option<(Account, [EventId; 2])> {
        let review = self.review?;
        let opened = review.opened?;
        let event = &self.events[review.outcome.0 as usize - 1];
        if review.published.is_some()
            || review.volunteered.is_some()
            || self.player_character != Some(actor)
            || event.participants.first() != Some(&actor)
            || !event.audience.allows(actor)
        {
            return None;
        }
        self.review_officer(review)?;
        Some((Account::firsthand(event)?, [event.id, opened]))
    }

    pub(crate) fn record_volunteered_account(&mut self, receipt: EventId) -> Result<()> {
        self.claims
            .push(report(&self.events[receipt.0 as usize - 1])?);
        self.review.as_mut().ok_or("no review")?.volunteered = Some(receipt);
        Ok(())
    }

    fn interpret(
        &mut self,
        person: PersonId,
        perspective: Perspective,
        cause: EventId,
    ) -> Result<()> {
        if self.player_character == Some(person) || !self.people[&person].active {
            return Ok(());
        }
        let profile = self
            .current_profile(person)
            .ok_or("missing incident profile")?;
        let event = &self.events[cause.0 as usize - 1];
        if !event.audience.allows(person) {
            return Err("undisclosed report".into());
        }
        let autonomy_evidence = perspective.evidence(&profile, event)?;
        self.emit(
            EventKind::IncidentInterpreted {
                perspective,
                autonomy_evidence,
            },
            vec![person],
            self.people[&person].location,
            vec![],
            vec![],
            vec![cause],
            Audience::Restricted([person].into()),
        )?;
        Ok(())
    }

    fn receive_accounts(
        &mut self,
        review: &mut Review,
        office: &Institution,
        rules: Rules,
    ) -> Result<()> {
        let outcome = &self.events[review.outcome.0 as usize - 1];
        let [_, marshal, worker] = outcome.participants[..] else {
            return Err("missing assigned posts".into());
        };
        if [worker, marshal]
            .iter()
            .any(|id| !self.people[id].active || self.player_character == Some(*id))
        {
            return Ok(());
        }
        let [exit, curfew] = Account::observed(outcome)?;
        let [mandate] = outcome.organizations[..] else {
            return Err("missing curfew mandate".into());
        };
        let mut receive = |source, account| -> Result<EventId> {
            let receipt = self.emit(
                EventKind::TestimonyReceived {
                    encounter: rules.encounter,
                    account,
                },
                vec![source, office.officer],
                office.location,
                vec![office.id],
                if source == marshal {
                    vec![office.operator, mandate]
                } else {
                    vec![office.operator]
                },
                vec![review.outcome],
                Audience::Restricted([source, office.officer].into()),
            )?;
            self.claims
                .push(report(&self.events[receipt.0 as usize - 1])?);
            Ok(receipt)
        };
        let a = receive(worker, exit)?;
        let b = receive(marshal, curfew)?;
        review.received = Some([a, b]);
        self.interpret(worker, Perspective::Worker, a)?;
        self.interpret(marshal, Perspective::Marshal, b)
    }

    pub(crate) fn review_day(&mut self) -> Result<()> {
        let Some(mut review) = self.review else {
            return Ok(());
        };
        if review.published.is_some() {
            return Ok(());
        }
        let rules = self
            .scenario
            .consequences()
            .ok_or("missing incident rules")?;
        let Some(office) = self.review_officer(review).cloned() else {
            return Ok(());
        };
        match (review.received, review.opened) {
            (None, _) => self.receive_accounts(&mut review, &office, rules)?,
            (Some(accounts), None) => {
                review.opened = Some(self.emit(
                    EventKind::ReviewOpened,
                    vec![office.officer],
                    office.location,
                    vec![office.id],
                    vec![office.operator],
                    accounts.to_vec(),
                    Audience::Public,
                )?);
            }
            (Some(accounts), Some(opened)) => {
                let finding =
                    Finding::assess(&self.events, accounts, review.volunteered, office.officer)?;
                let decision = self.emit(
                    EventKind::ReviewDecided { finding },
                    vec![office.officer],
                    office.location,
                    vec![office.id],
                    vec![office.operator],
                    std::iter::once(opened).chain(review.volunteered).collect(),
                    Audience::Restricted([office.officer].into()),
                )?;
                let mandate = *self.events[accounts[1].0 as usize - 1]
                    .organizations
                    .get(1)
                    .ok_or("missing marshal mandate")?;
                let publication = self.emit(
                    EventKind::FindingPublished { finding },
                    vec![office.officer],
                    office.location,
                    vec![office.id],
                    vec![office.operator, mandate],
                    vec![decision],
                    Audience::Public,
                )?;
                self.claims
                    .push(report(&self.events[publication.0 as usize - 1])?);
                review.published = Some(publication);
                if let Some(companion) = self.scenario.companion.as_ref() {
                    self.interpret(companion.resident, Perspective::NoticeReader, publication)?;
                }
            }
        }
        self.review = Some(review);
        Ok(())
    }
}

/// Derived exclusively from public docket, publication and support records.
/// Neither the case cursor nor its private receipts cross the actor boundary.
#[derive(Debug, Clone, Serialize)]
pub struct CivicNotice {
    pub opened_day: u64,
    pub assigned_to: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub publication: Option<PublicFinding>,
}

#[derive(Debug, Clone, Serialize)]
pub struct PublicFinding {
    pub day: u64,
    pub finding: Finding,
    pub text: &'static str,
    pub authority: String,
    pub change_bp: i16,
    pub current_bp: u16,
}

impl World {
    pub(crate) fn civic_notice(&self) -> Option<CivicNotice> {
        let review = self.review?;
        let assignment = &self.events[review.opened?.0 as usize - 1];
        let publication = review.published.and_then(|id| {
            let event = &self.events[id.0 as usize - 1];
            let EventKind::FindingPublished { finding } = event.kind else {
                return None;
            };
            let (authority, _) = finding.response(&self.scenario, event)?;
            let change_bp = review
                .response
                .and_then(|id| match self.events[id.0 as usize - 1].kind {
                    EventKind::SupportShifted { points, .. } => Some(points),
                    _ => None,
                })
                .unwrap_or(0);
            Some(PublicFinding {
                day: event.tick,
                finding,
                text: finding.notice(),
                authority: self.organizations[&authority].name.clone(),
                change_bp,
                current_bp: self.locations[&event.location].support.factions[&authority],
            })
        });
        Some(CivicNotice {
            opened_day: assignment.tick,
            assigned_to: self.people[&assignment.participants[0]].name.clone(),
            publication,
        })
    }
}

impl Review {
    pub(crate) fn record_response(&mut self, cause: EventId, shift: EventId) {
        if self.published == Some(cause) {
            self.response = Some(shift);
        }
    }
}

mod audit;
pub(crate) use audit::Audit;
