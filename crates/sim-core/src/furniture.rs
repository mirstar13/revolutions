//! Significant fixture damage survives replay. Individual fragments live in the active frontend.
use crate::*;

#[derive(Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FurnitureFixture {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub space: Option<String>,
    pub id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub profile: Option<FixtureProfile>,
    pub location: LocationId,
    pub at: YardPoint,
    pub contact: StationContact,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FixtureProfile {
    pub material: FixtureMaterial,
    pub impact_cm_s: u16,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub enum FixtureMaterial {
    WoodSlats,
    SteelRail,
}

impl FurnitureFixture {
    pub fn profile(&self) -> FixtureProfile {
        self.profile.unwrap_or(FixtureProfile {
            material: FixtureMaterial::WoodSlats,
            impact_cm_s: 350,
        })
    }
}

#[derive(Clone, Debug, Serialize)]
pub struct FixtureView {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub space: Option<String>,
    pub id: String,
    pub at: YardPoint,
    pub radius_cm: u16,
    pub profile: FixtureProfile,
    pub broken: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Fixtures {
    furniture: Vec<FurnitureFixture>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub enum FurnitureAction {
    LoadTest,
    Induction { item: ItemId, from: YardPoint },
    Impact { speed_cm_s: u16 },
    Rebuild,
}

impl FurnitureAction {
    fn broken(self, threshold: u16) -> Result<bool> {
        match self {
            Self::Rebuild => Ok(false),
            Self::LoadTest | Self::Induction { .. } => Ok(true),
            Self::Impact { speed_cm_s } if (threshold..=5000).contains(&speed_cm_s) => Ok(true),
            Self::Impact { .. } => Err("impact outside fixture damage range".into()),
        }
    }
}

impl Scenario {
    pub fn with_furniture(mut self, text: &str) -> Result<Self> {
        let fixtures: Fixtures =
            toml::from_str(text).map_err(|e| format!("fixture layout: {e}"))?;
        self.furniture.extend(fixtures.furniture);
        self.validate_furniture()?;
        Ok(self)
    }

    pub(crate) fn validate_furniture(&self) -> Result<()> {
        let mut ids = std::collections::BTreeSet::new();
        for f in &self.furniture {
            if f.id.is_empty()
                || f.space.as_ref().is_some_and(|room| {
                    self.spatial.as_ref().is_none_or(|layout| {
                        layout.site(room) != Some(f.location)
                            || layout.exterior.as_ref() == Some(room)
                            || !layout.contains(room, f.at)
                    })
                })
                || f.id.len() > 80
                || !ids.insert(&f.id)
                || !(50..=5000).contains(&f.profile().impact_cm_s)
                || !f.contact.valid()
                || !self.locations.iter().any(|l| l.id == f.location)
            {
                return Err("invalid furniture fixture".into());
            }
        }
        Ok(())
    }
}

impl World {
    pub fn furniture_at(
        &self,
        location: LocationId,
    ) -> impl Iterator<Item = (&FurnitureFixture, bool)> {
        self.scenario
            .furniture
            .iter()
            .filter(move |f| f.location == location)
            .map(|f| (f, self.broken_furniture.contains(&f.id)))
    }

    pub(crate) fn change_furniture(
        &mut self,
        location: LocationId,
        id: &str,
        action: FurnitureAction,
        at: YardPoint,
    ) -> Result<()> {
        let f = self
            .scenario
            .furniture
            .iter()
            .find(|f| f.id == id && f.location == location)
            .ok_or("unknown fixture at this site")?;
        at.require_contact(f.at, f.contact.radius())?;
        if action.broken(f.profile().impact_cm_s)? == self.broken_furniture.contains(id) {
            return Err("fixture already in requested condition".into());
        }
        if action == FurnitureAction::Rebuild {
            self.broken_furniture.remove(id);
        } else {
            self.broken_furniture.insert(id.to_owned());
        }
        Ok(())
    }

    pub(crate) fn verify_furniture(&self) -> Result<()> {
        let mut expected = std::collections::BTreeSet::new();
        let mut events = self
            .events
            .iter()
            .filter(|e| matches!(e.kind, EventKind::FurnitureChanged { .. }));
        for input in &self.accepted {
            let Command::Furniture { ref id, action, at } = input.envelope.command else {
                continue;
            };
            let f = self
                .scenario
                .furniture
                .iter()
                .find(|f| &f.id == id)
                .ok_or("unknown journaled fixture")?;
            at.require_contact(f.at, f.contact.radius())?;
            if !match action.broken(f.profile().impact_cm_s)? {
                true => expected.insert(id.clone()),
                false => expected.remove(id),
            } || events.next().is_none_or(|e| {
                e.kind
                    != (EventKind::FurnitureChanged {
                        id: id.clone(),
                        action,
                    })
                    || e.location != f.location
                    || e.tick != input.tick
                    || e.participants != [input.envelope.actor]
                    || e.audience != self.fixture_audience(id, input.envelope.actor)
            }) {
                return Err("invalid furniture history".into());
            }
        }
        if events.next().is_some() || expected != self.broken_furniture {
            return Err("fixture condition disagrees with history".into());
        }
        Ok(())
    }
}
