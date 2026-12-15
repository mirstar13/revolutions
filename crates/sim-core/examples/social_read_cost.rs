//! Compare read and verification costs on matching seed, roster and elapsed time.
use sim_core::{Result, Scenario, SocialProfiles, ViewContext, World};
use std::hint::black_box;
use std::time::Instant;

fn median_us(mut operation: impl FnMut() -> Result<()>) -> Result<u128> {
    let mut times = Vec::new();
    for _ in 0..15 {
        let start = Instant::now();
        operation()?;
        times.push(start.elapsed().as_micros());
    }
    times.sort_unstable();
    Ok(times[times.len() / 2])
}

fn main() -> Result<()> {
    println!(
        "rules,days,events,advance_us,snapshot_us,comprehensive_validation_us,canonical_bytes"
    );
    for version in [2, 3] {
        let mut rules = SocialProfiles::parse(include_str!(
            "../../../scenarios/velin_social_profiles_v2.toml"
        ))?;
        rules.version = version;
        let source = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?
            .with_social_profiles(rules)?;
        for days in [30, 365] {
            let mut world = World::new(source.clone(), 42)?;
            let start = Instant::now();
            world.advance(days)?;
            let advance = start.elapsed().as_micros();
            let read = median_us(|| {
                black_box(world.snapshot(ViewContext::Developer)?);
                Ok(())
            })?;
            let validate = median_us(|| world.validate())?;
            println!(
                "{version},{days},{},{advance},{read},{validate},{}",
                world.events().len(),
                world.canonical_bytes()?.len()
            );
        }
    }
    Ok(())
}
