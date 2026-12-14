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
    shift_session: bool,
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for FoundryBridge {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            world: None,
            checkpoint: None,
            shift_session: false,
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
            "furniture": view.furniture,
            "encounters": world.encounter_views(actor)?,
            "stations": view.exertion_stations,
            "spatial": world.spatial_layout(),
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
    fn start_salt_house(&mut self) -> GString {
        response((|| {
            let mut world = World::new(
                Scenario::parse(include_str!("../../../scenarios/salt_house.toml"))?,
                1,
            )?;
            world.bind_local_player()?;
            self.world = Some(world);
            self.shift_session = true;
            self.checkpoint = None;
            self.view()
        })())
    }

    #[func]
    fn save_shift(&self, path: GString) -> GString {
        response((|| {
            if !self.shift_session {
                return Err("start a Salt House shift first".into());
            }
            let path = path.to_string();
            let world = self.world()?;
            if std::path::Path::new(&path).exists()
                && sim_store::load(&path)?.content_digest()? != world.content_digest()?
            {
                return Err("existing save belongs to different content".into());
            }
            sim_store::save(path, world)?;
            self.view()
        })())
    }

    #[func]
    fn load_shift(&mut self, path: GString) -> GString {
        response((|| {
            if !self.shift_session {
                return Err("start a Salt House shift first".into());
            }
            let world = sim_store::load(path.to_string())?;
            if self.world()?.content_digest()? != world.content_digest()? {
                return Err("different shift content".into());
            }
            self.world = Some(world);
            self.checkpoint = None;
            self.view()
        })())
    }

    #[func]
    fn reset_session(&mut self) -> GString {
        response((|| {
            self.world = Some(new_world()?);
            self.shift_session = false;
            self.checkpoint = None;
            self.view()
        })())
    }

    #[func]
    fn signal_contact(
        &mut self,
        id: u32,
        round: u32,
        beat: u8,
        receiver: u32,
        emitter: u32,
        at: Vector2i,
    ) -> GString {
        response((|| {
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::Encounter {
                        encounter: sim_core::EncounterId(id),
                        action: sim_core::EncounterAction::Tag {
                            round,
                            beat,
                            recipient: sim_core::PersonId(receiver),
                            emitter: ItemId(emitter),
                        },
                        at: YardPoint { x: at.x, z: at.y },
                    },
                },
            )?;
            self.view()
        })())
    }

    #[func]
    fn use_encounter(&mut self, id: u32, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            use sim_core::EncounterAction::*;
            let action = match action.to_string().as_str() {
                "Begin" => Begin,
                "Repelled" => Repelled,
                "Overrun" => Overrun,
                "Escaped" => Escaped,
                "BeginRelay" => BeginRelay,
                "Assist" => Assist,
                "Assign" => Assign,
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
    fn crew_arrival(
        &mut self,
        id: u32,
        helper: u32,
        waypoint: i32,
        x_cm: i32,
        z_cm: i32,
    ) -> GString {
        response((|| {
            let world = self.world.as_mut().ok_or("start a Foundry session")?;
            let controller = world.player_controller();
            let encounter = sim_core::EncounterId(id);
            if !world
                .encounter_views(controller.character)?
                .iter()
                .any(|e| {
                    e.definition.id == encounter
                        && e.definition.helper == sim_core::PersonId(helper)
                        && e.phase == Some(sim_core::EncounterAction::Assign)
                })
            {
                return Err("unassigned helper".into());
            }
            let action = if waypoint == -1 {
                sim_core::EncounterAction::Delegate
            } else {
                sim_core::EncounterAction::Waypoint(
                    u8::try_from(waypoint).map_err(|_| "invalid waypoint")?,
                )
            };
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::Encounter {
                        encounter,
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
    fn discharge_seal(&mut self, id: GString, item: u32, from: Vector2i, hit: Vector2i) -> GString {
        response((|| {
            let world = self.world.as_mut().ok_or("start a shift")?;
            let controller = world.player_controller();
            world.submit(
                controller,
                Envelope {
                    id: world.next_command_id(),
                    actor: controller.character,
                    command: Command::Furniture {
                        id: id.to_string(),
                        action: sim_core::FurnitureAction::Induction {
                            item: ItemId(item),
                            from: YardPoint {
                                x: from.x,
                                z: from.y,
                            },
                        },
                        at: YardPoint { x: hit.x, z: hit.y },
                    },
                },
            )?;
            self.view()
        })())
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
            let action = crate::physical_sample(kind, measurement)?;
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
