extends Node3D
## A small isolated presentation volume. Its vertical offset never enters a save.
const Bench = preload("res://assets/industrial/models/workbench.glb")
const Locker = preload("res://assets/industrial/models/steel_locker.glb")
const Monitor = preload("res://assets/industrial/models/terminal_monitor.glb")
const Crate = preload("res://assets/industrial/models/supply_crate.glb")

func furnish(yard: Node3D, desk: Vector3) -> void:
    position = desk + Vector3.UP * 40
    yard._box(self, Vector3(0,-0.1,1), Vector3(7,0.2,6.8), "#514b41", true)
    yard._box(self, Vector3(0,3.55,1), Vector3(7,0.2,6.8), "#424648", true)
    for side in [-1,1]:
        yard._box(self, Vector3(3.4*side,1.7,1), Vector3(0.2,3.5,6.8), "#59645e", true)
        yard._box(self, Vector3(0,1.7,1+3.3*side), Vector3(7,3.5,0.2), "#9d917a", true)
        yard._box(self, Vector3(0,0.55,1+3.18*side), Vector3(6.6,1.1,0.06), "#314a4c")
        for x in [1.5,2.1,2.7]:
            yard._box(self,Vector3(x*side,1.7,-2.16),Vector3(0.09,3.4,0.08),"#4c4844")
    yard._box(self,Vector3(0,2.05,-2.14),Vector3(2.5,1.42,0.1),"#213939")
    var label := Label3D.new()
    label.text = "VELIN   /   WORKS\nSHIFT OFFICE"
    label.position = Vector3(0,2.12,-2.06)
    label.font_size = 66
    label.modulate = Color("#ffda91")
    add_child(label)
    prop(Bench,Vector3.ZERO)
    yard._collision_box(self, Vector3(0,0.48,0), Vector3(1.9,0.96,0.76))
    prop(Monitor,Vector3(-0.64,0.94,0)).rotation.y = 0.4
    for x in [-2.7,-2.0]:
        prop(Locker,Vector3(x,0,-1.7))
    prop(Crate,Vector3(2.54,0,-1.4))
    prop(Crate,Vector3(2.52,0,-0.5))
    yard._collision_box(self,Vector3(-2.35,1,-1.7),Vector3(1.5,2,0.9))
    yard._collision_box(self,Vector3(2.54,0.5,-1),Vector3(1,1,2))
    var light := OmniLight3D.new()
    light.position = Vector3(0,2.9,0.6)
    light.light_color = Color("#ffdfaa")
    light.light_energy = 2.0
    light.omni_range = 6.0
    add_child(light)

func prop(model: PackedScene, at: Vector3) -> Node3D:
    var node := model.instantiate() as Node3D
    node.position = at
    add_child(node)
    return node
