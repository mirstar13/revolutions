//! Reproducible, single-process CPU workload. Timings are microseconds.
use sim_core::{Command, Envelope, PersonId, Scenario, ViewContext, World};
use std::time::Instant;

fn timed<T>(operation: impl FnOnce() -> T) -> (T, u128) {
    let start = Instant::now();
    let result = operation();
    (result, start.elapsed().as_micros())
}

fn main() -> sim_core::Result<()> {
    println!(
        "people,days,advance_us,accept_us,reject_us,validate_us,snapshot_us,serialize_us,canonical_bytes,events"
    );
    for count in [100, 1000, 10000] {
        let mut source =
            Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?;
        let template = source.people[0].clone();
        for index in source.people.len() + 1..=count {
            let mut person = template.clone();
            person.id = PersonId(index as u32);
            person.name = format!("Resident {index}");
            source.people.push(person);
        }
        for days in [7, 60] {
            let mut world = World::new(source.clone(), 42)?;
            let (advanced, advance) = timed(|| world.advance(days));
            advanced?;
            let controller = world.player_controller();
            let send = |world: &mut World, amount| {
                world.submit(
                    controller,
                    Envelope {
                        actor: controller.character,
                        id: world.next_command_id(),
                        command: Command::Transfer {
                            recipient: PersonId(count as u32),
                            amount,
                        },
                    },
                )
            };
            let (accepted, accept) = timed(|| send(&mut world, 1));
            accepted?;
            let (rejected, reject) = timed(|| send(&mut world, u64::MAX));
            assert!(rejected.is_err());
            let (valid, validate) = timed(|| world.validate());
            valid?;
            let (view, snapshot) = timed(|| world.snapshot(ViewContext::Developer));
            let view = view?;
            let (_, serialize) = timed(|| serde_json::to_vec(&view).unwrap());
            println!(
                "{count},{days},{advance},{accept},{reject},{validate},{snapshot},{serialize},{},{}",
                world.canonical_bytes()?.len(),
                world.events().len()
            );
        }
    }
    Ok(())
}
