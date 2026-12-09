extends Node3D
## Chunky, big-headed kid jumper: a round head with a helmet, goggles pushed
## up on it, big shiny eyes and freckles; a short body in a puffy jacket,
## mittens, boots and skis. Everything they wear but the white boots is a
## shade of the player's color, so each player is easy to spot.
## Feet at the origin, facing +x, y up. The winner celebrates: hopping on
## their skis, arms pumping overhead, under a fountain of confetti.

const Jump = preload("res://scripts/jump.gd")
const Pose = Jump.Pose

const SKIN := Color(0.98, 0.83, 0.7)
const HAIR := Color(0.95, 0.45, 0.15)
const FRECKLE := Color(0.88, 0.42, 0.2)
const EYE := Color(0.04, 0.04, 0.06)
const BOOT := Color(0.96, 0.97, 1.0)

const BODY_SCALE := 0.72       # a short body under a big head
const HEAD_R := 0.3            # the head is designed at this size...
const HEAD_SCALE := 1.25       # ...and drawn this much bigger
const LEAN_TILT := 0.35        # radians of body tilt at full lean
const FOOT_Z := 0.14           # half the distance between the feet
const SHOULDER_Z := 0.22
const HAND_Z := 0.32
const CHEER_HAND_Z := 0.42
const V_ANGLE := 0.25          # how far each ski opens in the V, radians
const HOP_M := 0.35            # how high the winner hops
const HOP_SPEED := 5.5         # hops are PI / HOP_SPEED seconds apart
const CONFETTI := [Color(1.0, 0.3, 0.45), Color(1.0, 0.75, 0.2), Color(0.3, 0.85, 0.45), Color(0.25, 0.6, 1.0), Color(0.75, 0.4, 1.0)]

const _SEAT := Vector2(-0.4, 0.8)
## Where the hips rest on the start bar, from the feet: level and plumb, not
## along the slope. The start bar is built here.
const SEAT_HIP := _SEAT * BODY_SCALE

# Side view of the joints (x forward, y up), before BODY_SCALE: knee, hip,
# shoulder, hand. The sitting poses are upright in the world rather than
# along the skis.
const POSES := {
	Pose.CROUCH: [Vector2(0.4, 0.45), Vector2(-0.1, 0.7), Vector2(0.5, 0.95), Vector2(-0.2, 0.55)],
	Pose.STAND: [Vector2(0.1, 0.5), Vector2(0.0, 0.95), Vector2(0.1, 1.5), Vector2(0.15, 0.85)],
	Pose.FLY: [Vector2(0.25, 0.2), Vector2(0.5, 0.35), Vector2(1.15, 0.6), Vector2(0.55, 0.3)],
	Pose.FALLEN: [Vector2(-0.5, 0.1), Vector2(-1.0, 0.15), Vector2(-1.6, 0.2), Vector2(-1.2, 0.45)],
	Pose.SIT: [Vector2(0.2, 0.5), _SEAT, Vector2(-0.3, 1.35), Vector2(0.05, 0.75)],
	Pose.CHEER: [Vector2(0.2, 0.5), _SEAT, Vector2(-0.3, 1.35), Vector2(-0.2, 2.0)],
	Pose.CELEBRATE: [Vector2(0.08, 0.5), Vector2(0.0, 0.95), Vector2(0.02, 1.5), Vector2(0.1, 2.15)],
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

## Slope under the skis, radians: lets the sitting poses stay upright.
var slope := 0.0

## How high the jumper is off the snow while celebrating: the view lifts it.
var hop := 0.0

var _time := 0.0               # drives the fidgeting and cheering

var _skis: Array[Node3D] = []
var _boots: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _thighs: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _mittens: Array[MeshInstance3D] = []
var _torso: MeshInstance3D
var _stripe: MeshInstance3D
var _head: Node3D
var _confetti: CPUParticles3D


func _init(suit := Color(0.2, 0.55, 0.9)) -> void:
	var trim := suit.darkened(0.35)          # ear guards, goggle strap and frame
	var pants := suit.darkened(0.45)
	for i in 2:
		_skis.append(_build_ski(suit.darkened(0.15)))
		_boots.append(_part(_box(Vector3(0.34, 0.18, 0.17)), BOOT))
		_shins.append(_part(_limb(0.1), pants))
		_thighs.append(_part(_limb(0.115), pants))
		_arms.append(_part(_limb(0.09), suit))
		_mittens.append(_part(_ball(0.085), suit.darkened(0.2)))
	_torso = _part(_limb(0.2), suit)
	_stripe = _part(_limb(0.215), suit.lightened(0.55))
	_head = _build_head(suit, trim)
	_confetti = _build_confetti()
	_apply()


func _process(delta: float) -> void:
	if pose == Pose.SIT or pose == Pose.CHEER or pose == Pose.CELEBRATE:
		_time += delta
		_apply()


func _apply() -> void:
	if _head == null:
		return
	var seated := pose == Pose.SIT or pose == Pose.CHEER
	var tilt := 0.0 if pose == Pose.FALLEN else lean * LEAN_TILT
	if seated:
		tilt = -slope
	var joints: Array = POSES[pose]
	var knee: Vector2 = joints[0] * BODY_SCALE
	var hip: Vector2 = joints[1] * BODY_SCALE
	var shoulder: Vector2 = joints[2] * BODY_SCALE
	var hand: Vector2 = joints[3] * BODY_SCALE
	var hands := [hand, hand]
	hop = 0.0
	if pose == Pose.SIT:
		shoulder.x += sin(_time * 1.7) * 0.04         # idle sway
	elif pose == Pose.CHEER:
		hand.y += absf(sin(_time * 7.0)) * 0.15       # waving arms
		hands = [hand, hand]
	elif pose == Pose.CELEBRATE:
		# Hop, landing with bent knees, each arm pumping in turn
		var up := absf(sin(_time * HOP_SPEED))
		hop = HOP_M * up
		var squat := (1.0 - up) * (1.0 - up) * 0.12
		knee.x += squat
		hip.y -= squat
		shoulder.y -= squat
		hand.y -= squat
		for i in 2:
			hands[i] = hand + Vector2(0, 0.1 * sin(_time * HOP_SPEED * 2.0 + PI * i))
	_confetti.emitting = pose == Pose.CELEBRATE
	knee = knee.rotated(-tilt)
	hip = hip.rotated(-tilt)
	shoulder = shoulder.rotated(-tilt)
	for i in 2:
		hands[i] = (hands[i] as Vector2).rotated(-tilt)
	var hand_z := CHEER_HAND_Z if pose == Pose.CHEER or pose == Pose.CELEBRATE else HAND_Z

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
		# Skis pivot at the feet, with the boots on them; in the V their tips
		# open outwards.
		var ski := Basis(Vector3.UP, -side * yaw) * Basis(Vector3.BACK, pitch)
		_skis[i].transform = Transform3D(ski, Vector3(0, 0.02, z))
		_boots[i].transform = Transform3D(ski, Vector3(0, 0.02, z) + ski * Vector3(0.03, 0.11, 0))
		_place(_shins[i], Vector3(0, 0.16, z), _at(knee, z))
		_place(_thighs[i], _at(knee, z), _at(hip, z * 0.8))
		_place(_arms[i], _at(shoulder, side * SHOULDER_Z), _at(hands[i], side * hand_z))
		_mittens[i].position = _at(hands[i], side * hand_z)
	_place(_torso, _at(hip, 0.0), _at(shoulder, 0.0))
	_place(_stripe, _at(hip.lerp(shoulder, 0.55), 0.0), _at(hip.lerp(shoulder, 0.8), 0.0))

	# The head sits on the shoulders and turns half as much as the body, so
	# the face keeps looking ahead even lying flat in the air.
	var up := (shoulder - hip).normalized()
	_head.position = _at(shoulder + up * HEAD_R * HEAD_SCALE * 0.85, 0.0)
	_head.rotation = Vector3(0, 0, -0.5 * atan2(up.x, up.y))


## Round head, facing +x: skin, helmet tipped back, ear guards, goggles on
## the helmet with a shiny lens, eyes with a shine, nose, freckles, a tuft of
## hair under the helmet.
func _build_head(helmet_color: Color, trim: Color) -> Node3D:
	var head := Node3D.new()
	head.scale = Vector3.ONE * HEAD_SCALE
	add_child(head)
	_part(_ball(HEAD_R), SKIN, head).scale = Vector3(1, 0.92, 1)

	var cap := SphereMesh.new()
	cap.radius = HEAD_R + 0.025
	cap.height = HEAD_R + 0.025          # equal to the radius: a hemisphere
	cap.is_hemisphere = true
	var helmet := _part(cap, helmet_color, head)
	helmet.position.y = 0.02
	helmet.rotation.z = 0.35                  # front rim up, clear of the eyes
	for side in [-1.0, 1.0]:
		var guard := _part(_ball(0.11), trim, head)
		guard.position = Vector3(-0.02, -0.02, side * HEAD_R)
		guard.scale = Vector3(1, 1, 0.45)

	var strap := TorusMesh.new()
	strap.inner_radius = HEAD_R + 0.015
	strap.outer_radius = HEAD_R + 0.05
	strap.rings = 24
	strap.ring_segments = 6
	_part(strap, trim, head).transform = Transform3D(Basis(Vector3.BACK, 0.6), Vector3(0, 0.02, 0))
	var frame := _part(_box(Vector3(0.05, 0.15, 0.44)), trim, head)
	frame.transform = Transform3D(Basis(Vector3.BACK, 0.6), Vector3(0.275, 0.21, 0))
	var lens := _part(_box(Vector3(0.05, 0.12, 0.4)), Color.WHITE, head)
	lens.transform = Transform3D(Basis(Vector3.BACK, 0.6), Vector3(0.29, 0.22, 0))
	lens.material_override = _lens(helmet_color)

	for side in [-1.0, 1.0]:
		var eye := _part(_ball(0.075), EYE, head)
		eye.position = Vector3(0.26, -0.02, side * 0.12)
		eye.scale = Vector3(0.55, 1.1, 1.0)
		eye.material_override.roughness = 0.1
		var shine := _part(_ball(0.022), Color.WHITE, head)
		shine.position = Vector3(0.296, 0.02, side * 0.1)
		shine.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for f in [Vector2(-0.1, 0.13), Vector2(-0.125, 0.165), Vector2(-0.09, 0.19)]:
			var x := sqrt(maxf(HEAD_R * HEAD_R - pow(f.x / 0.92, 2) - f.y * f.y, 0.0))
			_part(_ball(0.016), FRECKLE, head).position = Vector3(x, f.x, side * f.y)
	_part(_ball(0.04), SKIN, head).position = Vector3(0.3, -0.08, 0)
	var tuft := _part(_ball(0.09), HAIR, head)
	tuft.position = Vector3(0.21, 0.13, 0.05)
	tuft.scale = Vector3(0.6, 0.5, 1.2)
	return head


## A fountain of paper bits above the head, left behind in the air as the
## jumper moves. Off until they win.
func _build_confetti() -> CPUParticles3D:
	var paper := QuadMesh.new()
	paper.size = Vector2(0.14, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.material = m
	var colors := Gradient.new()   # each bit of paper picks one of these
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	colors.colors = PackedColorArray(CONFETTI)

	var c := CPUParticles3D.new()
	c.mesh = paper
	c.emitting = false
	c.amount = 120
	c.lifetime = 2.5
	c.local_coords = false
	c.position = Vector3(0, 1.9, 0)
	c.direction = Vector3.UP
	c.spread = 35.0
	c.initial_velocity_min = 3.5
	c.initial_velocity_max = 6.0
	c.gravity = Vector3(0, -4.0, 0)
	c.damping_min = 1.0
	c.damping_max = 2.0
	c.angle_min = 0.0
	c.angle_max = 360.0
	c.angular_velocity_min = -360.0
	c.angular_velocity_max = 360.0
	c.color_initial_ramp = colors
	add_child(c)
	return c


## Ski with a turned-up tip; its pivot is under the boot.
func _build_ski(color: Color) -> Node3D:
	var ski := Node3D.new()
	add_child(ski)
	_part(_box(Vector3(2.0, 0.04, 0.11)), color, ski).position.x = 0.15
	var tip := _part(_box(Vector3(0.25, 0.04, 0.11)), color, ski)
	tip.position = Vector3(1.25, 0.05, 0)
	tip.rotation.z = 0.45
	return ski


## Goggle lens shading from light to lighter shades of the player's color.
func _lens(color: Color) -> StandardMaterial3D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([color.lightened(0.75), color.lightened(0.35),
			color.lightened(0.5), color.lightened(0.8)])
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)          # top to bottom
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # shiny, always bright
	return m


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
	capsule.radial_segments = 10
	capsule.rings = 3
	return capsule


func _ball(radius: float) -> SphereMesh:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	return ball


func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _part(mesh: Mesh, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	(parent if parent else self).add_child(part)
	return part
