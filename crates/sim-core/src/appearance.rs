//! Immutable wardrobe projection. Velin 3 permanently selects recipe 1.
//! Only the seed and original scenario inputs are needed in the journal.
use crate::{PersonId, World};
use serde::Serialize;
use sha2::{Digest, Sha256};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub struct Appearance {
    pub version: u8,
    pub body: &'static str,
    pub height_cm: u8,
    pub head: &'static str,
    pub face: &'static str,
    pub hair: &'static str,
    pub upper: &'static str,
    pub lower: &'static str,
    pub footwear: &'static str,
    pub outer: &'static str,
    pub accessory: &'static str,
    pub dye: &'static str,
}

impl World {
    pub fn appearance(&self, id: PersonId) -> Option<Appearance> {
        let campaign = self.campaign()?;
        match (campaign.id.as_str(), campaign.version) {
            ("velin", 3..=8) => self.velin_appearance_v1(id),
            _ => None,
        }
    }

    fn velin_appearance_v1(&self, id: PersonId) -> Option<Appearance> {
        let person = self.scenario.people.iter().find(|p| p.id == id)?;
        let bytes = Sha256::new()
            .chain_update(b"velin/3/appearance/1")
            .chain_update(self.seed.to_le_bytes())
            .chain_update(id.0.to_le_bytes())
            .finalize();
        let pick =
            |i: usize, choices: &[&'static str]| choices[usize::from(bytes[i]) % choices.len()];
        let clinic = person.employment == Some(self.scenario.clinic);
        let industrial = person.employment == Some(self.scenario.factory);
        let (body, height_cm, head, face, hair, outer, dye) = match id.0 {
            1 => ("Willow", 175, "Heart", "freckle", "Bob", "Dock", "oxide"),
            102 if self.campaign()?.version >= 6 => {
                ("Frame", 184, "Lean", "sable", "Crop", "Dock", "indigo")
            }
            103 if self.campaign()?.version >= 6 => {
                ("Pear", 169, "Round", "umber", "Knot", "Bib", "saffron")
            }
            7 => ("Pear", 165, "Round", "umber", "Knot", "Smock", "chalk"),
            4 => ("Heavy", 181, "Square", "frost", "Short", "Bib", "saffron"),
            _ => {
                let (body, head, face, hair) = match id.0 {
                    3 | 5 | 10 | 12 => (
                        "Pear",
                        "Round",
                        pick(0, &["umber", "freckle"]),
                        pick(1, &["Bob", "Knot", "Crop"]),
                    ),
                    2 | 6 | 8 | 11 => (
                        "Frame",
                        "Square",
                        pick(0, &["sable", "stubble"]),
                        pick(1, &["Short", "Crop"]),
                    ),
                    _ => match bytes[2] % 4 {
                        0 => ("Pear", "Round", "freckle", "Knot"),
                        1 => ("Willow", "Heart", "umber", "Bob"),
                        2 => (
                            pick(7, &["Heavy", "Frame"]),
                            pick(8, &["Lean", "Square"]),
                            pick(6, &["frost", "sable", "stubble", "stubble"]),
                            pick(8, &["Crop", "Short"]),
                        ),
                        _ => (
                            "Frame",
                            "Lean",
                            pick(0, &["stubble", "sable"]),
                            pick(1, &["Crop", "Short"]),
                        ),
                    },
                };
                let (outer, dye) = if clinic {
                    (
                        pick(3, &["Smock", "None"]),
                        pick(4, &["chalk", "sea", "sage"]),
                    )
                } else if industrial {
                    (
                        pick(3, &["Bib", "Dock"]),
                        pick(4, &["saffron", "indigo", "oxide"]),
                    )
                } else {
                    (
                        pick(3, &["None", "Dock"]),
                        pick(4, &["sage", "wine", "indigo", "sea"]),
                    )
                };
                (body, 162 + bytes[5] % 24, head, face, hair, outer, dye)
            }
        };
        Some(Appearance {
            version: 1,
            body,
            height_cm,
            head,
            face,
            hair,
            upper: "RibKnit",
            lower: if outer == "Bib" { "Canvas" } else { "Denim" },
            footwear: if industrial { "Work" } else { "Lace" },
            outer,
            accessory: if outer == "Smock" { "Badge" } else { "Waist" },
            dye,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::campaign;
    #[test]
    fn frozen_wardrobe() {
        let world = campaign::velin(42).unwrap();
        let restored = World::from_snapshot(&world.canonical_bytes().unwrap()).unwrap();
        let other = campaign::velin(3).unwrap();
        let looks = |w: &World| {
            (1..=100)
                .map(|id| w.appearance(PersonId(id)).unwrap())
                .collect::<Vec<_>>()
        };
        let all = looks(&world);
        assert_eq!(all, looks(&restored));
        assert_ne!(all, looks(&other));
        for id in [1, 4, 7] {
            assert_eq!(
                world.appearance(PersonId(id)),
                other.appearance(PersonId(id))
            );
        }
        assert!(world.appearance(PersonId(101)).is_none());
        assert_eq!(
            format!("{:x}", Sha256::digest(serde_json::to_vec(&all).unwrap())),
            "a0b369c08d6a7dbe536cb8c6599a5cc0702e9052e9dea47dfee5788f5bf5f9e5"
        );
    }
}
