extends Node3D
## Draws the containers and known items from the actor's Rust inventory view.

const Locker := preload("res://assets/industrial/models/steel_locker.glb")
const Counter := preload("res://assets/industrial/models/workbench.glb")
const Case := preload("res://assets/industrial/models/repair_tool_case.glb")
const CarryPresentation = preload("res://carry_presentation.gd")

var model: Dictionary
var layout: Array
var cabinets: Dictionary[int, Node3D]
var signs: Dictionary[int, Label3D]
var placement := CarryPresentation.new()

func build(yard: Node3D, view: Dictionary) -> void:
    layout = _plan(view)
    for container in view.containers:
        var id := int(container.id)
        var at := _point(container.at)
        if yard.walk and id in [2,3]:
            at = yard.walk.district("court."+str(id-1),at)
        var fixture: PackedScene = Counter if container.has("sale") else Locker
        var cabinet := fixture.instantiate() as Node3D
        cabinet.position = at
        add_child(cabinet)
        cabinets[id] = cabinet
        var bounds := Vector3(1.8, 0.94, 0.70) if container.has("sale") else Vector3(1.0, 0.82, 0.64)
        yard._collision_box(self, at + Vector3.UP * bounds.y * 0.5, bounds)
        var sign: Label3D = yard._sign("", at + Vector3.UP * 1.56)
        sign.reparent(self)
        sign.font_size = 24
        if container.has("sale"):
            sign.position.y = 1.86
            sign.pixel_size = 0.0035
        signs[id] = sign
    update_model(yard, view)

func _plan(view: Dictionary) -> Array:
    return view.containers.map(func(container: Dictionary) -> Array: return [container.id, container.at, container.has("sale")])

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
        if container.has("sale"):
            summary = "Sold out" if contents.is_empty() else "%d credits" % container.sale.price
        signs[id].text = "%s\n%s" % [container.name, summary]
        for index in range(contents.size()):
            var item := int(contents[index].id)
            shown[item] = true
            var offset := (float(index) - float(contents.size() - 1) * 0.5) * 0.49
            var surface_height := 1.0 if container.has("sale") else 0.82
            placement.place_case(item, Case, cabinets[id], Vector3(offset, surface_height, 0), false)
    var fitted: bool = not yard.pawn.body_mesh.appearance.is_empty()
    if fitted:
        yard.pawn.contacts.grip = null
        if yard.pawn.body_mesh.mira and view.carried != null:
            yard.pawn.body_mesh.set_grasp(1.0, true)
        else:
            yard.pawn.body_mesh.set_grasp(0.65 if view.carried != null else 0.0)
    if view.carried != null:
        var id := int(view.carried.id)
        shown[id] = true
        var offset := Vector3(0,-0.56,-0.34) if fitted else Vector3(-0.42,-0.46,-0.62)
        placement.place_case(id, Case, yard.pawn.head, offset, true)
        if fitted:
            yard.pawn.contacts.grip = placement.items[id]
            yard.pawn.contacts.grip_size = placement.items[id].bounds
    placement.keep(shown)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func interaction(yard: Node3D, only := 0) -> Dictionary:
    for container in model.containers:
        if only and container.id != only: continue
        if not only and yard.walk and container.id in [2,3]: continue
        var at := cabinets[int(container.id)].global_position
        if not yard._near(at, container.use_cm * 0.01) or not yard._visible_target(at):
            continue
        if model.carried != null and container.can_store:
            var verb := "Store" if container.accessible else "Return"
            return {"transfer": {"action": "Store", "item": int(model.carried.id), "container": int(container.id)}, "hint": "E  %s %s" % [verb, model.carried.name]}
        if container.accessible and model.carried == null and not container.items.is_empty():
            var item: Dictionary = container.items[0]
            if container.has("sale"):
                if not container.sale.can_buy:
                    return {"hint": "Purchase unavailable"}
                return {"transfer": {"action": "Buy", "item": int(item.id), "container": int(container.id)}, "hint": "E  Buy %s · %d credits" % [item.name, container.sale.price]}
            return {"transfer": {"action": "Take", "item": int(item.id), "container": int(container.id)}, "hint": "E  Pick up %s" % item.name}
    return {}

func _exit_tree() -> void:
    placement.keep({})
