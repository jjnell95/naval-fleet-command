extends Node3D
## The figures are posed in metres relative to the moving deck or basket.
## Hands reach for a rail and feet step over it one at a time. Elbows
## and knees are solved from those contact positions rather than a clock.

var body: Node3D
var legs: Array[Array] = []
var arms: Array[Array] = []
var feet: Array[Node3D] = []


func attach(model: Node3D, prefix: String) -> void:
	model.add_child(self)
	for piece: Node3D in model.get_children():
		if String(piece.name).begins_with(prefix):
			piece.reparent(self, false)
	body = find_child(prefix + "Body*", false, false)
	for side: String in ["L", "R"]:
		legs.append([find_child(prefix + "Thigh" + side + "*", false, false), find_child(prefix + "Leg" + side + "*", false, false)])
		arms.append([find_child(prefix + "Arm" + side + "*", false, false), find_child(prefix + "Sleeve" + side + "*", false, false)])
		feet.append(find_child(prefix + "Foot" + side + "*", false, false))


static func _bone(node: Node3D, start: Vector3, end: Vector3, length: float) -> void:
	var axis := end - start
	var pose := Basis(Quaternion(Vector3.DOWN, axis.normalized()))
	node.transform = Transform3D(pose.scaled_local(Vector3(1, axis.length() / length, 1)), start)


## Two rigid lengths meet on a circle. The bend vector selects the
## forward knee or the backward elbow on that circle.
static func _bend(pair: Array, start: Vector3, end: Vector3, bend: Vector3, upper: float, lower: float) -> void:
	var axis := start.direction_to(end)
	var length := clampf(start.distance_to(end), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var along := (upper * upper - lower * lower + length * length) / (2.0 * length)
	var out := sqrt(maxf(0.0, upper * upper - along * along))
	var joint := start + axis * along + bend.slide(axis).normalized() * out
	_bone(pair[0], start, joint, upper)
	_bone(pair[1], joint, start + axis * length, lower)


func _limbs(i: int, ankle: Vector3, hand: Vector3, toe := 0.0) -> void:
	var s := float(2 * i - 1)
	feet[i].transform = Transform3D(Basis(Vector3.BACK, toe), ankle)
	_bend(legs[i], body.position + Vector3(0, 0, s * 0.107), ankle, Vector3(1, 0.2, 0.12 * s), 0.437, 0.420)
	_bend(arms[i], body.transform * Vector3(0.016, 0.473, s * 0.197), hand, Vector3(-0.53, -1, 0.49 * s), 0.322, 0.306)


func guide(axes: Basis, spot: Vector3, phase: float) -> void:
	var reach := smoothstep(0.18, 0.32, phase) * (1.0 - smoothstep(0.50, 0.59, phase))
	transform = Transform3D(axes.rotated(axes.y, 2.68), spot + axes * Vector3(1.18, 0.0, 0.36))
	body.transform = Transform3D(Basis(Vector3.BACK, -0.12 - 0.78 * reach), Vector3(-0.086 * reach, 0.914 - 0.282 * reach, 0.0))
	_limbs(0, Vector3(0.075, 0.097, -0.17), Vector3(0.14, 0.818, -0.241).lerp(Vector3(0.466, 0.605, -0.196), reach))
	_limbs(1, Vector3(-0.12, 0.097, 0.177), Vector3(0.30, 1.32, 0.21).lerp(Vector3(0.553, 0.605, 0.191), reach))


## Reverse the step into the basket when crossing the cabin sill. Keep
## the soles on the deck, pan or sill outside the two short stepping arcs.
func board(load_pose: Transform3D, phase: float) -> void:
	var entering := phase < 0.55
	var move := smoothstep(0.29, 0.545, phase) if entering else 1.0 - smoothstep(0.86, 1.0, phase)
	var shift := smoothstep(0.05, 0.83, move)
	var sit := smoothstep(0.66, 1.0, move)
	var bend := sin(move * PI)
	var floor_y := 0.0 if entering else 0.36
	transform = load_pose
	# Wait by the circle while the empty basket comes down.
	var hip := Vector3(-0.24 - 0.156 * sit, 0.919 + 0.096 * shift - 0.698 * sit - 0.156 * bend, -0.914 * (1.0 - shift))
	hip.y += floor_y * (1.0 - shift)
	body.transform = Transform3D(Basis(Vector3.BACK, -0.072 - 0.507 * bend), hip)
	for i in 2:
		var side := float(i * 2 - 1)
		var step := smoothstep(0.00, 0.52, move) if i == 1 else smoothstep(0.32, 0.83, move)
		var ankle := Vector3(-0.136, 0.097 + lerpf(floor_y, 0.098, step), side * 0.136 - (1.0 - step) * 0.914)
		ankle.y += sin(step * PI) * 0.719
		ankle.x += 0.512 * sit
		var hand := hip + Vector3(0.224, -0.054, side * 0.254)
		hand = hand.lerp(Vector3(0.132, 0.60, -0.409), (0.89 if i == 1 else 0.49) * bend)
		hand = hand.lerp(Vector3(-0.028, 0.602, side * 0.128), sit)
		_limbs(i, ankle, hand, sit * 0.732)
