//! An isolated local developer session for the Foundry test scene.
use crate::response;
use godot::prelude::*;
use serde_json::{Value, json};
use sim_core::{
    ActivityContact, Command, ContainerId, Envelope, InventoryAction, InventoryLayout,
    InventoryTransfer, ItemId, Result, Scenario, ViewContext, World, YardPoint,
};

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct FoundryBridge {
    world: Option<World>,
    checkpoint: Option<Vec<u8>>,
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for FoundryBridge {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            world: None,
            checkpoint: None,
            base,
        }
    }
}

fn new_world() -> Result<World> {
    let source = Scenario::parse(include_str!("../../../scenarios/foundry_01.toml"))?
        .with_inventory(InventoryLayout::parse(include_str!(
            "../../../scenarios/foundry_01_inventory.toml"
        ))?)?;
    let mut world = World::new(source, 1)?;
    world.bind_local_player()?;
    Ok(world)
}

impl FoundryBridge {
    fn world(&self) -> Result<&World> {
        self.world.as_ref().ok_or("start a Foundry session".into())
    }

    fn view(&self) -> Result<Value> {
        let world = self.world()?;
        let actor = world.player_controller().character;
        let view = world.snapshot(ViewContext::Actor(actor))?;
        let person = world.people().get(&actor).ok_or("missing Foundry actor")?;
        Ok(json!({
            "actor": actor,
            "name": person.name,
            "active": person.active,
            "inventory": view.inventory,
            "furniture": world.furniture_at(person.location).map(|(f, broken)| json!({"id":f.id,"at":f.at,"broken":broken})).collect::<Vec<_>>(),
            "encounters": world.encounter_views(actor)?,
            "stations": view.exertion_stations,
            "condition": world.character_condition(actor),
            "mobility": world.character_condition(actor).ok_or("missing condition")?.mobility_percent(),
            "winded": view.people.iter().find(|p| p.id == actor).and_then(|p| p.winded).ok_or("missing actor condition")?,
            "digest": world.digest()?,
            "commands": world.next_command_id() - 1,
            "events": world.events().len(),
            "checkpoint": self.checkpoint.is_some(),
        }))
    }
}

#[godot_api]
impl FoundryBridge {
    #[func]
    fn reset_session(&mut self) -> GString {
        response((|| {
            self.world = Some(new_world()?);
            self.checkpoint = None;
            self.view()
        })())
    }

    #[func]
    fn use_encounter(&mut self, id: u32, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            use sim_core::EncounterAction::*;
            let action = match action.to_string().as_str() {
                "Begin" => Begin,
                "Assist" => Assist,
                "Delegate" => Delegate,
                "Interrupt" => Interrupt,
                "Resume" => Resume,
                "Abandon" => Abandon,
                _ => return Err("unknown incident action".into()),
            };
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::Encounter {
                        encounter: sim_core::EncounterId(id),
                        action,
                        at: YardPoint { x: x_cm, z: z_cm },
                    },
                },
            )?;
            self.view()
        })())
    }
    #[func]
    fn inspect_session(&self) -> GString {
        response(self.view())
    }

    #[func]
    fn change_furniture(
        &mut self,
        id: GString,
        mode: GString,
        speed_cm_s: u16,
        x_cm: i32,
        z_cm: i32,
    ) -> GString {
        response((|| {
            use sim_core::FurnitureAction;
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            let action = match mode.to_string().as_str() {
                "impact" => FurnitureAction::Impact { speed_cm_s },
                "test" => FurnitureAction::LoadTest,
                "rebuild" => FurnitureAction::Rebuild,
                _ => return Err("unavailable fixture interaction".into()),
            };
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::Furniture {
                        id: id.to_string(),
                        action,
                        at: YardPoint { x: x_cm, z: z_cm },
                    },
                },
            )?;
            self.view()
        })())
    }

    #[func]
    fn transfer_tagged(
        &mut self,
        store: bool,
        item: u32,
        container: u32,
        x_cm: i32,
        z_cm: i32,
    ) -> GString {
        response((|| {
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            let command = Command::Inventory {
                transfer: InventoryTransfer {
                    action: if store {
                        InventoryAction::Store
                    } else {
                        InventoryAction::Take
                    },
                    item: ItemId(item),
                    container: ContainerId(container),
                },
                at: YardPoint { x: x_cm, z: z_cm },
            };
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command,
                },
            )?;
            self.view()
        })())
    }

    #[func]
    fn use_activity_station(&mut self, rest: bool, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::ActivityContact {
                        action: if rest {
                            ActivityContact::Rest
                        } else {
                            ActivityContact::Work
                        },
                        at: YardPoint { x: x_cm, z: z_cm },
                    },
                },
            )?;
            self.view()
        })())
    }

    #[func]
    fn report_activity(
        &mut self,
        kind: GString,
        measurement: u16,
        x_cm: i32,
        z_cm: i32,
    ) -> GString {
        response((|| {
            let action = match kind.to_string().as_str() {
                "sprint" => ActivityContact::Sprint {
                    distance_cm: measurement,
                },
                "landing" => ActivityContact::Landing {
                    speed_cm_s: measurement,
                },
                "aid" if measurement == 0 => ActivityContact::FirstAid,
                _ => return Err("unsupported physical outcome".into()),
            };
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::ActivityContact {
                        action,
                        at: YardPoint { x: x_cm, z: z_cm },
                    },
                },
            )?;
            self.view()
        })())
    }

    #[func]
    fn advance_recovery_day(&mut self) -> GString {
        response((|| {
            self.world
                .as_mut()
                .ok_or("start a Foundry session")?
                .advance(1)?;
            self.view()
        })())
    }

    #[func]
    fn checkpoint_session(&mut self) -> GString {
        response((|| {
            self.checkpoint = Some(self.world()?.canonical_bytes()?);
            self.view()
        })())
    }

    #[func]
    fn restore_session(&mut self) -> GString {
        response((|| {
            let checkpoint = self
                .checkpoint
                .as_deref()
                .ok_or("make a Foundry checkpoint first")?;
            self.world = Some(World::from_snapshot(checkpoint)?);
            self.view()
        })())
    }

    #[func]
    fn verify_replay(&self) -> GString {
        response((|| {
            let world = self.world()?;
            let replayed = world.replay()?;
            if &replayed != world {
                return Err("Foundry replay diverged".into());
            }
            self.view()
        })())
    }
}
