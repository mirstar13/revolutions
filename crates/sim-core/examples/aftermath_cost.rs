//! Run unchanged against the reviewed V6 tree and V7. One warm-up, then
//! 21 samples. Exclude fixture cloning, include the real transaction boundary.
#[path = "../tests/support/shift.rs"]
mod shift;

use sim_core::{Entity, InstitutionId, PersonId, Result, ViewContext, World, campaign};
use std::hint::black_box;
use std::time::Instant;

fn sample<S, T>(
    setup: impl Fn() -> S,
    mut run: impl FnMut(&mut S) -> Result<T>,
    batch: u32,
) -> Result<(f64, f64)> {
    black_box(run(&mut setup())?);
    let mut samples = [0; 21];
    for ns in &mut samples {
        let mut input = setup();
        let start = Instant::now();
        for _ in 0..batch {
            black_box(run(&mut input)?);
        }
        *ns = start.elapsed().as_nanos();
    }
    samples.sort_unstable();
    let us = |i: usize| samples[i] as f64 / (1000. * f64::from(batch));
    Ok((us(10), us(19)))
}

fn measure(start: &World, route: &str, days: u64) -> Result<()> {
    let mut world = start.clone();
    world.advance(days)?;
    let bytes = world.canonical_bytes()?;
    assert_eq!(World::from_snapshot(&bytes)?, world);
    let version = world.campaign().unwrap().version;
    let events = world.events().len();
    let measures = [
        ("advance", sample(|| start.clone(), |w| w.advance(days), 1)?),
        (
            "actor",
            sample(
                || (),
                |_| world.snapshot(ViewContext::Actor(PersonId(103))),
                32,
            )?,
        ),
        (
            "history",
            sample(
                || (),
                |_| {
                    world.history(
                        ViewContext::Actor(PersonId(33)),
                        Entity::Institution(InstitutionId(3)),
                    )
                },
                64,
            )?,
        ),
        ("validate", sample(|| (), |_| world.validate(), 1)?),
        ("replay", sample(|| (), |_| world.replay(), 1)?),
        (
            "restore",
            sample(|| (), |_| World::from_snapshot(&bytes), 1)?,
        ),
    ];
    for (operation, (median, p95)) in measures {
        println!(
            "{version},{route},{days},{events},{},{operation},{median:.3},{p95:.3}",
            bytes.len()
        );
    }
    Ok(())
}

// Isolate the rules from binary and host differences when investigating
// restore outliers. Alternate old and new saves inside the same V7 process.
fn paired_restores() -> Result<()> {
    for days in [7, 30, 1000] {
        let mut worlds = [campaign::velin_v6(42)?, campaign::velin_v7(42)?];
        for w in &mut worlds {
            w.advance(days)?;
        }
        let bytes = [worlds[0].canonical_bytes()?, worlds[1].canonical_bytes()?];
        let mut samples = [[0; 41]; 2];
        for round in 0..42 {
            for index in [round % 2, 1 - round % 2] {
                let start = Instant::now();
                black_box(World::from_snapshot(&bytes[index])?);
                if round > 0 {
                    samples[index][round - 1] = start.elapsed().as_nanos();
                }
            }
        }
        for (i, times) in samples.iter_mut().enumerate() {
            times.sort_unstable();
            let version = worlds[i].campaign().unwrap().version;
            println!(
                "{version},ordinary,{days},{},{},restore,{:.3},{:.3}",
                worlds[i].events().len(),
                bytes[i].len(),
                times[20] as f64 / 1000.,
                times[38] as f64 / 1000.
            );
        }
    }
    Ok(())
}

fn main() -> Result<()> {
    println!("version,route,days,events,bytes,operation,median_us,p95_us");
    if std::env::args().nth(1).as_deref() == Some("--paired-restores") {
        return paired_restores();
    }
    for (route, outcome) in [
        ("ordinary", None),
        ("escaped", Some(true)),
        ("overrun", Some(false)),
    ] {
        let mut start = campaign::velin_v7(42)?;
        if let Some(escape) = outcome {
            shift::resolve(&mut start, escape)?;
            shift::submit(&mut start, shift::cross("clinic.street", shift::SLIP))?;
        }
        for days in [7, 30, 1000] {
            measure(&start, route, days)?;
        }
    }
    Ok(())
}
