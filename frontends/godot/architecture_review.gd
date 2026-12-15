extends "res://workshop_smoke.gd"

var camera := Camera3D.new()
var scene
var prefix := OS.get_environment("SHOTS")

func photo(label: String, at: Vector3, target: Vector3) -> void:
    camera.global_position = at
    camera.look_at(target)
    camera.make_current()
    await frames(4)
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(prefix+label+".jpg",.93)==OK,label)

func _run() -> void:
    scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(10)
    scene.yard.hud.get_parent().visible = false
    root.add_child(camera)
    camera.fov = 69
    await photo("clinic",Vector3(2,2.25,15),Vector3(-1,3,26))
    await photo("works",Vector3(-1,1.85,17),Vector3(6,3,8))
    await photo("homes",Vector3(-20,1.9,51),Vector3(-26,3,44))
    await photo("population",Vector3(1,1.52,10),Vector3(6,1.35,15))
    var pawn = scene.yard.pawn
    pawn.reset_at(Vector3(4.2,0,10.1))
    await key(KEY_X)
    await photo("desk",Vector3(7.85,41.65,14.2),Vector3(6.6,41.6,10))
    await photo("press",Vector3(8,41.75,14),Vector3(6.6,41.55,18))
    await key(KEY_X)
    pawn.reset_at(Vector3(-2.75,0,24.9))
    await key(KEY_X)
    await photo("reception",Vector3(-1.72,41.64,28.04),Vector3(0,41.45,24))
    await photo("treatment",Vector3(3.9,41.73,22.58),Vector3(0,41.1,21.4))
    await key(KEY_X)
    pawn.reset_at(Vector3(-27.2,0,45.4))
    await key(KEY_X)
    await photo("stair",Vector3(-27.38,41.7,45.24),Vector3(-28,43.06,40))
    await photo("kitchen",Vector3(-26.1,41.65,42.22),Vector3(-22,41.34,44))
    await photo("door",Vector3(-24.4,41.63,44),Vector3(-23,41.25,41))
    await photo("bed",Vector3(-24.7,41.64,40.5),Vector3(-21,41.12,38.5))
    pawn.reset_at(Vector3(-28.2,43.2,38))
    await key(KEY_X)
    await photo("upper",Vector3(-25.8,41.61,42),Vector3(-22,41.32,44))
    quit()
