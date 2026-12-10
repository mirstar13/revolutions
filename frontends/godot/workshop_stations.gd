extends Node3D
## Street stations display the authoritative workshop shift and its next interaction.

var model: Dictionary
var desk: Vector3
var bench: Vector3
var desk_status: Label3D
var bench_status: Label3D
var batch: MeshInstance3D

func build(yard: Node3D, snapshot: Dictionary) -> void:
    desk = _point(snapshot.layout.desk)
    bench = _point(snapshot.layout.bench)
    yard._box(self, desk + Vector3(0, 0.53, 0.32), Vector3(1.7, 1.06, 0.6), "#4d726b", true)
    yard._box(self, desk + Vector3(0, 1.1, 0.32), Vector3(1.85, 0.12, 0.78), "#b0a380")
    desk_status = _sign("WORKSHOP DESK", desk + Vector3.UP * 1.86)
    yard._box(self, bench + Vector3(0, 0.45, 0.36), Vector3(1.8, 0.9, 0.7), "#52665e", true)
    yard._box(self, bench + Vector3(0, 0.94, 0.36), Vector3(1.92, 0.13, 0.83), "#a18f70")
    batch = yard._box(self, bench + Vector3(0, 1.19, 0.45), Vector3(0.65, 0.44, 0.44), "#d1b07a")
    bench_status = _sign("PACKING BENCH", bench + Vector3.UP * 1.9)
    update_model(snapshot)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func _sign(title: String, at: Vector3) -> Label3D:
    var sign := Label3D.new()
    sign.text = title
    sign.position = at
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign.outline_size = 8
    add_child(sign)
    return sign

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    var description: String = {
        "Available": "POSTED SHIFT · %d CREDITS" % model.layout.wage,
        "PackBatch": "PACK SUPPLIES AT THE BENCH",
        "ReturnToDesk": "BATCH READY · CHECK OUT",
        "Busy": "SHIFT RESERVED",
        "ClosedToday": "TODAY’S SHIFT COMPLETE",
        "NoFunds": "NO PAYROLL AVAILABLE",
    }.get(model.status, "")
    desk_status.text = "WORKSHOP DESK\n" + description
    bench_status.text = "PACKING BENCH\n" + ("BATCH PACKED" if model.status == "ReturnToDesk" else "SUPPLY ASSEMBLY")
    batch.visible = model.status in ["PackBatch", "ReturnToDesk"]

func contact(yard: Node3D) -> String:
    if model.status == "PackBatch" and yard._near(bench, model.use_cm * 0.01) and yard._visible_target(bench):
        return "PackBatch"
    if at_desk(yard):
        if model.status == "Available":
            return "ClaimShift"
        if model.status == "ReturnToDesk":
            return "CompleteShift"
    return ""

func can_cancel(yard: Node3D) -> bool:
    return model.status in ["PackBatch", "ReturnToDesk"] and at_desk(yard)

func at_desk(yard: Node3D) -> bool:
    return yard._near(desk, model.use_cm * 0.01) and yard._visible_target(desk)
