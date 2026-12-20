extends "res://seamless_smoke.gd"
## sim-cli resume advances the world without a local pose. These explicit
## loads are outside the measured walks. Exercise all three companion orders.

func _run() -> void:
    await start()
    measured = false
    var orders := {}
    var directory := OS.get_environment("REVOLUTIONS_SEAMLESS_DIR")
    for path in OS.get_cmdline_user_args():
        if not path.ends_with(".db"): continue
        if not game.load_from(path):
            check(false,game.status.text)
            break
        await frames(12)
        var peer = game.yard.companion
        var walk = game.spaces.walk
        var order: String = peer.mode()
        orders[order] = true
        check(game.state.campaign.version==8 and actor.is_on_floor(),"Loaded v8 on a supported floor")
        check(actor.third_person==(view=="third"),"Camera changed on strategic load")
        check(walk.accepted==0 and walk.followed==0 and walk.rejected==0,"Load produced a crossing")
        match order:
            "Waiting":
                var at: Vector3 = walk.local_point(peer.model.space,peer.position)
                var expected: Vector3 = peer.point(peer.model.order.Waiting.at)
                check(at.distance_to(expected)<.03,"Neri kept the office waiting point")
            "Following":
                check(peer.model.space==game.state.space and peer.position.distance_to(actor.position)<1,"Nearby follower")
            "AtPost":
                check(peer.position.distance_to(peer.point(peer.model.layout.post))<.03,"Returned to post")
        var name: String = path.get_file()
        check(game.save_to(directory.path_join(name)),name+" "+game.status.text)
        print("STRATEGIC ",view," ",name," ",order," ",peer.model.space," ",peer.position)
    check(orders.size()==3,"Following, waiting and at post")
    print("STRATEGIC RESULT ",view," failures=",failures)
    game.queue_free()
    await process_frame
    quit(1 if failures else 0)
