extends StaticBody3D
## Collision-tested hinge. An obstructed swing stops and can be retried.

signal moved(at: Vector3, profile: StringName, strength: float)

var instance_id: StringName
var definition: Dictionary
var shape := BoxShape3D.new()
var leaf := CollisionShape3D.new()
var target_angle := 0.0

func configure(id: StringName, spec: Dictionary, asset: PackedScene) -> void:
    instance_id = id
    definition = spec
    shape.size = Vector3(spec.bounds[0], spec.bounds[1], spec.bounds[2])
    leaf.shape = shape
    leaf.position = Vector3(shape.size.x * 0.5, shape.size.y * 0.5, 0)
    add_child(leaf)
    set_meta(&"surface", StringName(spec.material))
    var visual := asset.instantiate() as Node3D
    add_child(visual)
    visual.position.x = leaf.position.x

func use() -> void:
    target_angle = PI * 0.50 if is_zero_approx(target_angle) else 0.0

func _physics_process(delta: float) -> void:
    if is_equal_approx(rotation.y, target_angle):
        return
    var angle := move_toward(rotation.y, target_angle, delta * 1.95)
    var hinge := Transform3D(Basis(Vector3.UP, angle), global_position)
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.transform = hinge * leaf.transform
    query.collision_mask = 6
    if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
        return
    rotation.y = angle
    if is_equal_approx(angle, target_angle):
        moved.emit(leaf.global_position, StringName(definition.audio), 0.38)
