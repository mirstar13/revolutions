extends Node
## Only the ordinary campaign survives location scene disposal. Fixtures own their own bridge.
var bridge: Object
# Explicitly selected by historical route scripts. New play always starts V8.
var historical_v7 := false

func resume() -> Dictionary:
    if bridge != null:
        return JSON.parse_string(bridge.snapshot())
    var candidate := ClassDB.instantiate(&"SimBridge") as Object
    if candidate == null:
        return {"ok": false, "error": "Build and register SimBridge first"}
    var result: Dictionary = JSON.parse_string(candidate.initialize_district_v7(42) if historical_v7 else candidate.initialize_district(42))
    if result.ok:
        bridge = candidate
    return result

func end_campaign() -> void:
    bridge = null
