extends RigidBody3D
## One rigid body per physical instance, including through pickup and storage.

signal impact(at: Vector3, profile: StringName, strength: float)

var instance_id: StringName
var definition: Dictionary
var bounds: Vector3
var last_velocity := Vector3.ZERO
var contact_cooldown := 0.0

func configure(id: StringName, spec: Dictionary, asset: PackedScene) -> void:
    instance_id = id
    definition = spec
    bounds = Vector3(spec.bounds[0], spec.bounds[1], spec.bounds[2])
    mass = spec.mass_kg
    collision_layer = 4
    collision_mask = 7
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 4
    linear_damp = 0.26
    angular_damp = 0.45
    var surface := PhysicsMaterial.new()
    surface.friction = 0.83 if spec.material == "wood" else 0.58
    surface.bounce = 0.08
    physics_material_override = surface
    set_meta(&"surface", StringName(spec.material))

    var shape := BoxShape3D.new()
    shape.size = bounds
    var collision := CollisionShape3D.new()
    collision.shape = shape
    add_child(collision)
    var visual := asset.instantiate() as Node3D
    add_child(visual)
    visual.position.y = -bounds.y * 0.5
    body_entered.connect(_contact)

func _physics_process(delta: float) -> void:
    last_velocity = linear_velocity
    contact_cooldown = maxf(0.0, contact_cooldown - delta)

func _contact(other: Node) -> void:
    var other_velocity := Vector3.ZERO
    if other is RigidBody3D:
        other_velocity = other.linear_velocity
    var speed := (last_velocity - other_velocity).length()
    if other.has_method(&"receive_impact"):
        other.receive_impact(speed)
    if contact_cooldown == 0.0 and speed > 0.65:
        contact_cooldown = 0.13
        impact.emit(global_position, StringName(definition.audio), clampf(speed / 5.0, 0.20, 1.0))

func capability(name: String) -> bool:
    return definition.capabilities.has(name) and int(definition.condition) > 0
