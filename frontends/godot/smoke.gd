extends SceneTree

var failed := false

func require(condition: bool, message: String) -> void:
    if not condition:
        failed = true
        push_error(message)
        quit(1)

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var packed := load("res://main.tscn") as PackedScene
    require(packed != null, "Main scene did not load")
    var scene = packed.instantiate()
    scene.district_enabled = false
    root.add_child(scene)
    await process_frame
    require(scene.bridge != null, "Native class missing")
    require(scene.state.tick == 0, "Initial core state missing")
    var original_banner: Color = scene.controller_banner.material_override.albedo_color
    var original_support: float = scene.support_marker.scale.x
    var original_clinic: Color = scene.clinic_material.albedo_color
    var joined: Dictionary = JSON.parse_string(scene.bridge.join_organization(2))
    require(joined.ok, "Validated membership command failed")
    require(joined.value.people[0].memberships.has(2.0), "Command did not change Rust state")
    var rejected: Dictionary = JSON.parse_string(scene.bridge.join_organization(2))
    require(not rejected.ok, "Duplicate membership should reject")
    var snapshot: Dictionary = JSON.parse_string(scene.bridge.snapshot())
    require(snapshot.value.people[0].memberships == joined.value.people[0].memberships, "Rejected command changed state")
    scene._receive(scene.bridge.advance_days(10))
    require(scene.state.tick == 10, "Step did not advance Rust clock")
    require(scene.state.people[0].memberships == joined.value.people[0].memberships, "Daily simulation must preserve the player’s faction decision")
    require(scene.state.locations[0].controller == 2, "Core control transition missing")
    require(scene.controller_banner.material_override.albedo_color != original_banner, "Controller presentation did not change")
    require(is_equal_approx(scene.support_marker.scale.x, original_support), "Controller falsely changed support presentation")
    require(scene.clinic_material.albedo_color != original_clinic, "Service did not change welfare presentation")
    require(scene.state.reports.size() == 1, "Actor received private report")
    require(scene.terminal.text.contains("consignment"), "Actual report absent from terminal")
    # Feed the production display a different roster without changing the saved world.
    scene.state.locations[0].controller = 47
    scene.state.organizations.append({
        "id": 47,
        "name": "Harbor Guild",
        "appearance": {"color_rgb": [70, 180, 90], "emblem": "◇"},
    })
    var previous_support: String = scene.support_caption.text
    scene._refresh_presentation()
    require(scene.controller_caption.text.contains("◇  Harbor Guild"), "Sparse organization ID selects the authored emblem and name")
    require(scene.controller_banner.material_override.albedo_color.is_equal_approx(Color8(70, 180, 90)), "Sparse organization ID selects its authored tint")
    require(scene.support_caption.text == previous_support, "Changing the controller leaves public support independent")
    scene.state.organizations.back().erase("appearance")
    scene._refresh_presentation()
    require(scene.controller_caption.text.contains("Harbor Guild") and scene.controller_banner.material_override.albedo_color.is_equal_approx(Color("#a5aca6")), "Unprofiled faction keeps its name and uses the neutral tint")
    scene.queue_free()
    await process_frame
    if failed:
        quit(1)
        return
    print("T16 passed: native state, validated command, rejection, knowledge, and presentation")
    quit(0)
