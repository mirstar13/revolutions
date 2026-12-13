extends "res://foundry/physical_prop.gd"
## Replace detachable mesh parts with transient debris on a stable fixture body.

const PROFILES = preload("res://foundry/fixture_profiles.json")
const ASSETS := {
    "WoodSlats": preload("res://assets/industrial/models/courtyard_bench.glb"),
    "SteelRail": preload("res://assets/industrial/models/guard_rail.glb"),
}
var threshold := 3.5

signal overloaded(fixture: RigidBody3D, speed: int)
var broken := false
var detachable: Array[MeshInstance3D]
var fragments: Array[RigidBody3D]
var damage_shapes: Array[CollisionShape3D]
var fragment_lifetime := 0.0

func configure_fixture(data: Dictionary) -> void:
    var profile: Dictionary = data.profile
    var spec: Dictionary = PROFILES.data[profile.material]
    threshold = profile.impact_cm_s * 0.01
    configure(StringName(data.id), spec, ASSETS[profile.material])
    freeze = true
    for part in get_child(1).find_children("*", "MeshInstance3D", true, false):
        var mesh := part as MeshInstance3D
        var transform_in_body := mesh.transform
        var ancestor := mesh.get_parent() as Node3D
        while ancestor != self:
            transform_in_body = ancestor.transform * transform_in_body
            ancestor = ancestor.get_parent() as Node3D
        var bounds_in_body := transform_in_body * mesh.get_aabb()
        if spec.detachable.any(func(pattern: String) -> bool: return String(mesh.name).match(pattern)):
            detachable.append(mesh)
        else:
            var shape := BoxShape3D.new()
            shape.size = bounds_in_body.size
            var collision := CollisionShape3D.new()
            collision.shape = shape
            collision.position = bounds_in_body.get_center()
            collision.disabled = true
            add_child(collision)
            damage_shapes.append(collision)

func receive_impact(speed: float) -> void:
    if not broken and speed >= threshold:
        overloaded.emit(self, clampi(roundi(speed * 100), 0, 65535))

func set_broken(value: bool, scatter: bool) -> void:
    if value == broken:
        return
    clear_fragments()
    broken = value
    get_child(0).set_deferred("disabled", broken)
    for collider in damage_shapes:
        collider.set_deferred("disabled", not broken)
    for seat in detachable:
        seat.visible = not broken
        if broken and scatter:
            _shed(seat)
    fragment_lifetime = definition.decay_seconds

func clear_fragments() -> void:
    for fragment in fragments:
        if is_instance_valid(fragment):
            fragment.queue_free()
    fragments.clear()

func _shed(seat: MeshInstance3D) -> void:
    var body := RigidBody3D.new()
    var box := seat.get_aabb()
    body.mass = definition.fragment_kg
    var surface := PhysicsMaterial.new()
    surface.friction = definition.fragment_friction
    surface.bounce = definition.fragment_bounce
    body.physics_material_override = surface
    body.contact_monitor = true
    body.max_contacts_reported = 1
    body.body_entered.connect(func(_other: Node):
        if body.linear_velocity.length() > 0.6:
            impact.emit(body.global_position, StringName(definition.audio), 0.38)
    , CONNECT_ONE_SHOT)
    body.collision_layer = 0
    body.collision_mask = 1
    var shape := BoxShape3D.new()
    shape.size = box.size
    var collider := CollisionShape3D.new()
    collider.shape = shape
    body.add_child(collider)
    var visual := MeshInstance3D.new()
    visual.mesh = seat.mesh
    visual.position = -box.get_center()
    body.add_child(visual)
    get_parent().add_child(body)
    body.global_transform = seat.global_transform.translated_local(box.get_center())
    var direction := 1.0 if fragments.is_empty() else -1.0
    body.apply_central_impulse(Vector3(0.35 * direction, 0.85, 1.25 * direction))
    body.apply_torque_impulse(Vector3(0.06, 0.03, 0.35 * direction))
    fragments.append(body)

func _physics_process(delta: float) -> void:
    super(delta)
    if not fragments.is_empty():
        fragment_lifetime -= delta
        if fragment_lifetime <= 0.0:
            clear_fragments()
