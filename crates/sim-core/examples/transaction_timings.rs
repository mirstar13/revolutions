//! Run with cargo run --release -p sim-core --example transaction_timings.
use sim_core::*;
use std::time::Instant;

fn main() -> Result<()> {
    for neighborhood in [false, true] {
        let mut scenario =
            Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?
                .with_yard(YardLayout::parse(include_str!(
                    "../../../scenarios/service_yard.toml"
                ))?)?
                .with_district(DistrictLayout::parse(include_str!(
                    "../../../scenarios/clinic_district.toml"
                ))?)?;
        if neighborhood {
            scenario = scenario.with_neighborhood(NeighborhoodContent::parse(include_str!(
                "../../../scenarios/velin_residents.toml"
            ))?)?;
        }
        let histories: &[u64] = if neighborhood {
            &[1, 60, 365, 1000]
        } else {
            &[1, 60]
        };
        for &days in histories {
            let mut initial = World::new(scenario.clone(), 42)?;
            initial.advance(days)?;
            for op in ["accept", "reject", "day"] {
                let mut samples = Vec::new();
                for _ in 0..31 {
                    let mut world = initial.clone();
                    let controller = world.player_controller();
                    let envelope = Envelope {
                        id: world.next_command_id(),
                        actor: controller.character,
                        command: Command::Transfer {
                            recipient: PersonId(3),
                            amount: if op == "reject" { u64::MAX } else { 1 },
                        },
                    };
                    let start = Instant::now();
                    let result = if op == "day" {
                        world.advance(1)
                    } else {
                        world.submit(controller, envelope).map(|_| ())
                    };
                    samples.push(start.elapsed().as_nanos());
                    assert_eq!(result.is_err(), op == "reject");
                    std::hint::black_box(&world);
                }
                samples.sort_unstable();
                println!(
                    "people={} days={days} events={} {op} median_ns={}",
                    initial.people().len(),
                    initial.events().len(),
                    samples[15]
                );
            }
        }
    }
    Ok(())
}
