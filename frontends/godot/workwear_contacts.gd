extends SkeletonModifier3D
## Presentation-only targets, sampled by the owning pawn in its physics step.
var grip: Node3D
var asymmetric_grip := false
var grip_size := Vector3.ZERO
var floor_normals: Array[Vector3] = [Vector3.UP, Vector3.UP]

func _aim(skeleton: Skeleton3D, index: int, from: Vector3, to: Vector3, weight: float) -> void:
    if minf(from.length_squared(), to.length_squared()) < 0.00001:
        return
    var transform_at := skeleton.get_bone_global_pose(index)
    var swing := Quaternion.IDENTITY.slerp(Quaternion(from.normalized(), to.normalized()), weight)
    transform_at.basis = Basis(swing) * transform_at.basis
    skeleton.set_bone_global_pose(index, transform_at)

func _process_modification_with_delta(_delta: float) -> void:
    var skeleton := get_skeleton()
    for i in 2:
        var side := ".L" if i == 0 else ".R"
        var foot := skeleton.find_bone("Foot" + side)
        var up := skeleton.global_basis.inverse() * Vector3.UP
        _aim(skeleton, foot, up, skeleton.global_basis.inverse() * floor_normals[i], 0.8)
        if not is_instance_valid(grip):
            continue
        var shoulder := skeleton.find_bone("UpperArm" + side)
        var elbow := skeleton.find_bone("Forearm" + side)
        var upper := skeleton.get_bone_global_pose(shoulder).origin
        var lower := skeleton.get_bone_global_pose(elbow).origin
        var side_sign := -1.0 if i == 0 else 1.0
        var target := skeleton.to_local(grip.to_global(Vector3(side_sign * minf(grip_size.x * 0.45, 0.25), 0.0, grip_size.z * 0.42)))
        if asymmetric_grip:
            var socket := Vector3(0.022,-0.028,0.076) if i == 1 else Vector3(-0.027,-0.015,-0.16)
            target = skeleton.to_local(grip.to_global(socket))
        var axis := upper.direction_to(target)
        var distance := clampf(upper.distance_to(target), 0.09, 0.44)
        var upper_length := upper.distance_to(lower)
        var along := (upper_length * upper_length - 0.21 * 0.21 + distance * distance) / (2.0 * distance)
        var bend := Vector3(side_sign * 0.3, -1.0, 0.0).slide(axis).normalized()
        var middle := upper + axis * along + bend * sqrt(maxf(0, upper_length * upper_length - along * along))
        _aim(skeleton, shoulder, lower - upper, middle - upper, 0.90)
        var pose := skeleton.get_bone_global_pose(elbow)
        _aim(skeleton, elbow, pose.basis.y, target - pose.origin, 0.90)
