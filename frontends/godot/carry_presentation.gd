extends RefCounted
## Keep one mesh per visible item while its anchor changes with custody.

const PhysicalProp = preload("res://foundry/physical_prop.gd")
const CATALOG = preload("res://foundry/props.json")
var case_definition: Dictionary:
    get:
        for definition: Dictionary in CATALOG.get_data().definitions:
            if definition.id == "case":
                return definition
        return {}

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

## Inventory cases share Foundry's rigid-body representation and stable item ID.
## Rust custody selects a fixed storage or held anchor in the Velin frontend.
func place_case(id: int, model: PackedScene, anchor: Node3D, at: Vector3, carried: bool) -> void:
    var item := items.get(id) as PhysicalProp
    if item == null:
        item = PhysicalProp.new()
        item.configure(StringName("item/%d" % id), case_definition, model)
        item.freeze = true
        anchor.add_child(item)
        items[id] = item
    elif item.get_parent() != anchor:
        item.reparent(anchor, false)
    item.collision_layer = 0 if carried else 4
    item.collision_mask = 0 if carried else 1
    item.position = at + Vector3.UP * item.bounds.y * 0.5
