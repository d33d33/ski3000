extends Node2D
## Side view of the race: flat and cheap, handy for debugging or a slow Pi.
## The camera follows everyone in the air, then the winner down to the finish.

const Race = preload("res://scripts/race.gd")
const Hill2D = preload("res://scripts/hill_2d.gd")
const Jumper2D = preload("res://scripts/jumper_2d.gd")
const Hud = preload("res://scripts/hud.gd")

var race: Race
var jumpers: Array[Jumper2D] = []
var camera: Camera2D
var hud: Hud


func _ready() -> void:
	race = Race.new()
	add_child(race)
	var hill := Hill2D.new()
	hill.profile = race.hill
	add_child(hill)
	for i in Race.PLAYERS:
		var jumper := Jumper2D.new()
		jumper.suit = Race.COLORS[i]
		jumpers.append(jumper)
		add_child(jumper)
	camera = Camera2D.new()
	camera.zoom = Vector2(9, 9)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)
	hud = Hud.new()
	add_child(hud)
	race.run_reset.connect(_snap_camera)
	_snap_camera()


func _process(_delta: float) -> void:
	for i in jumpers.size():
		var jump := race.jumps[i]
		var jumper := jumpers[i]
		jumper.visible = jump.is_present() or jump.is_racing()
		jumper.position = jump.pos
		jumper.rotation = jump.angle
		jumper.pose = jump.pose
		jumper.lean = jump.lean
		jumper.slope = jump.angle
	camera.position = _camera_target()
	hud.refresh(race)


func _camera_target() -> Vector2:
	return Race.middle(race.camera_group()) + Vector2(10, 2)


func _snap_camera() -> void:
	camera.position = _camera_target()
	camera.reset_smoothing()
