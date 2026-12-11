extends Node3D
## Draws the containers and known items from the actor's Rust inventory view.

const Locker := preload("res://assets/industrial/models/steel_locker.glb")
const Case := preload("res://assets/industrial/models/repair_tool_case.glb")

var model: Dictionary
var layout: Array
var cabinets: Dictionary[int, Node3D]
var signs: Dictionary[int, Label3D]
var cases: Dictionary[int, Node3D]

func build(yard: Node3D, view: Dictionary) -> void:
    layout = _plan(view)
    for container in view.containers:
        var id := int(container.id)
        var at := _point(container.at)
        var cabinet := Locker.instantiate() as Node3D
        cabinet.position = at
        add_child(cabinet)
        cabinets[id] = cabinet
        yard._collision_box(self, at + Vector3.UP * 0.41, Vector3(1.0, 0.82, 0.64))
        var sign: Label3D = yard._sign("", at + Vector3.UP * 1.56)
        sign.reparent(self)
        sign.font_size = 24
        signs[id] = sign
    update_model(yard, view)

func _plan(view: Dictionary) -> Array:
    return view.containers.map(func(container: Dictionary) -> Array: return [container.id, container.at])

func same_layout(view: Dictionary) -> bool:
    return layout == _plan(view)

func update_model(yard: Node3D, view: Dictionary) -> void:
    model = view
    var shown: Dictionary[int, bool]
    for container in view.containers:
        var id := int(container.id)
        var contents: Array = container.items
        var summary := "Locked"
        if container.accessible:
            summary = "Empty" if contents.is_empty() else "%d stored" % contents.size()
        signs[id].text = "%s\n%s" % [container.name, summary]
        for index in range(contents.size()):
            var item := int(contents[index].id)
            shown[item] = true
            var offset := (float(index) - float(contents.size() - 1) * 0.5) * 0.49
            _place(item, cabinets[id], Vector3(offset, 0.82, 0), 1.0)
    if view.carried != null:
        var id := int(view.carried.id)
        shown[id] = true
        _place(id, yard.pawn.head, Vector3(-0.42, -0.46, -0.62), 0.85)
    for id in cases.keys():
        if not shown.has(id):
            cases[id].hide()
            cases[id].queue_free()
            cases.erase(id)

func _place(id: int, parent: Node3D, at: Vector3, display_scale: float) -> void:
    var item := cases.get(id) as Node3D
    if item == null:
        item = Case.instantiate() as Node3D
        parent.add_child(item)
        cases[id] = item
    elif item.get_parent() != parent:
        item.reparent(parent, false)
    item.position = at
    item.scale = Vector3.ONE * display_scale

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func interaction(yard: Node3D) -> Dictionary:
    for container in model.containers:
        var at := _point(container.at)
        if not yard._near(at, container.use_cm * 0.01) or not yard._visible_target(at):
            continue
        if model.carried != null and container.can_store:
            var verb := "Store" if container.accessible else "Return"
            return {"transfer": {"action": "Store", "item": int(model.carried.id), "container": int(container.id)}, "hint": "E  %s %s" % [verb, model.carried.name]}
        if container.accessible and model.carried == null and not container.items.is_empty():
            var item: Dictionary = container.items[0]
            return {"transfer": {"action": "Take", "item": int(item.id), "container": int(container.id)}, "hint": "E  Pick up %s" % item.name}
    return {}

func _exit_tree() -> void:
    for item in cases.values():
        if is_instance_valid(item):
            item.hide()
            item.queue_free()
    cases.clear()
