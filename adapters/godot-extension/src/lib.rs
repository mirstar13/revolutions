//! Trusted local presentation adapter. Commands are bound to the scenario session character, never a caller-selected actor.
use godot::prelude::*;
use sim_core::PublicSentiment;
use sim_core::{
    CivicContent, Command, CompanionLayout, CooperativeAction, CooperativeCharter, DistrictLayout,
    Envelope, InventoryLayout, LendingCharter, NeighborhoodContent, OfficeId, OrgId, PersonId,
    QuarterContent, Scenario, SocialProfiles, ViewContext, WaterfrontContent, WorkshopLayout,
    World, YardLayout, YardPoint,
};

mod foundry;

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
fn yard_layout() -> sim_core::Result<YardLayout> {
    YardLayout::parse(include_str!("../../../scenarios/service_yard.toml"))
}

fn district_layout() -> sim_core::Result<DistrictLayout> {
    DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml"))
}

fn world_for(seed: i64, district: bool) -> sim_core::Result<World> {
    let seed = u64::try_from(seed).map_err(|_| "seed must be nonnegative")?;
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?
        .with_yard(yard_layout()?)?;
    let scenario = if district {
        scenario
            .with_district(district_layout()?)?
            .with_condition(include_str!("../../../scenarios/velin_condition.toml"))?
            .with_furniture(include_str!("../../../scenarios/velin_fixtures.toml"))?
            .with_neighborhood(NeighborhoodContent::parse(include_str!(
                "../../../scenarios/velin_residents.toml"
            ))?)?
            .with_workshop(WorkshopLayout::parse(include_str!(
                "../../../scenarios/workshop_shift.toml"
            ))?)?
            .with_companion(CompanionLayout::parse(include_str!(
                "../../../scenarios/clinic_companion.toml"
            ))?)?
            .with_civic(CivicContent::parse(include_str!(
                "../../../scenarios/civic_plaza.toml"
            ))?)?
            .with_waterfront(WaterfrontContent::parse(include_str!(
                "../../../scenarios/east_quay.toml"
            ))?)?
            .with_social_profiles(SocialProfiles::parse(include_str!(
                "../../../scenarios/velin_social_profiles_v3.toml"
            ))?)?
            .with_quarter(QuarterContent::parse(include_str!(
                "../../../scenarios/workers_quarter.toml"
            ))?)?
            .with_inventory(InventoryLayout::parse(include_str!(
                "../../../scenarios/workers_quarter_inventory_v2.toml"
            ))?)?
            .with_lending_charter(LendingCharter::parse(include_str!(
                "../../../scenarios/workers_quarter_lending.toml"
            ))?)?
            .with_cooperative_charter(CooperativeCharter::parse(include_str!(
                "../../../scenarios/courtyard_cooperative.toml"
            ))?)?
            .with_public_sentiment(PublicSentiment::parse(include_str!(
                "../../../scenarios/velin_public_sentiment_v2.toml"
            ))?)?
    } else {
        scenario
    };
    let mut world = World::new(scenario, seed)?;
    world.bind_local_player()?;
    Ok(world)
}

fn physical_sample(kind: GString, amount: u16) -> sim_core::Result<sim_core::ActivityContact> {
    use sim_core::ActivityContact::*;
    match kind.to_string().as_str() {
        "sprint" => Ok(Sprint {
            distance_cm: amount,
        }),
        "landing" => Ok(Landing { speed_cm_s: amount }),
        "recover" if amount == 8 => Ok(Recover { seconds: 8 }),
        "aid" if amount == 0 => Ok(FirstAid),
        _ => Err("unsupported physical outcome".into()),
    }
}

impl SimBridge {
    fn submit(&mut self, command: Command) -> sim_core::Result<serde_json::Value> {
        let world = self.world.as_mut().ok_or("simulation not initialized")?;
        let controller = world.player_controller();
        let character = controller.character;
        world.submit(
            controller,
            Envelope {
                id: world.next_command_id(),
                actor: character,
                command,
            },
        )?;
        self.view()
    }

    fn view(&self) -> sim_core::Result<serde_json::Value> {
        let world = self.world.as_ref().ok_or("simulation not initialized")?;
        serde_json::to_value(
            world.snapshot(ViewContext::Actor(world.player_controller().character))?,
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
            self.world = Some(world_for(seed, false)?);
            self.view()
        })())
    }
    #[func]
    fn initialize_district(&mut self, seed: i64) -> GString {
        response((|| {
            self.world = Some(world_for(seed, true)?);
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
    fn service_fixture(&mut self, id: GString, rebuild: bool, x_cm: i32, z_cm: i32) -> GString {
        response(self.submit(Command::Furniture {
            id: id.to_string(),
            action: if rebuild {
                sim_core::FurnitureAction::Rebuild
            } else {
                sim_core::FurnitureAction::LoadTest
            },
            at: YardPoint { x: x_cm, z: z_cm },
        }))
    }
    #[func]
    fn report_activity(&mut self, kind: GString, amount: u16, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = physical_sample(kind, amount)?;
            self.submit(Command::ActivityContact {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }
    #[func]
    fn yard_action(&mut self, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = serde_json::from_value(serde_json::Value::String(action.to_string()))
                .map_err(|error| format!("invalid yard action: {error}"))?;
            self.submit(Command::Yard {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn district_action(&mut self, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = serde_json::from_value(serde_json::Value::String(action.to_string()))
                .map_err(|error| format!("invalid district action: {error}"))?;
            self.submit(Command::District {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn workshop_action(&mut self, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = serde_json::from_value(serde_json::Value::String(action.to_string()))
                .map_err(|error| format!("invalid workshop action: {error}"))?;
            self.submit(Command::Workshop {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn companion_action(
        &mut self,
        action: GString,
        x_cm: i32,
        z_cm: i32,
        peer_x_cm: i32,
        peer_z_cm: i32,
    ) -> GString {
        response((|| {
            let action = serde_json::from_value(serde_json::Value::String(action.to_string()))
                .map_err(|error| format!("invalid companion action: {error}"))?;
            self.submit(Command::Companion {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
                peer: YardPoint {
                    x: peer_x_cm,
                    z: peer_z_cm,
                },
            })
        })())
    }

    #[func]
    fn companion_dialogue(&self, x_cm: i32, z_cm: i32, peer_x_cm: i32, peer_z_cm: i32) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let line = world.companion_dialogue(
                world.player_controller().character,
                YardPoint { x: x_cm, z: z_cm },
                YardPoint {
                    x: peer_x_cm,
                    z: peer_z_cm,
                },
            )?;
            serde_json::to_value(line).map_err(|error| error.to_string())
        })())
    }

    #[func]
    fn courtyard_dialogue(
        &self,
        resident: i64,
        x_cm: i32,
        z_cm: i32,
        peer_x_cm: i32,
        peer_z_cm: i32,
    ) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let line = world.courtyard_dialogue(
                world.player_controller().character,
                PersonId(u32::try_from(resident).map_err(|_| "invalid resident ID")?),
                YardPoint { x: x_cm, z: z_cm },
                YardPoint {
                    x: peer_x_cm,
                    z: peer_z_cm,
                },
            )?;
            serde_json::to_value(line).map_err(|error| error.to_string())
        })())
    }

    #[func]
    fn civic_action(&mut self, action_json: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = serde_json::from_str(&action_json.to_string())
                .map_err(|error| format!("invalid civic action: {error}"))?;
            self.submit(Command::Civic {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn quarter_ballot(&mut self, project: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let project = serde_json::from_value(serde_json::Value::String(project.to_string()))
                .map_err(|error| format!("invalid quarter project: {error}"))?;
            self.submit(Command::QuarterBallot {
                project,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn inventory_action(&mut self, transfer: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let transfer = serde_json::from_str(&transfer.to_string())
                .map_err(|error| format!("invalid inventory transfer: {error}"))?;
            self.submit(Command::Inventory {
                transfer,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn lending_action(&mut self, office: i64, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let office = OfficeId(u32::try_from(office).map_err(|_| "invalid office ID")?);
            let action = serde_json::from_str(&action.to_string())
                .map_err(|error| format!("invalid lending action: {error}"))?;
            self.submit(Command::LendingOffice {
                office,
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn cooperative_action(&mut self, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action: CooperativeAction =
                serde_json::from_value(serde_json::Value::String(action.to_string()))
                    .map_err(|error| format!("invalid cooperative action: {error}"))?;
            self.submit(Command::Cooperative {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn quay_action(&mut self, action: GString, x_cm: i32, z_cm: i32) -> GString {
        response((|| {
            let action = serde_json::from_value(serde_json::Value::String(action.to_string()))
                .map_err(|error| format!("invalid quay action: {error}"))?;
            self.submit(Command::Quay {
                action,
                at: YardPoint { x: x_cm, z: z_cm },
            })
        })())
    }

    #[func]
    fn save_campaign(&self, path: GString) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            sim_store::save(path.to_string(), world)?;
            self.view()
        })())
    }

    #[func]
    fn load_campaign(&mut self, path: GString) -> GString {
        response((|| {
            let mut world = sim_store::load(path.to_string())?;
            let view = world.snapshot(ViewContext::Actor(world.player_controller().character))?;
            let expected = yard_layout()?;
            let mut legacy_yard = expected.clone();
            legacy_yard.cartridge_rack = None;
            if !view
                .yard
                .as_ref()
                .is_some_and(|yard| yard.layout == expected || yard.layout == legacy_yard)
            {
                return Err("save does not use this service-yard layout".into());
            }
            let prior_district = self
                .world
                .as_ref()
                .map(|world| {
                    world.snapshot(ViewContext::Actor(world.player_controller().character))
                })
                .transpose()?
                .is_some_and(|snapshot| snapshot.district.is_some());
            let expected = district_layout()?;
            if !matches!(&view.district, Some(district) if prior_district && district.layout == expected)
                && (prior_district || view.district.is_some())
            {
                return Err("save does not match the current district mode".into());
            }
            world.bind_local_player()?;
            let value = serde_json::to_value(view).map_err(|error| error.to_string())?;
            self.world = Some(world);
            Ok(value)
        })())
    }

    #[func]
    fn join_organization(&mut self, organization: i64) -> GString {
        response((|| {
            let organization =
                OrgId(u32::try_from(organization).map_err(|_| "invalid organization")?);
            self.submit(Command::Join { organization })
        })())
    }
}
