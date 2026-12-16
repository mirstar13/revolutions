use sim_core::*;

pub const SLIP: YardPoint = YardPoint { x: 0, z: 750 };
pub const FLOOR: YardPoint = YardPoint { x: 0, z: 120 };
pub const SEAL: YardPoint = YardPoint { x: 0, z: -540 };

pub fn submit(w: &mut World, command: Command) -> Result<Receipt> {
    let c = w.player_controller();
    w.submit(
        c,
        Envelope {
            actor: c.character,
            id: w.next_command_id(),
            command,
        },
    )
}

pub fn contact(action: EncounterAction, at: YardPoint) -> Command {
    Command::Encounter {
        encounter: EncounterId(41),
        action,
        at,
    }
}

pub fn cross(destination: &str, at: YardPoint) -> Command {
    Command::Cross {
        connection: "quay.slip".into(),
        destination: destination.into(),
        at,
    }
}

pub fn start(w: &mut World) -> Result<()> {
    submit(w, cross("salt.house", YardPoint { x: 3300, z: 4250 }))?;
    submit(w, contact(EncounterAction::Begin, SLIP))?;
    Ok(())
}

pub fn resolve(w: &mut World, escape: bool) -> Result<()> {
    use EncounterAction::*;
    start(w)?;
    if escape {
        submit(w, contact(Repelled, FLOOR))?;
        submit(
            w,
            Command::Furniture {
                id: "sluice.seal".into(),
                action: FurnitureAction::Induction {
                    item: ItemId(211),
                    from: FLOOR,
                },
                at: SEAL,
            },
        )?;
        submit(w, contact(Escaped, SEAL))?;
    } else {
        submit(w, contact(Overrun, FLOOR))?;
    }
    Ok(())
}
