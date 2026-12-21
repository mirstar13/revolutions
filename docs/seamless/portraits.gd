extends "res://population_review.gd"
## Separate model references only. The gameplay stills and films use Mira's
## cameras. Fit the existing inspection studio with the active v8 costumes.

func _initialize() -> void:
    call_deferred("_run")

func collect(scene: Node3D) -> void:
    var orra = scene.spaces.shift.guard
    var oren = scene.population.bodies[2]
    check(scene.state.campaign.version==8 and scene.state.actor==1,"Default Mira")
    check(orra.get_meta("person_id")==102 and oren.row.name=="Oren Hale","Court and Salt House cast")
    looks = {"mira":scene.yard.pawn.body_mesh.appearance,
        "oren":oren.rig.appearance, "orra":orra.get_child(0).appearance}

func model(id: String) -> Figure:
    if id != "mira": return super.model(id)
    var actor := Figure.new()
    actor.local_player = true
    check(actor.dress(looks[id],true),"Fit Mira")
    studio.add_child(actor)
    actor.animator.advance(.1)
    actor.animator.pause()
    return actor

func review() -> void:
    camera.position = Vector3(0,1.5,-5)
    camera.rotation.y = PI
    camera.size = .87
    for subject in ["mira","oren","orra"]:
        var actor := model(subject)
        actor.rotation.y = .32
        camera.position.y = 1.47*actor.figure.scale.y
        await photo(subject)
        print("PORTRAIT ",subject," ",actor.presentation.resource_path," ",actor.appearance.outer," ",actor.appearance.dye)
        actor.free()
    # Let queued texture releases complete before the short studio run exits.
    for i in 8: await RenderingServer.frame_post_draw
