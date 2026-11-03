extends Node3D
## Low-poly jumper built from capsules: feet at the origin, facing +x, y up.

const Jump = preload("res://scripts/jump.gd")
const Pose = Jump.Pose

const SUIT := Color(0.1, 0.25, 0.7)
const HELMET := Color(0.95, 0.8, 0.1)
const SKI := Color(0.85, 0.1, 0.1)
const LEAN_TILT := 0.35        # radians of body tilt at full lean
const FOOT_Z := 0.12           # half the distance between the feet
const SHOULDER_Z := 0.2
const HAND_Z := 0.3
const V_ANGLE := 0.25          # how far each ski opens in the V, radians

# Side view of the joints (x forward, y up): knee, hip, shoulder, hand
const POSES := {
	Pose.CROUCH: [Vector2(0.4, 0.45), Vector2(-0.1, 0.7), Vector2(0.5, 0.95), Vector2(-0.2, 0.55)],
	Pose.STAND: [Vector2(0.1, 0.5), Vector2(0.0, 0.95), Vector2(0.1, 1.5), Vector2(0.15, 0.85)],
	Pose.FLY: [Vector2(0.25, 0.2), Vector2(0.5, 0.35), Vector2(1.15, 0.6), Vector2(0.55, 0.3)],
	Pose.FALLEN: [Vector2(-0.5, 0.1), Vector2(-1.0, 0.15), Vector2(-1.6, 0.2), Vector2(-1.2, 0.45)],
}

var pose := Pose.CROUCH:
	set(value):
		pose = value
		_apply()

## -1 (heels) to 1 (toes); tilts the body so the player sees their balance.
var lean := 0.0:
	set(value):
		lean = value
		_apply()

var _skis: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _thighs: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _torso: MeshInstance3D
var _head: MeshInstance3D


func _init() -> void:
	var ski_box := BoxMesh.new()
	ski_box.size = Vector3(2.4, 0.04, 0.1)
	for i in 2:
		_skis.append(_part(ski_box, SKI))
		_shins.append(_part(_limb(0.09), SUIT))
		_thighs.append(_part(_limb(0.11), SUIT))
		_arms.append(_part(_limb(0.07), SUIT))
	_torso = _part(_limb(0.16), SUIT)
	var ball := SphereMesh.new()
	ball.radius = 0.14
	ball.height = 0.28
	_head = _part(ball, HELMET)
	_apply()


func _apply() -> void:
	if _torso == null:
		return
	var tilt := 0.0 if pose == Pose.FALLEN else lean * LEAN_TILT
	var joints: Array = POSES[pose]
	var knee: Vector2 = joints[0].rotated(-tilt)
	var hip: Vector2 = joints[1].rotated(-tilt)
	var shoulder: Vector2 = joints[2].rotated(-tilt)
	var hand: Vector2 = joints[3].rotated(-tilt)

	var yaw := 0.0
	var pitch := 0.0
	if pose == Pose.FLY:
		yaw = V_ANGLE
		pitch = 0.15
	elif pose == Pose.FALLEN:
		yaw = 0.7

	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var z := side * FOOT_Z
		# Skis pivot at the feet; in the V their tips open outwards.
		var ski := Basis(Vector3.UP, -side * yaw) * Basis(Vector3.BACK, pitch)
		_skis[i].transform = Transform3D(ski, Vector3(0, 0.02, z) + ski * Vector3(0.2, 0, 0))
		_place(_shins[i], Vector3(0, 0.05, z), _at(knee, z))
		_place(_thighs[i], _at(knee, z), _at(hip, z * 0.8))
		_place(_arms[i], _at(shoulder, side * SHOULDER_Z), _at(hand, side * HAND_Z))
	_place(_torso, _at(hip, 0.0), _at(shoulder, 0.0))
	_head.position = _at(shoulder + (shoulder - hip).normalized() * 0.25, 0.0)


func _at(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


## Stretches a unit-length capsule from a to b.
func _place(part: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	var turn := Basis(Quaternion(Vector3.UP, d / length))
	part.transform = Transform3D(turn * Basis.from_scale(Vector3(1, length, 1)), (a + b) * 0.5)


func _limb(radius: float) -> CapsuleMesh:
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = 1.0
	capsule.radial_segments = 8
	capsule.rings = 2
	return capsule


func _part(mesh: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	add_child(part)
	return part
