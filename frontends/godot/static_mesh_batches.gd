extends RefCounted

static func build(parent:Node3D) -> void:
    # Keep batches local so the render frustum can still cull rooms and annexes.
    var batches: Dictionary
    var members: Dictionary
    for node in parent.find_children("*", "MeshInstance3D", true, false):
        var source := node as MeshInstance3D
        var transform_at := parent.global_transform.affine_inverse() * source.global_transform
        var at := transform_at.origin
        var bay := Vector2i(floori((at.x + 8.5) / 17.0), floori((at.z - 1.5) / 15.0))
        for surface in source.mesh.get_surface_count():
            var material := source.get_active_material(surface)
            var key := [bay, material]
            if not batches.has(key):
                var builder := SurfaceTool.new()
                builder.begin(Mesh.PRIMITIVE_TRIANGLES)
                builder.set_material(material)
                batches[key] = builder
            var builder: SurfaceTool = batches[key]
            builder.append_from(source.mesh, surface, transform_at)
        members[source] = true
    for builder: SurfaceTool in batches.values():
        var batch := MeshInstance3D.new()
        batch.mesh = builder.commit()
        parent.add_child(batch)
    for source: MeshInstance3D in members:
        source.mesh = null
