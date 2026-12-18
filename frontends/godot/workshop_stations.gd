extends Node3D
## Street stations display the authoritative workshop shift and its next interaction.

const WorkbenchModel := preload("res://assets/industrial/models/workbench.glb")
const CrateModel := preload("res://assets/industrial/models/supply_crate.glb")

var model: Dictionary
var desk: Vector3
var bench: Vector3
var desk_status: Label3D
var bench_status: Label3D
var batch: Node3D

func build(yard: Node3D, snapshot: Dictionary) -> void:
    desk = _point(snapshot.layout.desk)
    bench = _point(snapshot.layout.bench)
    if yard.walk:
        # The upper benches already own their collisions. Show packed stock there.
        desk_status = _sign("", Vector3.ZERO)
        bench_status = _sign("", Vector3.ZERO)
        desk_status.hide()
        bench_status.hide()
        batch = CrateModel.instantiate() as Node3D
        batch.position = yard.walk.district("workshop.office", bench+Vector3(-.69,.99,0))
        batch.scale = Vector3.ONE*.45
        add_child(batch)
        update_model(snapshot)
        return
    yard._collision_box(self, desk + Vector3(0, 0.53, 0.32), Vector3(1.7, 1.06, 0.6))
    var shift_desk := WorkbenchModel.instantiate() as Node3D
    shift_desk.position = desk + Vector3(0, 0, 0.32)
    shift_desk.scale = Vector3(0.96, 1.16, 0.94)
    add_child(shift_desk)
    desk_status = _sign("WORKSHOP DESK", desk + Vector3.UP * 1.86)
    yard._collision_box(self, bench + Vector3(0, 0.45, 0.36), Vector3(1.8, 0.9, 0.7))
    var packing_bench := WorkbenchModel.instantiate() as Node3D
    packing_bench.position = bench + Vector3(0, 0, 0.36)
    add_child(packing_bench)
    batch = CrateModel.instantiate() as Node3D
    batch.position = bench + Vector3(0, 1.0, 0.45)
    batch.scale = Vector3.ONE * 0.72
    add_child(batch)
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
    if yard.walk and not yard.interior: return ""
    if model.status == "PackBatch" and yard._near(bench, model.use_cm * 0.01) and yard._visible_target(bench + Vector3.UP*yard.pawn.position.y):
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
    if yard.walk and not yard.interior: return false
    return yard._near(desk, model.use_cm * 0.01) and yard._visible_target(desk + Vector3.UP*yard.pawn.position.y)
