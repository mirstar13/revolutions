extends PanelContainer
## Debug build only. This read-only overlay never drives simulation time.
var index := 0
var refresh := 0.0
var label := Label.new()

func _ready() -> void:
    position = Vector2(18, 83)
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
    var tier := "A" if body else ("B" if a.courtyard_day and not game.spaces.room else "C")
    var navigation: String = body.status + "  " + body.error if body else "Off stage"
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
        "Physical %d    Light %d    Abstract %d    + Mira" % [counts.x,counts.y,counts.z],
        "Paths %d    Crossings %d    Done %d    Failed %d" % [p.navigation.requests,crossings,completed,failed],
        "Batches %d    Rejected %d    Mean %.2f ms" % [p.accepted,p.rejected,p.transaction_us*.001/maxi(1,p.accepted+p.rejected)],
        "",
        "#%d   %s     /     Tier %s" % [row.id,row.name,tier],
        "%s     ·     %s" % [a.position.space,navigation],
        "Fatigue %d    Stress %d    Strain %d" % [row.condition.fatigue,row.condition.stress,row.condition.strain],
        "Selection    %s" % a.reason,
    ]
    if a.task:
        lines.append("%s    %s    %d / %d" % ["Performing" if a.performing else "Travelling",a.task.place,a.task.progress,row.goal.required])
        lines.append("Reserved    %s / %s" % [row.goal.destination.space,a.task.place])
        if row.goal.connection: lines.append("Via    "+row.goal.connection)
    if a.suspended: lines.append("Suspended    %s   at %d" % [a.suspended.place,a.suspended.progress])
    if a.last: lines.append("Last    %s   %s" % [a.last[0],str(a.last[1])])
    if p.halted: lines.append(p.last_error)
    label.text = "\n".join(lines)
