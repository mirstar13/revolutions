extends PanelContainer
## Debug build only. This read-only overlay never drives simulation time.
var index := 0
var refresh := 0.0
var label := Label.new()

func _ready() -> void:
    position = Vector2(18, 136)
    var panel := StyleBoxFlat.new()
    panel.bg_color = Color("101e21ed")
    panel.set_content_margin_all(15)
    panel.border_width_left = 3
    panel.border_color = Color("eab977")
    add_theme_stylebox_override("panel",panel)
    add_child(label)
    label.add_theme_font_size_override("font_size",16)
    label.add_theme_color_override("font_color",Color("d4e4dd"))
    hide()

func handle(key: int) -> bool:
    if key == KEY_F1:
        visible = not visible
    elif visible and key == KEY_F2:
        index += 1
    else:
        return false
    refresh = 0
    return true

func address(game: Node3D, site: Dictionary) -> String:
    var room_name: String = site.space
    for room in game.state.spatial.rooms:
        if room.id == site.space and not room.get("building","").is_empty():
            room_name += "   %s   L%d" % [room.building,room.get("level",0)]
            break
    return "%s   (%d, %d) cm" % [room_name,site.at.x,site.at.z]

func outcome(last: Array) -> String:
    var status: Variant = last[1]
    if status is Dictionary:
        var kind: String = status.keys()[0]
        return "%s   %s   ·   %s" % [last[0],kind,status[kind]]
    return "%s   %s" % [last[0],status]

func update(game: Node3D, delta: float) -> void:
    if not visible: return
    refresh -= delta
    if refresh > 0: return
    refresh = .4
    var answer: Dictionary = JSON.parse_string(game.bridge.inspect_residents())
    if not answer.ok:
        label.text = answer.error
        return
    var info: Dictionary = answer.value
    var row: Dictionary = info.agents[index % info.agents.size()]
    var a: Dictionary = row.activity
    var p = game.population
    var counts: Vector3i = p.counts(game)
    var body = p.bodies.get(int(row.id))
    var light: bool = not game.spaces.room and game.yard.block.street_residents.has(int(row.id))
    var tier := "A" if body else ("B" if light else "C")
    var navigation: String = body.status + "  " + body.error if body else "Off stage"
    if body and body.attempts: navigation += "   Retry %d / %d" % [body.attempts,body.RETRIES]
    if not body and a.get("offstage_travel",0)>0:
        navigation += "   %d intervals travelled" % a.offstage_travel
    var completed := 0
    var failed := 0
    var crossings := 0
    for resident in info.agents:
        completed += int(resident.activity.completions)
        failed += int(resident.activity.failures)
        crossings += int(resident.activity.crossings)
    var lines := [
        "RESIDENTS    /    F1 close    F2 next",
        "Day %d    ·    interval %d    ·    %d commands" % [info.day,info.interval,info.commands],
        "Physical %d    Light %d    Abstract %d    + %s" % [counts.x,counts.y,counts.z,game.active_person().name],
        "Crossings %d    Done %d    Failed %d" % [crossings,completed,failed],
        "Paths %d    Mean %.2f ms    Grids %.2f ms total" % [p.navigation.requests,p.navigation.path_us*.001/maxi(1,p.navigation.requests),p.navigation.build_us*.001],
        "Batches %d    Rejected %d    Mean %.2f ms" % [p.accepted,p.rejected,p.transaction_us*.001/maxi(1,p.accepted+p.rejected)],
        "",
        "#%d   %s     /     Tier %s" % [row.id,row.name,tier],
        address(game,a.position),navigation,
        "Fatigue %d    Stress %d    Strain %d" % [row.condition.fatigue,row.condition.stress,row.condition.strain],
        "Selection    %s" % a.reason,
    ]
    if a.task:
        lines.append("%s    %s    %d / %d" % ["Performing" if a.performing else "Travelling",a.task.place,a.task.progress,row.goal.required])
        lines.append("Reserved    "+address(game,row.goal.destination))
        if row.goal.connection: lines.append("Via    "+row.goal.connection)
    if a.retry>0: lines.append("Retry in %d intervals" % a.retry)
    if a.abandoned: lines.append("Postponed until next day")
    if a.suspended: lines.append("Suspended    %s   at %d" % [a.suspended.place,a.suspended.progress])
    if a.last: lines.append("Last    "+outcome(a.last))
    if p.halted: lines.append(p.last_error)
    label.text = "\n".join(lines)
