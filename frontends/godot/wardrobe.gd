extends RefCounted
## The bounded catalog owns resources, never actor nodes or strategic state.
const LIBRARY = preload("res://assets/people/Fittings.glb")
const BASE = preload("res://assets/characters/RenV2_RenV2.png")
static var parts := {}
static var mira_parts := {}
static var materials := {}
# Keyed by the ordered fittings and LOD, independent of dye, person or pose.
const MAX_ASSEMBLIES := 128
static var assemblies := {}
static var can_join := {}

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
        # A fitting must stay compatible at all three levels. A new skin,
        # vertex format or morph falls back to its own submission.
        var reference: Array = parts["Heart"]
        for key: String in parts:
            if key.ends_with("Level1") or key.ends_with("Level2"): continue
            can_join[key] = true
            for suffix in ["","Level1","Level2"]:
                var pair: Array = parts[key+suffix]
                var mesh: ArrayMesh = pair[0]
                if pair[1] != reference[1] or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() != 0 \
                    or mesh.surface_get_format(0) != reference[0].surface_get_format(0) \
                    or mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
                    can_join[key] = false
                    break
    if actor.mira and mira_parts.is_empty():
        var cut = load("res://assets/people/Mira.glb").instantiate()
        for item: MeshInstance3D in cut.find_children("*","MeshInstance3D",true,false):
            mira_parts[String(item.name)] = [item.mesh,item.skin]
        cut.free()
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
    if actor.mira:
        for key in names:
            if key in ["WillowTrousersAndBoots","WillowWaist","FootwearBase"]:
                names[key] = "MiraDenim"
            else:
                names[key] = "MiraDock" if key.begins_with("Willow") else "MiraVenn"
    actor.hands.clear()
    actor.regular_head = null
    for old in actor.figure.find_children("*","MeshInstance3D",true,false):
        old.free()
    actor.figure.scale = Vector3.ONE * (float(spec.height_cm)/175.0)
    actor.slots.clear()
    var groups := {}
    for key: String in names:
        # Mira keeps per-part first-person visibility. Grip morphs also stay separate.
        var group: String = names[key] if not player and not actor.mira and can_join[key] else key
        if not groups.has(group): groups[group] = PackedStringArray()
        groups[group].append(key)
    for fittings: PackedStringArray in groups.values():
        var key := fittings[0]
        var node := MeshInstance3D.new()
        node.set_meta("fittings", fittings)
        node.name = key
        node.material_override = cloth(names[key])
        actor.skeleton.add_child(node)
        node.skeleton = NodePath("..")
        if player and (key.ends_with("Facings") or not (key.begins_with("Hand") or key.begins_with(fit) or key in ["Industrial","FootwearBase"])):
            node.layers = 2
        actor.slots[key] = node
    actor.detail = -1
    actor.set_detail(0)

static func combined(fittings: PackedStringArray, suffix: String) -> ArrayMesh:
    if fittings.size() == 1: return parts[fittings[0]+suffix][0]
    var key := suffix + ":" + ",".join(fittings)
    if assemblies.has(key): return assemblies[key]
    # Concatenate indexed vertex streams without welding UV seams or changing
    # joints, weights, winding or triangle count.
    var arrays: Array = parts[fittings[0]+suffix][0].surface_get_arrays(0)
    for i in range(1, fittings.size()):
        var next: Array = parts[fittings[i]+suffix][0].surface_get_arrays(0)
        var offset: int = arrays[Mesh.ARRAY_VERTEX].size()
        var indices: PackedInt32Array = next[Mesh.ARRAY_INDEX]
        for j in indices.size(): indices[j] += offset
        arrays[Mesh.ARRAY_INDEX].append_array(indices)
        for channel in Mesh.ARRAY_INDEX:
            if next[channel] != null: arrays[channel].append_array(next[channel])
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    if assemblies.size() >= MAX_ASSEMBLIES: assemblies.erase(assemblies.keys()[0])
    assemblies[key] = mesh
    return mesh

static func swap(actor, level: int) -> void:
    var suffix := "" if level == 0 else "Level"+str(level)
    actor.hands.clear()
    for key: String in actor.slots:
        var node: MeshInstance3D = actor.slots[key]
        if actor.mira and mira_parts.has(key+suffix):
            node.mesh = mira_parts[key+suffix][0]
            node.skin = mira_parts[key+suffix][1]
        else:
            node.mesh = combined(node.get_meta("fittings"), suffix)
            node.skin = parts[key+suffix][1]
        if (level == 0 or actor.mira) and key.begins_with("Hand"):
            actor.hands.append(node)
            # A morph's rest bounds can sit behind the eye even with the wrist in view.
            if actor.mira: node.extra_cull_margin = 0.85
            actor.pose_hand(node)
