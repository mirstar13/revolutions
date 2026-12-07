//! Trusted local presentation adapter. Commands are bound to character 1, never a caller-selected actor.
use godot::prelude::*;
use sim_core::{Command, Controller, Envelope, OrgId, PersonId, Scenario, ViewContext, World};

struct RevolutionExtension;
// SAFETY: all engine interaction uses godot-rust's generated bindings on Godot's main thread.
// This type has no manual FFI callbacks or shared mutable simulation state.
#[gdextension]
unsafe impl ExtensionLibrary for RevolutionExtension {}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct SimBridge {
    world: Option<World>,
    base: Base<RefCounted>,
}
#[godot_api]
impl IRefCounted for SimBridge {
    fn init(base: Base<RefCounted>) -> Self {
        Self { world: None, base }
    }
}
fn response(value: sim_core::Result<serde_json::Value>) -> GString {
    match value {
        Ok(value) => serde_json::json!({"ok":true,"value":value})
            .to_string()
            .as_str()
            .into(),
        Err(error) => serde_json::json!({"ok":false,"error":error})
            .to_string()
            .as_str()
            .into(),
    }
}
impl SimBridge {
    fn view(&self) -> sim_core::Result<serde_json::Value> {
        serde_json::to_value(
            self.world
                .as_ref()
                .ok_or("simulation not initialized")?
                .snapshot(ViewContext::Actor(PersonId(1)))?,
        )
        .map_err(|e| e.to_string())
    }
}
#[godot_api]
impl SimBridge {
    /// Original versioned fixture, compiled into the local adapter for offline startup.
    #[func]
    fn initialize(&mut self, seed: i64) -> GString {
        response((|| {
            let seed = u64::try_from(seed).map_err(|_| "seed must be nonnegative")?;
            let scenario =
                Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?;
            let world = World::new(scenario, seed)?;
            self.world = Some(world);
            self.view()
        })())
    }
    #[func]
    fn snapshot(&self) -> GString {
        response(self.view())
    }
    /// Explicit local observer stepping, not frame-delta driven mutation.
    #[func]
    fn advance_days(&mut self, days: i64) -> GString {
        response((|| {
            let days = u64::try_from(days).map_err(|_| "days must be nonnegative")?;
            self.world
                .as_mut()
                .ok_or("simulation not initialized")?
                .advance(days)?;
            self.view()
        })())
    }
    #[func]
    fn join_organization(&mut self, organization: i64) -> GString {
        response((|| {
            let organization =
                OrgId(u32::try_from(organization).map_err(|_| "invalid organization")?);
            let world = self.world.as_mut().ok_or("simulation not initialized")?;
            world.submit(
                Controller {
                    character: PersonId(1),
                },
                Envelope {
                    id: world.next_command_id(),
                    actor: PersonId(1),
                    command: Command::Join { organization },
                },
            )?;
            self.view()
        })())
    }
}
