extends Node3D
## Cosmetic signal game equipment. Rust and the incident controller own the outcome.
const Figure := preload("res://district_figure.gd")
const Hoop := preload("res://assets/foundry/induction_hoop.glb")
const Prism := preload("res://assets/foundry/prism_paddle.glb")
const Badge := preload("res://assets/foundry/receiver_rosette.glb")
const Sent := preload("res://assets/foundry/signal_sent.wav")
const Returned := preload("res://assets/foundry/shield_return.wav")

var wearer: Figure
var hand: BoneAttachment3D
var pattern: StringName = &"Halo"
var cell_label: Label3D
var cell_current := 0
var cell_capacity := 0
var halo_mesh: TorusMesh
var prism_mesh := PrismMesh.new()
var receiver: BoneAttachment3D
var reduced_effects := false
var ring := MeshInstance3D.new()
var caption := Label3D.new()
var tone := AudioStreamPlayer3D.new()
var cue: Tween

func _ready() -> void:
    var geometry := TorusMesh.new()
    geometry.inner_radius = 0.115
    geometry.outer_radius = 0.145
    geometry.rings = 16
    geometry.ring_segments = 5
    halo_mesh = geometry
    prism_mesh.size = Vector3(0.19, 0.17, 0.07)
    ring.mesh = prism_mesh if pattern == &"Prism" else halo_mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#d7c999")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ring.material_override = material
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ring)
    ring.hide()
    caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    caption.pixel_size = 0.0016
    caption.font_size = 38
    caption.outline_size = 7
    add_child(caption)
    caption.hide()
    tone.volume_db = -13.0
    tone.unit_size = 2.0
    tone.max_distance = 15.0
    add_child(tone)

func _figure(actor: Node3D) -> Figure:
    if actor is Figure:
        return actor
    for node in actor.find_children("*", "Node3D", true, false):
        if node is Figure:
            return node
    return null

func _attach(figure: Figure, bone: String, model: PackedScene) -> BoneAttachment3D:
    var attachment := BoneAttachment3D.new()
    figure.skeleton.add_child(attachment)
    attachment.bone_name = bone
    attachment.add_child(model.instantiate())
    return attachment

func equip(actor: Node3D) -> void:
    var next := _figure(actor)
    if is_instance_valid(hand) and wearer == next:
        return
    unequip()
    if next == null:
        return
    wearer = next
    wearer.signal_equipped = true
    _mount_hand()

func _mount_hand() -> void:
    hand = _attach(wearer, "Forearm.R", Prism if pattern == &"Prism" else Hoop)
    var model := hand.get_child(0) as Node3D
    model.position = Vector3(0, 0.217, 0)
    model.rotation.x = PI * 0.50
    cell_label = Label3D.new()
    cell_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    cell_label.pixel_size = 0.00042
    cell_label.font_size = 38
    cell_label.outline_size = 9
    cell_label.position = Vector3(0.06, 0.028, 0.0)
    model.add_child(cell_label)
    cell_status(cell_current, cell_capacity)

func set_pattern(value: StringName) -> void:
    if value == pattern or value not in [&"Halo", &"Prism"]:
        return
    pattern = value
    if is_node_ready():
        ring.mesh = prism_mesh if pattern == &"Prism" else halo_mesh
    if is_instance_valid(hand) and is_instance_valid(wearer):
        hand.queue_free()
        _mount_hand()

func cycling_pose(fraction: float) -> void:
    if is_instance_valid(hand):
        var model := hand.get_child(0) as Node3D
        model.rotation.x = PI * 0.5 - sin(fraction * PI) * 0.65
        model.rotation.z = sin(fraction * PI) * 0.32

func cell_status(current: int, maximum: int) -> void:
    cell_capacity = maxi(maximum, 0)
    cell_current = clampi(current, 0, cell_capacity)
    if is_instance_valid(cell_label):
        cell_label.visible = cell_capacity > 0
        cell_label.text = "%d/%d" % [cell_current, cell_capacity]


func unequip() -> void:
    if is_instance_valid(wearer):
        wearer.signal_equipped = false
        wearer.signal_sweep = 0.0
    if is_instance_valid(hand):
        hand.queue_free()
    wearer = null
    hand = null
    cell_label = null

func mount_receiver(actor: Node3D) -> void:
    var figure := _figure(actor)
    if figure == null:
        return
    if is_instance_valid(receiver):
        if receiver.get_parent() == figure.skeleton:
            return
        receiver.queue_free()
    receiver = _attach(figure, "Chest", Badge)
    var model := receiver.get_child(0) as Node3D
    model.position = Vector3(-0.09, 0.24, -0.144)
    model.rotation.x = PI * 0.5

func set_reduced_effects(enabled: bool) -> void:
    reduced_effects = enabled
    if enabled:
        ring.hide()

func pulse(origin: Vector3, endpoint: Vector3, shielded := false) -> void:
    if is_instance_valid(wearer):
        wearer.animate_signal()
    if cue != null:
        cue.kill()
    ring.hide()
    caption.text = "Returned" if shielded else "Signal sent"
    caption.global_position = endpoint + Vector3.UP * 0.25
    caption.show()
    tone.global_position = endpoint
    tone.stream = Returned if shielded else Sent
    tone.pitch_scale = 1.18 if pattern == &"Prism" else 1.0
    if AudioServer.get_driver_name() != "Dummy" and DisplayServer.get_name() != "headless":
        tone.play()
    cue = create_tween()
    if not reduced_effects and origin.distance_squared_to(endpoint) > 0.001:
        ring.global_position = origin
        var axis := origin.direction_to(endpoint)
        ring.global_basis = Basis(Quaternion(Vector3.UP, axis))
        ring.show()
        cue.tween_property(ring, "global_position", endpoint, 0.17)
        cue.tween_callback(ring.hide)
    cue.tween_interval(0.65)
    cue.tween_callback(caption.hide)

func _exit_tree() -> void:
    tone.stop()
    tone.stream = null
    unequip()
    if is_instance_valid(receiver):
        receiver.queue_free()
