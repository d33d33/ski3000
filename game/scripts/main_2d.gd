extends Node2D
## Side view of the jump: flat and cheap, handy for debugging or a slow Pi.

const Jump = preload("res://scripts/jump.gd")
const Hill2D = preload("res://scripts/hill_2d.gd")
const Jumper2D = preload("res://scripts/jumper_2d.gd")
const Hud = preload("res://scripts/hud.gd")

var jump: Jump
var jumper: Jumper2D
var camera: Camera2D
var hud: Hud


func _ready() -> void:
	jump = Jump.new()
	add_child(jump)
	var hill := Hill2D.new()
	hill.profile = jump.hill
	add_child(hill)
	jumper = Jumper2D.new()
	add_child(jumper)
	camera = Camera2D.new()
	camera.zoom = Vector2(9, 9)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)
	hud = Hud.new()
	add_child(hud)
	jump.run_reset.connect(_snap_camera)
	_snap_camera()


func _process(_delta: float) -> void:
	jumper.position = jump.pos
	jumper.rotation = jump.angle
	jumper.pose = jump.pose
	jumper.lean = jump.lean
	jumper.slope = jump.angle
	camera.position = _camera_target()
	hud.refresh(jump)


func _camera_target() -> Vector2:
	return jump.pos + Vector2(10, 2)


func _snap_camera() -> void:
	camera.position = _camera_target()
	camera.reset_smoothing()
