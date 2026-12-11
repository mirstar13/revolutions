extends RefCounted
## Transient timing and contact for a single fictional radial pulse.

enum Phase { IDLE, WARNING, DISCHARGE, RECOVERY, INTERRUPTED }

const DURATION := {
    Phase.IDLE: 2.25,
    Phase.WARNING: 0.85,
    Phase.DISCHARGE: 0.28,
    Phase.RECOVERY: 0.55,
    Phase.INTERRUPTED: 0.45,
}
const NEXT := {
    Phase.IDLE: Phase.WARNING,
    Phase.WARNING: Phase.DISCHARGE,
    Phase.DISCHARGE: Phase.RECOVERY,
    Phase.RECOVERY: Phase.IDLE,
    Phase.INTERRUPTED: Phase.RECOVERY,
}

var phase: int = Phase.IDLE
var elapsed := 0.0
var reach: float
var previous_distance := 0.0
var wave_passed := false

func _init(radius: float) -> void:
    reach = radius

func progress() -> float:
    return clampf(elapsed / float(DURATION[phase]), 0.0, 1.0)

func interrupt() -> bool:
    if phase != Phase.WARNING:
        return false
    phase = Phase.INTERRUPTED
    elapsed = 0.0
    return true

func advance(delta: float, distance: float, grounded: bool) -> bool:
    var before := elapsed
    elapsed += delta
    var contact := false
    if phase == Phase.DISCHARGE and not wave_passed:
        var radius_before := before / float(DURATION[Phase.DISCHARGE]) * reach
        var radius_now := progress() * reach
        # Compare both samples to catch a crossing between physics ticks.
        if previous_distance >= radius_before and distance <= radius_now:
            wave_passed = true
            contact = grounded
    previous_distance = distance
    if elapsed >= float(DURATION[phase]):
        phase = NEXT[phase]
        elapsed = 0.0
        if phase == Phase.DISCHARGE:
            wave_passed = false
    return contact
