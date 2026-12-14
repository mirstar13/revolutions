extends Node3D
## Short enamel housing, offset fork and a ceramic charge wheel.
func part(size:Vector3, at:Vector3, tint:Color) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.roughness = 0.72
    mesh.material = m
    var n := MeshInstance3D.new()
    n.mesh = mesh
    add_child(n)
    n.position = at
    return n

func _ready() -> void:
    var steel := Color("#343d3a")
    var enamel := Color("#886046")
    part(Vector3(0.095,0.12,0.28),Vector3.ZERO,enamel)
    part(Vector3(0.072,0.135,0.08),Vector3(0,-0.10,0.052),steel).rotation.x = -0.22
    part(Vector3(0.075,0.074,0.18),Vector3(0,-0.02,0.17),steel)
    for x in [-0.037,0.037]:
        part(Vector3(0.029,0.055,0.24),Vector3(x,0.01,-0.22),steel)
    for z in [-0.17,-0.21,-0.25]:
        part(Vector3(0.103,0.043,0.019),Vector3(0,0.007,z),Color("#ccb787"))
    part(Vector3(0.015,0.033,0.024),Vector3(0,0.077,-0.09),Color("#d2b778"))
    var wheel := CylinderMesh.new()
    wheel.top_radius = 0.064
    wheel.bottom_radius = 0.064
    wheel.height = 0.108
    wheel.radial_segments = 10
    var n := MeshInstance3D.new()
    n.mesh = wheel
    n.material_override = part(Vector3(0.012,0.075,0.08),Vector3(0.063,0,0),steel).mesh.material
    add_child(n)
    n.rotation.z = PI/2
    var rim := TorusMesh.new()
    rim.inner_radius = 0.038
    rim.outer_radius = 0.052
    rim.rings = 12
    rim.ring_segments = 4
    var rim_node := MeshInstance3D.new()
    rim_node.mesh = rim
    add_child(rim_node)
    rim_node.position = Vector3(-0.057,0,0)
    rim_node.rotation.z = PI/2
    for z in [0.01,0.047,0.084]:
        part(Vector3(0.101,0.018,0.012),Vector3(0,0.045,z),steel)
    for x in [-0.025,0.025]:
        part(Vector3(0.009,0.025,0.013),Vector3(x,0.069,0.11),steel)
