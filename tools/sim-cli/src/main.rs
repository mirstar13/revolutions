mod inspector;
mod observer;

use clap::{Args, Parser, Subcommand};
use sim_core::{
    Controller, Entity, Envelope, InstitutionId, LendingCharter, LocationId, OrgId, PersonId,
    Scenario, SocialProfiles, ViewContext, World,
};
use std::{path::PathBuf, time::Instant};

#[derive(Parser)]
#[command(about = "M0 deterministic district observer and trusted local campaign tools")]
struct Cli {
    #[command(subcommand)]
    command: Action,
}
#[derive(Subcommand)]
enum Action {
    /// Observer mode; all output is explicitly privileged developer data.
    Run(NewWorld),
    /// Pre-campaign history generation using the same runtime; requires an output save.
    Generate {
        #[command(flatten)]
        options: NewWorld,
        #[arg(long)]
        out: PathBuf,
    },
    Resume {
        #[arg(long)]
        save: PathBuf,
        #[arg(long)]
        days: u64,
        #[arg(long)]
        out: PathBuf,
    },
    Inspect {
        #[arg(long)]
        save: PathBuf,
        #[command(flatten)]
        view: View,
    },
    /// Create an offline developer inspector for a campaign save, including spoilers.
    DeveloperReport {
        #[arg(long)]
        save: PathBuf,
        #[arg(long)]
        out: PathBuf,
    },
    /// Open a local developer observer from an existing campaign without modifying the save.
    DeveloperObserve {
        #[arg(long)]
        save: PathBuf,
        #[arg(long, default_value_t = 0)]
        port: u16,
    },
    History {
        #[arg(long)]
        save: PathBuf,
        #[arg(long)]
        entity: String,
        #[command(flatten)]
        view: View,
    },
    Replay {
        #[arg(long)]
        save: PathBuf,
    },
    /// The caller is trusted local tooling; actor binding is checked independently of the envelope.
    Command {
        #[arg(long)]
        save: PathBuf,
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        actor: u32,
        #[arg(long)]
        request: String,
    },
}
#[derive(Args)]
struct NewWorld {
    /// Start the same offline Velin campaign as Godot, including local control.
    #[arg(long, value_parser = ["velin","velin-v5","velin-v6","velin-v7","velin-v8"], conflicts_with_all = ["scenario", "yard_layout", "district_layout", "neighborhood", "workshop_layout", "companion_layout", "civic_plaza", "waterfront", "social_profiles", "quarter", "inventory", "lending_charter", "cooperative_charter", "association_charter", "public_sentiment"])]
    campaign: Option<String>,
    #[arg(long, default_value = "scenarios/industrial_district.toml")]
    scenario: PathBuf,
    #[arg(long, default_value_t = 42)]
    seed: u64,
    #[arg(long, default_value_t = 60)]
    days: u64,
    #[arg(long)]
    save: Option<PathBuf>,
    /// Enable the M1 encounter with a versioned yard layout.
    #[arg(long)]
    yard_layout: Option<PathBuf>,
    /// Enable the M2 clinic loop using this district layout and a yard layout.
    #[arg(long, requires = "yard_layout")]
    district_layout: Option<PathBuf>,
    /// Expand the district with a persistent roster and public routines.
    #[arg(long, requires = "district_layout")]
    neighborhood: Option<PathBuf>,
    /// Enable paid workshop shifts with a versioned work layout.
    #[arg(long, requires = "district_layout")]
    workshop_layout: Option<PathBuf>,
    /// Enable a named district companion and supply handoffs.
    #[arg(long, requires = "district_layout")]
    companion_layout: Option<PathBuf>,
    /// Expand the district with a civic plaza and an authorized reserve.
    #[arg(long, requires_all = ["district_layout", "neighborhood"])]
    civic_plaza: Option<PathBuf>,
    /// Enable East Quay and its water institutions.
    #[arg(long, requires = "civic_plaza")]
    waterfront: Option<PathBuf>,
    /// Add private character profiles and public faction platforms.
    #[arg(long)]
    social_profiles: Option<PathBuf>,
    /// Add the Workers’ Quarter and its assembly vote.
    #[arg(long, requires_all = ["civic_plaza", "workshop_layout"])]
    quarter: Option<PathBuf>,
    /// Add individual items and local containers.
    #[arg(long)]
    inventory: Option<PathBuf>,
    /// Add the quarter's chartered lending office.
    #[arg(long, requires_all = ["quarter", "inventory"])]
    lending_charter: Option<PathBuf>,
    /// Add a cooperative registry with autonomous founding and recruitment.
    #[arg(long, requires = "quarter")]
    cooperative_charter: Option<PathBuf>,
    /// Add a reserved charter and its optional runtime chapter program.
    #[arg(long)]
    association_charter: Option<PathBuf>,
    /// Let visible service outcomes change public support.
    #[arg(long)]
    public_sentiment: Option<PathBuf>,
}
#[derive(Args)]
#[group(required = true, multiple = false)]
struct View {
    #[arg(long)]
    actor: Option<u32>,
    #[arg(long)]
    developer: bool,
}
impl View {
    fn context(&self) -> ViewContext {
        if self.developer {
            ViewContext::Developer
        } else {
            ViewContext::Actor(PersonId(self.actor.unwrap_or(0)))
        }
    }
}
fn create(options: &NewWorld) -> sim_core::Result<World> {
    let mut world = if options.campaign.as_deref() == Some("velin-v5") {
        sim_core::campaign::velin_v5(options.seed)?
    } else if options.campaign.as_deref() == Some("velin-v6") {
        sim_core::campaign::velin_v6(options.seed)?
    } else if options.campaign.as_deref() == Some("velin-v7") {
        sim_core::campaign::velin_v7(options.seed)?
    } else if options.campaign.is_some() {
        sim_core::campaign::velin(options.seed)?
    } else {
        custom_world(options)?
    };
    world.advance(options.days)?;
    if let Some(path) = &options.save {
        sim_store::save(path, &world)?;
    }
    Ok(world)
}
fn custom_world(options: &NewWorld) -> sim_core::Result<World> {
    let text =
        std::fs::read_to_string(&options.scenario).map_err(|e| format!("read scenario: {e}"))?;
    let mut scenario = Scenario::parse(&text)?;
    if let Some(path) = &options.yard_layout {
        let layout = std::fs::read_to_string(path).map_err(|e| format!("read yard layout: {e}"))?;
        scenario = scenario.with_yard(sim_core::YardLayout::parse(&layout)?)?;
    }
    if let Some(path) = &options.district_layout {
        let layout =
            std::fs::read_to_string(path).map_err(|e| format!("read district layout: {e}"))?;
        scenario = scenario.with_district(sim_core::DistrictLayout::parse(&layout)?)?;
    }
    if let Some(path) = &options.neighborhood {
        let content =
            std::fs::read_to_string(path).map_err(|e| format!("read neighborhood: {e}"))?;
        scenario = scenario.with_neighborhood(sim_core::NeighborhoodContent::parse(&content)?)?;
    }
    if let Some(path) = &options.workshop_layout {
        let layout =
            std::fs::read_to_string(path).map_err(|e| format!("read workshop layout: {e}"))?;
        scenario = scenario.with_workshop(sim_core::WorkshopLayout::parse(&layout)?)?;
    }
    if let Some(path) = &options.companion_layout {
        let layout = std::fs::read_to_string(path).map_err(|e| format!("read companion: {e}"))?;
        scenario = scenario.with_companion(sim_core::CompanionLayout::parse(&layout)?)?;
    }
    if let Some(path) = &options.civic_plaza {
        let content =
            std::fs::read_to_string(path).map_err(|e| format!("read civic plaza: {e}"))?;
        scenario = scenario.with_civic(sim_core::CivicContent::parse(&content)?)?;
    }
    if let Some(path) = &options.waterfront {
        let content = std::fs::read_to_string(path).map_err(|e| format!("read waterfront: {e}"))?;
        scenario = scenario.with_waterfront(sim_core::WaterfrontContent::parse(&content)?)?;
    }
    if let Some(path) = &options.social_profiles {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read social profiles: {error}"))?;
        scenario = scenario.with_social_profiles(SocialProfiles::parse(&content)?)?;
    }
    if let Some(path) = &options.quarter {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read workers' quarter: {error}"))?;
        scenario = scenario.with_quarter(sim_core::QuarterContent::parse(&content)?)?;
    }
    if let Some(path) = &options.inventory {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read inventory layout: {error}"))?;
        scenario = scenario.with_inventory(sim_core::InventoryLayout::parse(&content)?)?;
    }
    if let Some(path) = &options.lending_charter {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read lending charter: {error}"))?;
        scenario = scenario.with_lending_charter(LendingCharter::parse(&content)?)?;
    }
    if let Some(path) = &options.association_charter {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read association charter: {error}"))?;
        scenario
            .charters
            .push(sim_core::AssociationCharter::parse(&content)?);
        scenario.validate()?;
    }
    if let Some(path) = &options.cooperative_charter {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read cooperative charter: {error}"))?;
        scenario =
            scenario.with_cooperative_charter(sim_core::CooperativeCharter::parse(&content)?)?;
    }
    if let Some(path) = &options.public_sentiment {
        let content = std::fs::read_to_string(path)
            .map_err(|error| format!("read public sentiment: {error}"))?;
        scenario = scenario.with_public_sentiment(sim_core::PublicSentiment::parse(&content)?)?;
    }
    World::new(scenario, options.seed)
}

fn observer(world: &World) -> sim_core::Result<()> {
    println!("{}",serde_json::to_string_pretty(&serde_json::json!({"mode":"developer observer (spoilers)","digest":world.digest()?,"state":world.snapshot(ViewContext::Developer)?,"events":world.events()})).map_err(|e|e.to_string())?);
    Ok(())
}
fn entity(text: &str) -> sim_core::Result<Entity> {
    let (kind, id) = text
        .split_once(':')
        .ok_or("entity must be person:ID, organization:ID, location:ID or institution:ID")?;
    let id = id.parse::<u32>().map_err(|_| "invalid entity ID")?;
    match kind {
        "person" => Ok(Entity::Person(PersonId(id))),
        "organization" => Ok(Entity::Organization(OrgId(id))),
        "location" => Ok(Entity::Location(LocationId(id))),
        "institution" => Ok(Entity::Institution(InstitutionId(id))),
        _ => Err("unknown entity kind".into()),
    }
}
fn execute(cli: Cli) -> sim_core::Result<()> {
    let start = Instant::now();
    match cli.command {
        Action::Run(options) => observer(&create(&options)?)?,
        Action::Generate { options, out } => {
            if !(30..=90).contains(&options.days) {
                return Err("prehistory generation requires 30–90 days".into());
            }
            let world = create(&options)?;
            sim_store::save(out, &world)?;
            observer(&world)?;
        }
        Action::Resume { save, days, out } => {
            let mut world = sim_store::load(save)?;
            world.advance(days)?;
            sim_store::save(out, &world)?;
            observer(&world)?;
        }
        Action::Inspect { save, view } => {
            let world = sim_store::load(save)?;
            println!(
                "{}",
                serde_json::to_string_pretty(&world.snapshot(view.context())?)
                    .map_err(|e| e.to_string())?
            );
        }
        Action::DeveloperReport { save, out } => {
            let world = sim_store::load(save)?;
            inspector::write(&world, &out)?;
            println!("Created developer report at {}", out.display());
        }
        Action::DeveloperObserve { save, port } => observer::serve(sim_store::load(&save)?, port)?,
        Action::History {
            save,
            entity: target,
            view,
        } => {
            let world = sim_store::load(save)?;
            println!(
                "{}",
                serde_json::to_string_pretty(&world.history(view.context(), entity(&target)?)?)
                    .map_err(|e| e.to_string())?
            );
        }
        Action::Replay { save } => {
            let world = sim_store::load(save)?;
            let replay = world.replay()?;
            println!(
                "Replay matched: tick={} events={} digest={}",
                replay.tick(),
                replay.events().len(),
                replay.digest()?
            );
        }
        Action::Command {
            save,
            out,
            actor,
            request,
        } => {
            let mut world = sim_store::load(save)?;
            let envelope: Envelope =
                serde_json::from_str(&request).map_err(|e| format!("command JSON: {e}"))?;
            let receipt = world.submit(
                Controller {
                    character: PersonId(actor),
                },
                envelope,
            )?;
            sim_store::save(out, &world)?;
            println!(
                "{}",
                serde_json::to_string(&receipt).map_err(|e| e.to_string())?
            );
        }
    }
    eprintln!("elapsed_ms={}", start.elapsed().as_millis());
    Ok(())
}
fn main() {
    if let Err(error) = execute(Cli::parse()) {
        eprintln!("error: {error}");
        std::process::exit(1);
    }
}
