extends RefCounted
## Aggregate actual local activity for the character bound to this frontend.
var run_meters := 0.0
var landing_speed := 0.0
var idle_seconds := 0.0

func reset() -> void:
    run_meters = 0.0
    landing_speed = 0.0
    idle_seconds = 0.0

func sample(pawn: CharacterBody3D, delta: float, condition: Dictionary, report: Callable) -> void:
    if not pawn.is_on_floor():
        landing_speed = maxf(landing_speed, -pawn.velocity.y)
        idle_seconds = 0.0
        return
    if landing_speed >= 7.2:
        report.call("landing", roundi(landing_speed * 100))
    landing_speed = 0.0
    var travel := pawn.get_real_velocity()
    var speed := Vector2(travel.x, travel.z).length()
    if speed < 0.08 and (condition.fatigue > 0 or condition.stress > 0):
        idle_seconds += delta
        if idle_seconds >= 8.0:
            report.call("recover", 8)
            idle_seconds = 0.0
    else:
        idle_seconds = 0.0
    if pawn.crouched or not pawn.condition_allows_sprint or not Input.is_action_pressed(&"yard_run") or pawn.carried_load_kg > 4.0 or pawn.carrying_parcel or pawn.carrying_cartridge:
        return
    run_meters += minf(speed * delta, 0.25)
    if run_meters >= 12.0:
        report.call("sprint", roundi(run_meters * 100))
        run_meters = 0.0
