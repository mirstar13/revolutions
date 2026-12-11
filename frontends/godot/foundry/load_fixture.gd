extends "res://foundry/physical_prop.gd"
## Replace two authored slats with transient debris. The numbered fixture survives.

signal overloaded(fixture: RigidBody3D, speed: int)
var broken := false
var seats: Array[MeshInstance3D]
var fragments: Array[RigidBody3D]
var damage_shapes: Array[CollisionShape3D]
var fragment_lifetime := 0.0

func configure_fixture(id: StringName, spec: Dictionary, asset: PackedScene) -> void:
    configure(id, spec, asset)
    freeze = true
    for part in get_child(1).find_children("*", "MeshInstance3D", true, false):
        var mesh := part as MeshInstance3D
        var transform_in_body := mesh.transform
        var ancestor := mesh.get_parent() as Node3D
        while ancestor != self:
            transform_in_body = ancestor.transform * transform_in_body
            ancestor = ancestor.get_parent() as Node3D
        var bounds_in_body := transform_in_body * mesh.get_aabb()
        if mesh.name in [&"seat_front", &"seat_middle"]:
            seats.append(mesh)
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
    if not broken and speed >= 3.5:
        overloaded.emit(self, clampi(roundi(speed * 100), 0, 65535))

func set_broken(value: bool, scatter: bool) -> void:
    if value == broken:
        return
    clear_fragments()
    broken = value
    get_child(0).set_deferred("disabled", broken)
    for collider in damage_shapes:
        collider.set_deferred("disabled", not broken)
    for seat in seats:
        seat.visible = not broken
        if broken and scatter:
            _shed(seat)
    fragment_lifetime = 7.0

func clear_fragments() -> void:
    for fragment in fragments:
        if is_instance_valid(fragment):
            fragment.queue_free()
    fragments.clear()

func _shed(seat: MeshInstance3D) -> void:
    var body := RigidBody3D.new()
    var box := seat.get_aabb()
    body.mass = 1.8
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
