extends RefCounted
## Keep one mesh per visible item while its anchor changes with custody.

var items: Dictionary = {}

func place(id: Variant, model: PackedScene, anchor: Node3D, at: Vector3, display_scale := 1.0) -> void:
    var item := items.get(id) as Node3D
    if item == null:
        item = model.instantiate() as Node3D
        anchor.add_child(item)
        items[id] = item
    elif item.get_parent() != anchor:
        item.reparent(anchor, false)
    item.position = at
    item.scale = Vector3.ONE * display_scale

func keep(visible: Dictionary) -> void:
    for id in items.keys():
        if not visible.has(id):
            var item := items[id] as Node3D
            if is_instance_valid(item):
                item.hide()
                item.queue_free()
            items.erase(id)
