//! Compiled campaign manifest. Required sources are embedded in dependency order.
//! Restore and replay use the complete Scenario in the save, never this constructor.
use crate::*;

#[derive(Clone, Debug, Serialize, Deserialize, Eq, PartialEq)]
#[serde(deny_unknown_fields)]
pub struct Campaign {
    pub id: String,
    pub version: u32,
    schema: u32,
    rules: String,
    base: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) consequences: Option<aftermath::Rules>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub(crate) routines: Option<routines::Plan>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Manifest {
    campaign: Campaign,
    spatial: SpatialLayout,
}

impl Campaign {
    pub(crate) fn validate(&self, s: &Scenario) -> Result<()> {
        if self.id != "velin"
            || !matches!(self.version, 3..=8)
            || self.consequences.as_ref()
                != if self.version >= 7 {
                    Some(aftermath::rules()?)
                } else {
                    None
                }
            || (self.version >= 5) != self.routines.is_some()
            || (matches!(self.version, 4 | 5) && s.spatial.as_ref() != Some(v4_layout()?)
                || (self.version >= 6 && !edition(self.version)?.matches(s)))
            || self.schema != s.schema
            || self.rules != RULES
            || self.base != s.content_version
            || s.social_profiles.as_ref().map(|p| p.version) != Some(3)
            || s.inventory.as_ref().map(|p| p.version) != Some(2)
            || s.public_sentiment.as_ref().map(|p| p.version) != Some(2)
            || s.district.is_none()
            || s.neighborhood.is_none()
            || s.exertion.is_none()
            || s.furniture.is_empty()
            || s.workshop.is_none()
            || s.companion.is_none()
            || s.civic.is_none()
            || s.waterfront.is_none()
            || s.quarter.is_none()
            || s.lending_charter.is_none()
            || s.cooperative_charter.is_none()
            || s.spatial.as_ref().is_none_or(|layout| {
                let Some(desk) = &layout.workshop_desk else {
                    return true;
                };
                s.yard
                    .as_ref()
                    .is_none_or(|yard| yard.location != layout.district)
                    || !layout.connections.iter().any(|c| {
                        c.id == "workshop.stairs"
                            && Some(&c.ends[0].space) == layout.exterior.as_ref()
                            && c.ends[1].space == desk.space
                    })
            })
        {
            return Err("incompatible or incomplete Velin campaign".into());
        }
        if let Some(rules) = self.consequences {
            rules.validate(s)?;
        }
        if let Some(plan) = &self.routines {
            plan.validate(self.version, s)?;
        }
        Ok(())
    }
}

impl World {
    pub fn campaign(&self) -> Option<&Campaign> {
        self.scenario.campaign.as_ref()
    }
}

pub fn yard_layout() -> Result<YardLayout> {
    YardLayout::parse(include_str!("../../../scenarios/service_yard.toml"))
}

pub fn district_layout() -> Result<DistrictLayout> {
    DistrictLayout::parse(include_str!("../../../scenarios/clinic_district.toml"))
}

const V4: &str = include_str!("../../../scenarios/velin_v4.toml");

// All committed transactions check the immutable versioned layout. Parse once.
fn v4_layout() -> Result<&'static SpatialLayout> {
    static LAYOUT: std::sync::OnceLock<Result<SpatialLayout>> = std::sync::OnceLock::new();
    LAYOUT
        .get_or_init(|| manifest(V4).map(|m| m.spatial))
        .as_ref()
        .map_err(Clone::clone)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct QuayExtension {
    room: SpatialRoom,
    connection: spatial::Connection,
    location: Location,
    people: [Person; 2],
    encounter: EncounterDefinition,
    seal: FurnitureFixture,
    cabinet: ContainerLayout,
    items: [ItemLayout; 2],
}

struct Edition {
    layout: SpatialLayout,
    quay: QuayExtension,
}

impl Edition {
    fn matches(&self, s: &Scenario) -> bool {
        s.spatial.as_ref() == Some(&self.layout)
            && self.layout.geometry.as_ref().is_none_or(|g| {
                s.neighborhood
                    .as_ref()
                    .is_some_and(|n| g.lanes.iter().all(|l| n.paths.contains(l)))
            })
            && self.quay.room.location == Some(self.quay.location.id)
            && s.locations.contains(&self.quay.location)
            && s.encounters.as_slice() == std::slice::from_ref(&self.quay.encounter)
            && s.furniture.contains(&self.quay.seal)
            && s.inventory.as_ref().is_some_and(|i| {
                i.containers.contains(&self.quay.cabinet)
                    && self.quay.items.iter().all(|item| i.items.contains(item))
            })
            && self.quay.people.iter().all(|p| s.people.contains(p))
            && s.waterfront.as_ref().is_some_and(|w| {
                s.institutions
                    .iter()
                    .any(|i| i.id == w.pump_house && Some(i.location) == self.quay.location.parent)
            })
    }
}

fn edition(version: u32) -> Result<&'static Edition> {
    static V6: std::sync::OnceLock<Result<Edition>> = std::sync::OnceLock::new();
    static V8: std::sync::OnceLock<Result<Edition>> = std::sync::OnceLock::new();
    let cache = if version == 8 { &V8 } else { &V6 };
    cache
        .get_or_init(|| {
            let quay: QuayExtension =
                toml::from_str(include_str!("../../../scenarios/velin_v6.toml"))
                    .map_err(|e| format!("Velin v6: {e}"))?;
            let mut layout = v4_layout()?.clone();
            layout.rooms.push(quay.room.clone());
            layout.connections.push(quay.connection.clone());
            if version == 8 {
                let geometry: passage::Geometry =
                    toml::from_str(include_str!("../../../scenarios/velin_v8.toml"))
                        .map_err(|e| format!("Velin v8: {e}"))?;
                geometry.install(&mut layout)?;
            }
            Ok(Edition { layout, quay })
        })
        .as_ref()
        .map_err(Clone::clone)
}

pub fn velin(seed: u64) -> Result<World> {
    velin_v8(seed)
}

pub fn velin_v8(seed: u64) -> Result<World> {
    quay_campaign(seed, 8)
}

pub fn velin_v7(seed: u64) -> Result<World> {
    quay_campaign(seed, 7)
}

pub fn velin_v6(seed: u64) -> Result<World> {
    quay_campaign(seed, 6)
}

fn quay_campaign(seed: u64, version: u32) -> Result<World> {
    let mut recipe = manifest(V4)?;
    recipe.campaign.version = version;
    if version >= 7 {
        recipe.campaign.consequences = Some(*aftermath::rules()?);
    }
    recipe.campaign.routines = Some(routines::definition(version)?.clone());
    recipe.spatial = edition(version)?.layout.clone();
    build(seed, recipe)
}

pub fn velin_v5(seed: u64) -> Result<World> {
    let mut recipe = manifest(V4)?;
    recipe.campaign.version = 5;
    recipe.campaign.routines = Some(routines::definition(recipe.campaign.version)?.clone());
    build(seed, recipe)
}

pub fn velin_v4(seed: u64) -> Result<World> {
    build(seed, manifest(V4)?)
}

pub fn velin_v3(seed: u64) -> Result<World> {
    build(
        seed,
        manifest(include_str!("../../../scenarios/velin_v3.toml"))?,
    )
}

fn manifest(source: &str) -> Result<Manifest> {
    toml::from_str(source).map_err(|e| format!("Velin manifest: {e}"))
}

fn build(seed: u64, manifest: Manifest) -> Result<World> {
    let scenario = Scenario::parse(include_str!("../../../scenarios/industrial_district.toml"))?
        .with_yard(yard_layout()?)?;
    let mut scenario = {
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
    };

    if let Some(geometry) = &manifest.spatial.geometry {
        let paths = &mut scenario
            .neighborhood
            .as_mut()
            .ok_or("missing neighborhood")?
            .paths;
        for lane in &geometry.lanes {
            let path = paths
                .iter_mut()
                .find(|p| p.activity == lane.activity)
                .ok_or("missing street lane")?;
            *path = lane.clone();
        }
    }

    if manifest.campaign.version >= 4 {
        let condition = scenario
            .exertion
            .as_mut()
            .and_then(|e| e.condition.as_mut())
            .ok_or("missing condition")?;
        condition.min.x = -3000;
        condition.max.z = 4600;
        if manifest.campaign.version >= 6 {
            let quay = &edition(manifest.campaign.version)?.quay;
            condition.min.z = quay.room.min.z;
            scenario.locations.push(quay.location.clone());
            scenario.people.extend(quay.people.clone());
            scenario.encounters.push(quay.encounter.clone());
            scenario.furniture.push(quay.seal.clone());
            let inventory = scenario
                .inventory
                .as_mut()
                .ok_or("missing district inventory")?;
            inventory.containers.push(quay.cabinet.clone());
            inventory.items.extend(quay.items.clone());
        }
    }
    scenario.spatial = Some(manifest.spatial);
    if manifest.campaign.version >= 4 {
        scenario =
            scenario.with_furniture(include_str!("../../../scenarios/clinic_fixtures.toml"))?;
    }
    scenario.campaign = Some(manifest.campaign);
    let mut world = World::new(scenario, seed)?;
    world.bind_local_player()?;
    Ok(world)
}
