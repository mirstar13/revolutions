//! Trusted local presentation adapter. Commands are bound to the scenario session character, never a caller-selected actor.
use godot::prelude::*;
use sim_core::{
    Command, CooperativeAction, Envelope, OfficeId, OrgId, PersonId, Scenario, ViewContext, World,
    YardPoint,
    campaign::{district_layout, yard_layout},
};

mod foundry;
mod walking_save;

struct RevolutionExtension;
// SAFETY: all engine interaction uses godot-rust's generated bindings on Godot's main thread.
// This type has no manual FFI callbacks or shared mutable simulation state.
#[gdextension]
unsafe impl ExtensionLibrary for RevolutionExtension {}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct SimBridge {
    world: Option<World>,
    #[cfg(debug_assertions)]
    timings: std::collections::VecDeque<(&'static str, bool, u64)>,
    base: Base<RefCounted>,
}
#[godot_api]
impl IRefCounted for SimBridge {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            world: None,
            #[cfg(debug_assertions)]
            timings: Default::default(),
            base,
        }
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
fn world_for(seed: i64, district: bool) -> sim_core::Result<World> {
    let seed = u64::try_from(seed).map_err(|_| "seed must be nonnegative")?;
    if district {
        return sim_core::campaign::velin(seed);
    }
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?
        .with_yard(yard_layout()?)?;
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

// Shared by Velin and the isolated reference adapters. No caller-supplied actor or privileges.
fn submit_local(world: &mut World, command: Command) -> sim_core::Result<()> {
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
    Ok(())
}

impl SimBridge {
    // Measure the actual core operation, excluding view construction and JSON.
    // Debugging data is bounded and never enters a campaign or its input log.
    fn apply(
        &mut self,
        _kind: &'static str,
        operation: impl FnOnce(&mut World) -> sim_core::Result<()>,
    ) -> sim_core::Result<()> {
        let world = self.world.as_mut().ok_or("simulation not initialized")?;
        #[cfg(debug_assertions)]
        let start = std::time::Instant::now();
        let result = operation(world);
        #[cfg(debug_assertions)]
        {
            let us = start.elapsed().as_micros() as u64;
            if self.timings.len() == 160 {
                self.timings.pop_front();
            }
            self.timings.push_back((_kind, result.is_ok(), us));
        }
        result
    }

    fn submit(&mut self, command: Command) -> sim_core::Result<serde_json::Value> {
        self.apply("player", |w| submit_local(w, command))?;
        self.view()
    }

    // A single scoped batch for the current floor. No off-stage plans,
    // condition history, or private selection reasons in ordinary play.
    fn local_residents(world: &World) -> sim_core::Result<serde_json::Value> {
        use sim_core::routines::{INTERVALS, SECONDS};
        let clock = world.routines().ok_or("no resident clock")?;
        let actor = world.player_controller().character;
        let space = world.space(actor);
        let connected = world
            .spatial_layout()
            .is_some_and(|map| map.geometry.is_some());
        let mut local = Vec::new();
        for (&id, a) in &clock.agents {
            if !world
                .spatial_layout()
                .zip(space)
                .is_some_and(|(map, here)| map.same_scene(here, &a.position.space))
                || (a.courtyard_day && !connected)
                || id == actor
            {
                continue;
            }
            let goal = world.goal(id)?;
            local.push(serde_json::json!({
                "id":id, "name":world.people()[&id].name,
                "position":a.position, "appearance":world.appearance(id),
                "offstage_cm":a.offstage_cm(),
                "carried_case":world.held_case(id),
                "place":a.task.map(|t|t.place), "performing":a.performing,
                "target":goal.as_ref().map(|g|g.contact),
                "connection":goal.as_ref().and_then(|g|g.connection),
                "mobility":world.character_condition(id).map(|c|c.mobility_percent())
            }));
        }
        let mut view = serde_json::json!({"local":local,"seconds":SECONDS,"interval":clock.interval,"intervals":INTERVALS});
        if world.campaign().is_some_and(|c| c.version == 8) {
            view["revision"] = serde_json::json!(world.next_command_id());
        }
        Ok(view)
    }

    fn view(&self) -> sim_core::Result<serde_json::Value> {
        let world = self.world.as_ref().ok_or("simulation not initialized")?;
        let actor = world.player_controller().character;
        let snapshot = world.snapshot(ViewContext::Actor(actor))?;
        let mut view = serde_json::to_value(&snapshot).map_err(|e| e.to_string())?;
        if let Some(campaign) = world.campaign() {
            // Only disclose the actor and already projected public figures.
            let mut looks = serde_json::json!({});
            for id in std::iter::once(actor)
                .chain(snapshot.companion.iter().map(|c| c.layout.resident))
                .chain(snapshot.civic.iter().map(|c| c.steward))
                .chain(
                    snapshot
                        .neighborhood
                        .iter()
                        .flat_map(|n| n.street.iter().map(|p| p.id)),
                )
            {
                looks[id.0.to_string()] =
                    serde_json::json!(world.appearance(id).ok_or("missing campaign appearance")?);
            }
            if let Some(shift) = &snapshot.shift
                && let Some(local) = world
                    .encounter_views(actor)?
                    .into_iter()
                    .find(|e| e.definition.id == shift.id)
            {
                for id in [Some(local.definition.helper), local.definition.witness]
                    .into_iter()
                    .flatten()
                {
                    looks[id.0.to_string()] =
                        serde_json::json!(world.appearance(id).ok_or("missing shift appearance")?);
                }
                view["shift"]["local"] = serde_json::json!(local);
            }
            if let Some(scenery) = world.shift_scenery(actor) {
                for id in [scenery.helper, scenery.witness] {
                    looks[id.0.to_string()] =
                        serde_json::json!(world.appearance(id).ok_or("missing slip appearance")?);
                }
                view["shift"]["scenery"] = serde_json::json!(scenery);
            }
            view["appearances"] = looks;
            view["campaign"] = serde_json::json!(campaign);
            if world.routines().is_some() {
                if let Some(fields) = view["campaign"].as_object_mut() {
                    fields.remove("routines");
                    fields.remove("consequences");
                }
                view["routines"] = Self::local_residents(world)?;
            }
            view["space"] = serde_json::json!(world.space(actor));
            if campaign.version == 8
                && let Some(partner) = snapshot.companion.as_ref()
            {
                view["companion"]["space"] =
                    serde_json::json!(world.space(partner.layout.resident));
            }
            view["spatial"] = serde_json::json!(world.spatial_layout());
        }
        Ok(view)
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

    /// Historical fixture for the V7 route and its immutable save/replay gates.
    #[func]
    fn initialize_district_v7(&mut self, seed: i64) -> GString {
        response((|| {
            let seed = u64::try_from(seed).map_err(|_| "seed must be nonnegative")?;
            self.world = Some(sim_core::campaign::velin_v7(seed)?);
            self.view()
        })())
    }

    #[func]
    fn observe_passage(
        &mut self,
        connection: GString,
        before: Vector3i,
        after: Vector3i,
        follower: bool,
        revision: i64,
    ) -> GString {
        response((|| {
            let id = u64::try_from(revision).map_err(|_| "invalid revision")?;
            self.apply("passage", |w| {
                let controller = w.player_controller();
                let command = Command::Passage(sim_core::Passage {
                    connection: connection.to_string(),
                    before: before.to_array(),
                    after: after.to_array(),
                    follower,
                });
                w.submit(
                    controller,
                    Envelope {
                        id,
                        actor: controller.character,
                        command,
                    },
                )?;
                Ok(())
            })?;
            self.view()
        })())
    }

    #[func]
    fn snapshot(&self) -> GString {
        response(self.view())
    }
    #[func]
    fn step_residents(&mut self, observations: GString) -> GString {
        response((|| {
            let frame = serde_json::from_str(&observations.to_string())
                .map_err(|e| format!("resident contacts: {e}"))?;
            self.apply("residents", |w| w.step_routines(frame))?;
            Self::local_residents(self.world.as_ref().ok_or("simulation not initialized")?)
        })())
    }

    #[cfg(debug_assertions)]
    #[func]
    fn transaction_samples(&self) -> GString {
        response(Ok(serde_json::json!(self.timings)))
    }

    #[cfg(debug_assertions)]
    #[func]
    fn review_appearances(&self, ids: PackedInt32Array) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let mut looks = serde_json::json!({});
            for &id in ids.as_slice() {
                let person = PersonId(u32::try_from(id).map_err(|_| "invalid appearance id")?);
                looks[id.to_string()] =
                    serde_json::json!(world.appearance(person).ok_or("unknown appearance")?);
            }
            Ok(looks)
        })())
    }

    #[cfg(debug_assertions)]
    #[func]
    fn inspect_residents(&self) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let clock = world.routines().ok_or("no resident clock")?;
            let mut rows = Vec::new();
            for (&id, a) in &clock.agents {
                rows.push(serde_json::json!({"id":id,"name":world.people()[&id].name,
                    "activity":a,"goal":world.goal(id)?,"condition":world.character_condition(id)}));
            }
            Ok(
                serde_json::json!({"agents":rows,"day":world.tick(),"interval":clock.interval,"commands":world.next_command_id()-1,"events":world.events().len()}),
            )
        })())
    }

    #[func]
    fn cross_together(
        &mut self,
        connection: GString,
        destination: GString,
        x: i32,
        z: i32,
        peer_x: i32,
        peer_z: i32,
    ) -> GString {
        response(self.submit(Command::CrossTogether {
            connection: connection.to_string(),
            destination: destination.to_string(),
            at: YardPoint { x, z },
            peer: YardPoint {
                x: peer_x,
                z: peer_z,
            },
        }))
    }
    #[func]
    fn cross_connection(
        &mut self,
        connection: GString,
        destination: GString,
        x: i32,
        z: i32,
    ) -> GString {
        response(self.submit(Command::Cross {
            connection: connection.to_string(),
            destination: destination.to_string(),
            at: YardPoint { x, z },
        }))
    }
    #[func]
    fn advance_days(&mut self, days: i64) -> GString {
        response((|| {
            let days = u64::try_from(days).map_err(|_| "days must be nonnegative")?;
            self.apply("settlement", |w| w.advance(days))?;
            self.view()
        })())
    }
    #[func]
    fn shift_contact(&mut self, id: u32, action: GString, at: Vector2i) -> GString {
        response((|| {
            use sim_core::EncounterAction::*;
            let action = match action.to_string().as_str() {
                "Discover" => Discover,
                "Begin" => Begin,
                "Repelled" => Repelled,
                "Escaped" => Escaped,
                "Overrun" => Overrun,
                _ => return Err("unsupported shift contact".into()),
            };
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let encounter = sim_core::EncounterId(id);
            if world
                .shift_report(world.player_controller().character)
                .is_none_or(|s| s.id != encounter)
            {
                return Err("shift unavailable".into());
            }
            self.submit(Command::Encounter {
                encounter,
                action,
                at: YardPoint { x: at.x, z: at.y },
            })
        })())
    }

    #[func]
    fn discharge_seal(&mut self, id: GString, item: u32, from: Vector2i, hit: Vector2i) -> GString {
        response(self.submit(Command::Furniture {
            id: id.to_string(),
            action: sim_core::FurnitureAction::Induction {
                item: sim_core::ItemId(item),
                from: YardPoint {
                    x: from.x,
                    z: from.y,
                },
            },
            at: YardPoint { x: hit.x, z: hit.y },
        }))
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
    fn save_walk(&self, path: GString, local: GString) -> GString {
        response((|| {
            let world = self.world.as_ref().ok_or("simulation not initialized")?;
            let data = local.to_string();
            walking_save::check(world, &data)?;
            sim_store::save_with_presentation(path.to_string(), world, Some(&data))?;
            self.view()
        })())
    }

    #[func]
    fn load_campaign(&mut self, path: GString) -> GString {
        response((|| {
            let (mut world, local) = sim_store::load_with_presentation(path.to_string())?;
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
            let local = local
                .as_deref()
                .map(|text| walking_save::check(&world, text))
                .transpose()?;
            let old = self.world.replace(world);
            let mut view = match self.view() {
                Ok(view) => view,
                Err(err) => {
                    self.world = old;
                    return Err(err);
                }
            };
            if let Some(data) = local {
                view["resume"] = data;
            }
            Ok(view)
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
