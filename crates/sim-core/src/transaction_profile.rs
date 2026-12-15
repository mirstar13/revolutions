//! Exercise real transaction phases without instrumentation in production builds.
use super::Transaction;
use crate::*;
use std::time::Instant;

fn measure<T>(op: impl FnOnce() -> T) -> (T, u128) {
    let start = Instant::now();
    let value = op();
    (value, start.elapsed().as_nanos())
}

fn profile(mut world: World, days: u64, recipient: PersonId) -> Result<()> {
    world.advance(days)?;
    let controller = world.player_controller();
    let input = |amount| Envelope {
        id: world.next_command_id(),
        actor: controller.character,
        command: Command::Transfer { recipient, amount },
    };
    let good = input(1);
    let bad = input(u64::MAX);
    let mut samples = Vec::new();
    for _ in 0..7 {
        let mut copy = world.clone();
        let (rejected, reject) = measure(|| copy.submit(controller, bad.clone()));
        assert!(rejected.is_err());
        assert_eq!(copy, world);
        let (accepted, accept) = measure(|| copy.submit(controller, good.clone()));
        accepted?;
        let (mut tx, stage) = measure(|| Transaction::begin(&mut world));
        let (rejected, deny) = measure(|| tx.staged.apply(bad.clone(), Origin::External));
        assert!(rejected.is_err());
        drop(tx);
        let mut tx = Transaction::begin(&mut world);
        let (result, apply) = measure(|| tx.staged.apply(good.clone(), Origin::External));
        result?;
        assert_eq!(tx.staged, copy);
        drop(tx);
        let (valid, validate) = measure(|| copy.validate_committed_state());
        valid?;
        let coop = copy
            .scenario
            .cooperative_charter
            .as_ref()
            .map(|c| c.organization.id);
        let (valid, history) = measure(|| copy.validate_journal(coop));
        valid?;
        let (records, social) = measure(|| {
            let mut records = BTreeMap::new();
            if copy.projects_social_state() {
                for event in copy.events() {
                    relationships::project_event(&copy.scenario, event, &mut records);
                }
            }
            records
        });
        assert_eq!(records, copy.social_experience);
        let (bytes, serialize) = measure(|| copy.canonical_bytes());
        bytes?;
        samples.push([
            accept, reject, stage, apply, deny, validate, history, social, serialize,
        ]);
    }
    print!("{},{days},{}", world.people.len(), world.events.len());
    for i in 0..samples[0].len() {
        samples.sort_by_key(|row| row[i]);
        print!(",{:.2}", samples[3][i] as f64 / 1000.);
    }
    println!();
    Ok(())
}

#[test]
fn transaction_profile() -> Result<()> {
    println!(
        "people,days,events,accept,reject,stage,apply,deny,validate,journal,social_rebuild,json_us"
    );
    for count in [100, 1000, 10000] {
        let mut source =
            Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?;
        for index in source.people.len() + 1..=count {
            let mut person = source.people[0].clone();
            person.id = PersonId(index as u32);
            person.name = format!("Resident {index}");
            source.people.push(person);
        }
        for days in [7, 60] {
            profile(
                World::new(source.clone(), 42)?,
                days,
                PersonId(count as u32),
            )?;
        }
        if cfg!(debug_assertions) {
            break;
        }
    }
    for days in [7, 1000] {
        profile(campaign::velin(42)?, days, PersonId(3))?;
    }
    Ok(())
}
