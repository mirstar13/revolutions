extends SkeletonModifier3D
## Add a work posture and blend into a seat before solving the hand targets.
var weight := 0.0
var lean := 0.0
var gaze := 0.0

func _process_modification_with_delta(_delta: float) -> void:
    var bones := get_skeleton()
    if gaze > .001:
        var right := (bones.global_basis.inverse()*global_basis.x).normalized()
        for segment in ["Spine", "Neck"]:
            var index := bones.find_bone(segment)
            var pose := bones.get_bone_global_pose(index)
            pose.basis = Basis(right,-(lean if segment == "Spine" else gaze)) * pose.basis
            bones.set_bone_global_pose(index,pose)
    if weight <= .001: return
    for side in [".L", ".R"]:
        var thigh := bones.find_bone("Thigh" + side)
        var shin := bones.find_bone("Shin" + side)
        var foot := bones.find_bone("Foot" + side)
        var up := bones.global_basis.inverse() * Vector3.UP
        var forward := bones.global_basis.inverse() * -global_basis.z
        var hip := bones.get_bone_global_pose(thigh)
        var knee := bones.get_bone_global_pose(shin)
        var ankle := bones.get_bone_global_pose(foot)
        var rest := knee.origin - hip.origin
        var to_knee := (forward - up * .17).normalized()
        var to_foot := (forward * .16 - up).normalized()
        hip.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(rest.normalized(), to_knee),weight)) * hip.basis
        knee.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(knee.origin.direction_to(ankle.origin),to_foot),weight)) * knee.basis
        bones.set_bone_global_pose(thigh,hip)
        knee.origin = bones.get_bone_global_pose(shin).origin
        bones.set_bone_global_pose(shin,knee)
        ankle.origin = bones.get_bone_global_pose(foot).origin
        bones.set_bone_global_pose(foot,ankle)
