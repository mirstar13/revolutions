extends Node3D
## Reusable manipulator and single-slot storage for active physical scenes.

const Prop = preload("res://foundry/physical_prop.gd")
const Door = preload("res://foundry/physical_door.gd")
const ContactAudio = preload("res://foundry/contact_audio.gd")
const REACH := 2.85
const MAX_LOAD := 18.0
const MAX_SPAWNS := 18

var definitions: Dictionary
var props: Dictionary[StringName, Prop]
var doors: Dictionary[StringName, Door]
var pawn: CharacterBody3D
var audio := ContactAudio.new()
var held: Prop
var stored: Prop
var tagged: Prop
var storage_at: Vector3
var hold_distance := 1.52
var relative_yaw := 0.0
var next_spawn := 1

func build(actor: CharacterBody3D, catalog: Dictionary, assets: Dictionary, slot: Vector3) -> bool:
    pawn = actor
    storage_at = slot
    add_child(audio)
    if catalog.get("version") != 1:
        return false
    for spec: Dictionary in catalog.get("definitions", []):
        var id := StringName(spec.get("id", ""))
        if not _valid_definition(spec, assets) or definitions.has(id):
            return false
        definitions[id] = spec
    for placement: Dictionary in catalog.get("instances", []):
        var id := StringName(placement.get("id", ""))
        var key := StringName(placement.get("definition", ""))
        if id == &"" or props.has(id) or doors.has(id) or not definitions.has(key):
            return false
        var spec: Dictionary = definitions[key]
        var coordinates: Array = placement.get("at", [0.0, 0.0, 0.0])
        if coordinates.size() != 3:
            return false
        var at := Vector3(coordinates[0], coordinates[1], coordinates[2])
        if spec.capabilities.has("hinge"):
            var door := Door.new()
            door.configure(id, spec, assets[spec.mesh])
            add_child(door)
            door.global_position = at
            door.moved.connect(audio.play_contact)
            doors[id] = door
        else:
            var prop := _create_prop(id, spec, assets[spec.mesh], at, placement.get("yaw_degrees", 0))
            if prop.capability("tagged"):
                if is_instance_valid(tagged):
                    return false
                tagged = prop
                tagged.freeze = true
    return true

func _valid_definition(spec: Dictionary, assets: Dictionary) -> bool:
    var bounds: Array = spec.get("bounds", [])
    var capabilities: Array = spec.get("capabilities", [])
    var capacity: float = spec.get("mass_kg", 0)
    return not str(spec.get("id", "")).is_empty() and not str(spec.get("name", "")).is_empty() \
        and bounds.size() == 3 and bounds.all(func(axis: Variant) -> bool: return axis is float and axis > 0.05 and axis < 4.0) \
        and capacity > 0 and capacity <= 150 and spec.get("condition", -1) >= 0 and spec.get("condition", 101) <= 100 \
        and ContactAudio.STREAMS.has(StringName(spec.get("audio", ""))) and ContactAudio.STREAMS.has(StringName(spec.get("material", ""))) \
        and not capabilities.is_empty() and capabilities.all(func(capability: String) -> bool: return capability in ["grab", "store", "tagged", "hinge"]) \
        and assets.has(spec.get("mesh")) and (not capabilities.has("tagged") or spec.get("item_id", 0) > 0)

func _create_prop(id: StringName, spec: Dictionary, asset: PackedScene, floor_at: Vector3, yaw_degrees: float) -> Prop:
    var prop := Prop.new()
    prop.configure(id, spec, asset)
    add_child(prop)
    prop.global_position = floor_at + Vector3.UP * (prop.bounds.y * 0.5 + 0.012)
    prop.rotation_degrees.y = yaw_degrees
    prop.impact.connect(audio.play_contact)
    props[id] = prop
    return prop

func spawn(definition: StringName, assets: Dictionary) -> bool:
    if next_spawn > MAX_SPAWNS or not definitions.has(definition):
        return false
    var spec: Dictionary = definitions[definition]
    if not spec.capabilities.has("grab"):
        return false
    var bounds := Vector3(spec.bounds[0], spec.bounds[1], spec.bounds[2])
    var shape := BoxShape3D.new()
    shape.size = bounds + Vector3.ONE * 0.10
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.collision_mask = 7
    for side in [0.0, 1.15, -1.15]:
        var at: Vector3 = pawn.global_position - pawn.global_basis.z * 1.9 + pawn.global_basis.x * side + Vector3.UP * 0.18
        query.transform.origin = at + Vector3.UP * (bounds.y * 0.5)
        if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
            _create_prop(StringName("spawn/%d" % next_spawn), spec, assets[spec.mesh], at, 0.0)
            next_spawn += 1
            return true
    return false

func target() -> CollisionObject3D:
    var camera := get_viewport().get_camera_3d()
    if camera == null:
        return null
    var origin := camera.global_position
    var ray := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * (REACH + 3.6))
    ray.exclude = [pawn.get_rid()]
    ray.collision_mask = 5
    var space := get_world_3d().direct_space_state
    var hit := space.intersect_ray(ray)
    if hit.is_empty():
        return null
    var object: CollisionObject3D = hit.collider
    var eye_at: Vector3 = pawn.eyes.global_position
    if eye_at.distance_to(hit.position) > REACH:
        return null
    var contact := PhysicsRayQueryParameters3D.create(eye_at, hit.position - hit.normal * 0.03)
    contact.exclude = [pawn.get_rid()]
    contact.collision_mask = 5
    var direct := space.intersect_ray(contact)
    return object if direct.get("collider") == object else null

func near(at: Vector3, radius: float) -> bool:
    var delta := at - pawn.global_position
    if Vector2(delta.x, delta.z).length() > radius or absf(delta.y) > 1.7:
        return false
    var ray := PhysicsRayQueryParameters3D.create(pawn.eyes.global_position, at)
    ray.exclude = [pawn.get_rid()]
    ray.collision_mask = 1
    return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func grab(object: CollisionObject3D) -> bool:
    if held != null or object is not Prop:
        return false
    var prop := object as Prop
    if prop == tagged or prop == stored or not prop.capability("grab") or prop.mass > MAX_LOAD:
        return false
    _hold(prop)
    return true

func _hold(prop: Prop) -> void:
    held = prop
    pawn.contacts.grip = prop
    pawn.contacts.grip_size = prop.bounds
    hold_distance = clampf(0.64 + maxf(prop.bounds.x, prop.bounds.z) * 0.45, 0.94, 1.44)
    relative_yaw = wrapf(prop.rotation.y - pawn.rotation.y, -PI, PI)
    prop.freeze = false
    prop.sleeping = false
    prop.add_collision_exception_with(pawn)
    pawn.carried_load_kg = prop.mass
    audio.play_contact(prop.global_position, StringName(prop.definition.audio), 0.28)

func _release() -> void:
    held.remove_collision_exception_with(pawn)
    held = null
    pawn.contacts.grip = null
    pawn.carried_load_kg = 0

func release() -> bool:
    if held == null or held == tagged:
        return false
    _release()
    return true

func rotate_load(direction: float) -> void:
    relative_yaw = wrapf(relative_yaw + direction * PI / 9.0, -PI, PI)

func adjust_reach(change: float) -> void:
    if held != null:
        var minimum := 0.48 + maxf(held.bounds.x, held.bounds.z) * 0.45
        hold_distance = clampf(hold_distance + change, minimum, 2.18)

func _physics_process(_delta: float) -> void:
    if not is_instance_valid(held):
        return
    var eye: Camera3D = pawn.eyes
    var lift := maxf(0.41, held.bounds.y * 0.5 + 0.14)
    var goal := Vector3(pawn.global_position.x, eye.global_position.y, pawn.global_position.z) - pawn.global_basis.z * hold_distance
    goal.y -= lift + eye.global_basis.z.y * hold_distance * 0.72
    goal.y = maxf(goal.y, pawn.global_position.y + held.bounds.y * 0.5 + 0.07)
    var gap := goal - held.global_position
    if gap.length() > 5.0 and held != tagged:
        _release()
        return
    var correction := gap * 50.0 - held.linear_velocity * 11.0
    held.apply_central_force(correction.limit_length(38.0) * held.mass)
    held.apply_central_force(Vector3.UP * held.mass * 9.8)
    var heading := Quaternion(Vector3.UP, pawn.rotation.y + relative_yaw)
    var error := (heading * held.global_basis.get_rotation_quaternion().inverse()).normalized()
    if error.w < 0:
        error = -error
    var axis_error := Vector3(error.x, error.y, error.z)
    held.apply_torque((axis_error * 14.0 - held.angular_velocity * 1.5).limit_length(12.0) * held.mass)

func storage_hint() -> String:
    if not near(storage_at, 1.5):
        return ""
    if stored != null:
        return "E  Retrieve " + stored.definition.name if held == null else "Storage occupied"
    if held != null and held.capability("store"):
        return "E  Store " + held.definition.name
    return ""

func use_storage() -> bool:
    if not near(storage_at, 1.5):
        return false
    if stored != null and held == null:
        var prop := stored
        stored = null
        _hold(prop)
        return true
    if stored != null or held == null or not held.capability("store"):
        return false
    var prop := held
    var slot := storage_at + Vector3.UP * prop.bounds.y * 0.5
    var shape := BoxShape3D.new()
    shape.size = prop.bounds
    var check_slot := PhysicsShapeQueryParameters3D.new()
    check_slot.shape = shape
    check_slot.transform = Transform3D(Basis.IDENTITY, slot)
    check_slot.exclude = [prop.get_rid()]
    check_slot.collision_mask = 6
    if not get_world_3d().direct_space_state.intersect_shape(check_slot, 1).is_empty():
        return false
    _release()
    stored = prop
    park(stored, slot)
    return true

func sync_tagged(inventory: Dictionary) -> void:
    if tagged == null:
        return
    var carried: Variant = inventory.carried
    if carried != null and int(carried.id) == int(tagged.definition.item_id):
        if held != null and held != tagged:
            _release()
        if held != tagged:
            if tagged.global_position.distance_to(pawn.global_position) > REACH:
                tagged.global_position = pawn.eyes.global_position - pawn.global_basis.z * 1.2 - Vector3.UP * 0.6
            _hold(tagged)
        return
    if held == tagged:
        _release()
    for container: Dictionary in inventory.containers:
        if container.items.any(func(item: Dictionary) -> bool: return int(item.id) == int(tagged.definition.item_id)):
            var at: Dictionary = container.at
            park(tagged, Vector3(at.x * 0.01, 0.21 + tagged.bounds.y * 0.5, at.z * 0.01))
            return

static func park(prop: Prop, at: Vector3) -> void:
    prop.freeze = true
    prop.linear_velocity = Vector3.ZERO
    prop.angular_velocity = Vector3.ZERO
    prop.global_transform = Transform3D(Basis.IDENTITY, at)
