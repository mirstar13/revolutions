extends RefCounted
## The bounded catalog owns resources, never actor nodes or strategic state.
const LIBRARY = preload("res://assets/people/Fittings.glb")
const BASE = preload("res://assets/characters/RenV2_RenV2.png")
static var parts := {}
static var materials := {}

static func compatible(spec: Dictionary) -> bool:
    return spec.get("version") == 1 and spec.get("body") in ["Willow","Pear","Frame","Heavy"] \
        and spec.get("head") in ["Heart","Round","Square","Lean"] \
        and spec.get("face") in ["freckle","umber","sable","frost","stubble"] \
        and spec.get("hair") in ["Bob","Knot","Crop","Short"] \
        and spec.get("upper") == "RibKnit" and spec.get("outer") in ["Smock","Dock","Bib","None"] \
        and spec.get("lower") == ("Canvas" if spec.outer == "Bib" else "Denim") \
        and spec.get("accessory") == ("Badge" if spec.outer == "Smock" else "Waist") \
        and spec.get("footwear") in ["Lace","Work"] \
        and spec.get("dye") in ["oxide","chalk","saffron","sage","sea","indigo","wine"] \
        and spec.get("height_cm",0) >= 162 and spec.height_cm <= 185

static func cloth(key: String) -> StandardMaterial3D:
    if not materials.has(key):
        var mat := StandardMaterial3D.new()
        mat.albedo_texture = BASE if key == "stubble" else load("res://assets/people/"+key+".png")
        mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
        mat.roughness = 0.91
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        materials[key] = mat
    return materials[key]

static func assemble(actor, spec: Dictionary, player: bool) -> void:
    if parts.is_empty():
        var library := LIBRARY.instantiate()
        for item: MeshInstance3D in library.find_children("*","MeshInstance3D",true,false):
            parts[String(item.name)] = [item.mesh,item.skin]
        library.free()
    var fit: String = spec.body
    var sleeve := fit+("ThinSleeve" if spec.outer in ["None","Bib"] else "Sleeve")
    var names := {
        spec.head:spec.face, "EyesBase":spec.face, "Sweep" if spec.hair=="Crop" else spec.hair:spec.face,
        "HandLBase":spec.face,"HandRBase":spec.face,
        fit+spec.upper:spec.dye,sleeve+"L":spec.dye,sleeve+"R":spec.dye,
        fit+"TrousersAndBoots":spec.dye if spec.lower=="Canvas" else "stubble",
        "Industrial" if spec.footwear=="Work" else "FootwearBase":"stubble",
        fit+spec.accessory:spec.dye
    }
    if spec.hair == "Bob": names["Bangs"] = spec.face
    if spec.hair == "Knot": names["Chignon"] = spec.face
    if spec.outer == "Dock":
        names[fit+"DockJacket"] = spec.dye
        names[fit+"Facings"] = spec.dye
    elif spec.outer != "None":
        names[fit+spec.outer] = spec.dye
    actor.hands.clear()
    actor.regular_head = null
    for old in actor.figure.find_children("*","MeshInstance3D",true,false):
        old.free()
    actor.figure.scale = Vector3.ONE * (float(spec.height_cm)/175.0)
    actor.slots.clear()
    for key: String in names:
        var node := MeshInstance3D.new()
        node.name = key
        node.material_override = cloth(names[key])
        actor.skeleton.add_child(node)
        node.skeleton = NodePath("..")
        if player and (key.ends_with("Facings") or not (key.begins_with("Hand") or key.begins_with(fit) or key in ["Industrial","FootwearBase"])):
            node.layers = 2
        actor.slots[key] = node
    actor.detail = -1
    actor.set_detail(0)

static func swap(actor, level: int) -> void:
    var suffix := "" if level == 0 else "Level"+str(level)
    actor.hands.clear()
    for key: String in actor.slots:
        var node: MeshInstance3D = actor.slots[key]
        var pair: Array = parts[key+suffix]
        node.mesh = pair[0]
        node.skin = pair[1]
        if level == 0 and key.begins_with("Hand"):
            actor.hands.append(node)
            node.set_blend_shape_value(node.find_blend_shape_by_name("Grip"),maxf(0,actor.grasp))
