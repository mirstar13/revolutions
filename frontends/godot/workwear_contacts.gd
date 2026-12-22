extends SkeletonModifier3D
## Presentation-only targets, sampled by the owning pawn in its physics step.
var grip: Node3D
var mira := false
var asymmetric_grip := false
var support_hand_only := false
var grip_size := Vector3.ZERO
var plant_feet := false
var floor_heights: Array[float] = [-INF,-INF]
var anchors: Array[Vector3] = [Vector3.INF,Vector3.INF]
var stance: Array[bool] = [false,false]
var floor_normals: Array[Vector3] = [Vector3.UP, Vector3.UP]

func _aim(skeleton: Skeleton3D, index: int, from: Vector3, to: Vector3, weight: float) -> void:
    if minf(from.length_squared(), to.length_squared()) < 0.00001:
        return
    var transform_at := skeleton.get_bone_global_pose(index)
    var swing := Quaternion.IDENTITY.slerp(Quaternion(from.normalized(), to.normalized()), weight)
    transform_at.basis = Basis(swing) * transform_at.basis
    skeleton.set_bone_global_pose(index, transform_at)

func plant(skeleton: Skeleton3D, side: String, foot: int, i: int) -> void:
    var ankle := skeleton.get_bone_global_pose(foot).origin
    var world := skeleton.to_global(ankle)
    var height := world.y - floor_heights[i]
    if height > 0.15 or height < -0.10:
        stance[i] = false
        anchors[i] = Vector3.INF
        return
    if not stance[i]:
        stance[i] = true
        anchors[i] = Vector3(world.x,floor_heights[i]+0.115,world.z)
    if not anchors[i].is_finite(): return
    var drift := world.distance_to(anchors[i])
    if drift > 0.19:
        anchors[i] = Vector3.INF
        return
    var target := skeleton.to_local(anchors[i])
    var thigh := skeleton.find_bone("Thigh"+side)
    var shin := skeleton.find_bone("Shin"+side)
    var hip := skeleton.get_bone_global_pose(thigh).origin
    var knee := skeleton.get_bone_global_pose(shin).origin
    var axis := hip.direction_to(target)
    var upper := hip.distance_to(knee)
    var lower := knee.distance_to(ankle)
    var distance := clampf(hip.distance_to(target),0.05,upper+lower-0.0001)
    var along := (upper*upper-lower*lower+distance*distance)/(2*distance)
    var bend := Vector3.FORWARD.slide(axis).normalized()
    var to_knee := axis*along+bend*sqrt(maxf(0,upper*upper-along*along))
    var weight := 1.0-smoothstep(0.10,0.19,drift)
    _aim(skeleton,thigh,knee-hip,to_knee,weight)
    knee = skeleton.get_bone_global_pose(shin).origin
    ankle = skeleton.get_bone_global_pose(foot).origin
    _aim(skeleton,shin,ankle-knee,target-knee,weight)

var lean_angles := Vector2.ZERO

func _process_modification_with_delta(delta: float) -> void:
    var skeleton := get_skeleton()
    if mira:
        follow_load(skeleton,delta)
    for i in 2:
        var side := ".L" if i == 0 else ".R"
        var foot := skeleton.find_bone("Foot" + side)
        if plant_feet: plant(skeleton,side,foot,i)
        var up := skeleton.global_basis.inverse() * Vector3.UP
        _aim(skeleton, foot, up, skeleton.global_basis.inverse() * floor_normals[i], 0.8)
        if not is_instance_valid(grip) or (support_hand_only and i == 1):
            continue
        var shoulder := skeleton.find_bone("UpperArm" + side)
        var elbow := skeleton.find_bone("Forearm" + side)
        var upper := skeleton.get_bone_global_pose(shoulder).origin
        var lower := skeleton.get_bone_global_pose(elbow).origin
        var side_sign := -1.0 if i == 0 else 1.0
        if mira:
            fit_wrist(skeleton, side, side_sign, shoulder, elbow)
            continue
        var target := skeleton.to_local(grip.to_global(Vector3(side_sign * minf(grip_size.x * 0.45, 0.25), 0.0, grip_size.z * 0.42)))
        var lower_length := 0.21
        var local_reach := Vector3.UP*lower_length
        if not asymmetric_grip and skeleton.find_bone("Wrist"+side) >= 0:
            # Measure reach to the palm for two-handed cases.
            local_reach = skeleton.get_bone_global_rest(elbow).affine_inverse() * Vector3(side_sign*0.269,0.89,-0.009)
            lower_length = local_reach.length()
        if asymmetric_grip:
            var socket := Vector3(0.029,-0.021,0.052) if i == 1 else Vector3(-0.027,0.005,-0.074)
            target = skeleton.to_local(grip.to_global(socket))
            var rest_palm := Vector3(side_sign*0.269,0.890,-0.009)
            local_reach = skeleton.get_bone_global_rest(elbow).affine_inverse()*rest_palm
            lower_length = local_reach.length()
        var axis := upper.direction_to(target)
        var upper_length := upper.distance_to(lower)
        var distance := clampf(upper.distance_to(target),0.09,upper_length+lower_length-0.001)
        var along := (upper_length*upper_length-lower_length*lower_length+distance*distance)/(2.0*distance)
        var bend := Vector3(side_sign * 0.3, -1.0, 0.0).slide(axis).normalized()
        var middle := upper + axis * along + bend * sqrt(maxf(0, upper_length * upper_length - along * along))
        _aim(skeleton, shoulder, lower - upper, middle - upper, 1.0 if asymmetric_grip else 0.90)
        var pose := skeleton.get_bone_global_pose(elbow)
        _aim(skeleton, elbow, pose.basis*local_reach, target - pose.origin, 1.0 if asymmetric_grip else 0.90)

# Both poses are sculpted around the prop, in its local frame. The hand
# follows recoil or case inertia without moving the prop or the camera.
func fit_wrist(sk: Skeleton3D, side: String, sign_x: float, shoulder: int, elbow: int) -> void:
    var wrist := sk.find_bone("Wrist" + side)
    var socket := Vector3(sign_x * (grip_size.x * .5 - .039), .024, grip_size.z * .5 + .065)
    if asymmetric_grip:
        socket = Vector3(-.059,-.025,-.002) if sign_x < 0 else Vector3(.065,-.030,.144)
    var prop := sk.global_transform.affine_inverse() * grip.global_transform
    var target := prop * socket
    var a := sk.get_bone_global_pose(shoulder).origin
    var b := sk.get_bone_global_pose(elbow).origin
    var c := sk.get_bone_global_pose(wrist).origin
    var upper := a.distance_to(b)
    var lower := b.distance_to(c)
    var reach := upper + lower
    # Roll the shoulder forward at the end of the sleeve's reach.
    var clavicle := sk.find_bone("Clavicle"+side)
    var pivot := sk.get_bone_global_pose(clavicle).origin
    var advance := clampf((a.distance_to(target)-reach+.018)/.084,0,1)
    _aim(sk,clavicle,a-pivot,target-pivot,advance*(.55 if asymmetric_grip else .72))
    a = sk.get_bone_global_pose(shoulder).origin
    b = sk.get_bone_global_pose(elbow).origin
    var axis := a.direction_to(target)
    var d := clampf(a.distance_to(target), .06, reach-.0001)
    var along := (upper*upper-lower*lower+d*d)/(2*d)
    var pole := Vector3(sign_x*.48,-1,0).slide(axis).normalized()
    var joint := axis*along + pole*sqrt(maxf(0,upper*upper-along*along))
    _aim(sk,shoulder,b-a,joint,1)
    b = sk.get_bone_global_pose(elbow).origin
    c = sk.get_bone_global_pose(wrist).origin
    _aim(sk,elbow,c-b,target-b,1)
    var hand := sk.get_bone_global_pose(wrist)
    hand.basis = prop.basis * Basis(Vector3.RIGHT, PI/2) * sk.get_bone_global_rest(wrist).basis
    sk.set_bone_global_pose(wrist, hand)

func follow_load(sk: Skeleton3D, delta: float) -> void:
    # Follow the low, lagging case with the shoulders. Ease out on release.
    var angles := Vector2.ZERO
    if is_instance_valid(grip) and not asymmetric_grip:
        var at := sk.to_local(grip.global_position)
        angles.x = clampf((1.13-at.y)*2.35,0,.59)
        angles.y = clampf(-at.x*1.35,-.37,.37)
    lean_angles = lean_angles.move_toward(angles,delta*5.0)
    if lean_angles.is_zero_approx(): return
    var spine := sk.find_bone("Spine")
    var neck := sk.find_bone("Neck")
    var lean := Basis(Vector3.UP,lean_angles.y) * Basis(Vector3.RIGHT,-lean_angles.x)
    var torso := sk.get_bone_global_pose(spine)
    torso.basis = lean * torso.basis
    sk.set_bone_global_pose(spine,torso)
    var collar := sk.get_bone_global_pose(neck)
    collar.basis = lean.inverse() * collar.basis
    sk.set_bone_global_pose(neck,collar)
