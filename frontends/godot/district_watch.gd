extends "res://inhabitants_observe.gd"
## V8 observer stays at the ordinary street start throughout. All four
## scheduled workers can travel between loaded floors without a player there.

func _initialize() -> void:
    call_deferred("_run")

var identities := {}
var last_feet := {}
var peak := 0.0
var peak_cast := 0
var peak_light := 0
var game_view: Node3D

func verify_cast() -> void:
    if not is_instance_valid(game_view): return
    var population = game_view.population
    if population.pending: return
    var counts: Vector3i = population.counts(game_view)
    peak_cast = maxi(peak_cast,counts.x)
    peak_light = maxi(peak_light,counts.y)
    check(population.bodies.size()==4 and counts.x==6,"Four scheduled workers and two incident actors")
    for id in population.bodies:
        var body = population.bodies[id]
        if not identities.has(id):
            identities[id] = body.get_instance_id()
            last_feet[id] = body.position
        var motion: float = last_feet[id].distance_to(body.position)
        peak = maxf(peak,motion)
        check(motion<.14 and body.visible and body.get_instance_id()==identities[id],"Body changed for %s at %s from %s"%[id,body.position,last_feet[id]])
        check(not game_view.yard.block.street_residents.has(id),"Duplicate projection for %s"%id)
        last_feet[id] = body.position
    if failures: quit(1)

func _finalize() -> void:
    print("RESIDENT_CAST active=",peak_cast," light=",peak_light," peak_m=",peak," identities=",identities.size())

func _run() -> void:
    var path := OS.get_environment("VELIN_V8_MILLENNIUM_SAVE")
    if not path.is_empty():
        var fresh = ClassDB.instantiate("SimBridge")
        var boot: Dictionary = JSON.parse_string(fresh.initialize_district(42))
        check(boot.ok and boot.value.campaign.version==8,"Default native version")
        check(JSON.parse_string(fresh.advance_days(1000)).ok,"Native millennium")
        check(JSON.parse_string(fresh.save_campaign(path)).ok,"Save for exact CLI comparison")
        print("NATIVE_MILLENNIUM ",path)
    var game = preload("main.tscn").instantiate()
    root.add_child(game)
    game_view = game
    physics_frame.connect(verify_cast)
    check(game.spaces.walk!=null and game.state.campaign.version==8,"Observe the default district")
    await observe(game,game.state.spatial.exterior,clampi(OS.get_environment("WATCH_DAYS").to_int(),1,7),OS.get_environment("WATCH_SAVE"))
