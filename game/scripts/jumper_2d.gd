extends Node2D
## Stick-figure jumper, drawn in metres with the feet at the origin.

const Jump = preload("res://scripts/jump.gd")
const Pose = Jump.Pose

const SKI := Color(0.85, 0.1, 0.1)
const SUIT := Color(0.1, 0.25, 0.7)
const SKIN := Color(0.95, 0.8, 0.65)
const LEAN_TILT := 0.35        # radians of body tilt at full lean

# Feet, knee, hip, shoulder. The sitting poses are upright in the world
# rather than along the skis.
const POSES := {
	Pose.CROUCH: [Vector2(0, 0), Vector2(0.4, -0.45), Vector2(-0.1, -0.7), Vector2(0.5, -0.95)],
	Pose.STAND: [Vector2(0, 0), Vector2(0.1, -0.5), Vector2(0, -0.95), Vector2(0.1, -1.5)],
	Pose.FLY: [Vector2(0, 0), Vector2(0.25, -0.2), Vector2(0.5, -0.35), Vector2(1.15, -0.6)],
	Pose.FALLEN: [Vector2(0, 0), Vector2(-0.5, -0.1), Vector2(-1.0, -0.15), Vector2(-1.6, -0.2)],
	Pose.SIT: [Vector2(0, 0), Vector2(0.2, -0.5), Vector2(-0.4, -0.8), Vector2(-0.3, -1.35)],
	Pose.CHEER: [Vector2(0, 0), Vector2(0.2, -0.5), Vector2(-0.4, -0.8), Vector2(-0.3, -1.35)],
	Pose.CELEBRATE: [Vector2(0, 0), Vector2(0.1, -0.5), Vector2(0, -0.95), Vector2(0.1, -1.5)],
}

var pose := Pose.CROUCH:
	set(value):
		pose = value
		queue_redraw()

## -1 (heels) to 1 (toes); tilts the body so the player sees their balance.
var lean := 0.0:
	set(value):
		lean = value
		queue_redraw()

## Slope under the skis, radians: lets the sitting poses stay upright.
var slope := 0.0

var suit := SUIT


func _draw() -> void:
	var ski_rot := 0.0
	if pose == Pose.FLY:
		ski_rot = -0.15
	elif pose == Pose.FALLEN:
		ski_rot = 0.6
	draw_line(Vector2(-1.0, 0.05).rotated(ski_rot), Vector2(1.4, 0.05).rotated(ski_rot), SKI, 0.12)

	var tilt := 0.0 if pose == Pose.FALLEN else lean * LEAN_TILT
	if pose == Pose.SIT or pose == Pose.CHEER:
		tilt = -slope
	var body := PackedVector2Array()
	for p: Vector2 in POSES[pose]:
		body.append(p.rotated(tilt))
	draw_polyline(body, suit, 0.22)
	draw_circle(body[3] + (body[3] - body[2]).normalized() * 0.22, 0.15, SKIN)
