extends Node3D
## 3D view of the jump, with a camera that follows like the Wii Fit one:
## behind the jumper down the in-run, swinging to the side in the air.

const Jump = preload("res://scripts/jump.gd")
const Hill3D = preload("res://scripts/hill_3d.gd")
const HillDetails = preload("res://scripts/hill_details.gd")
const Jumper3D = preload("res://scripts/jumper_3d.gd")
const Hud = preload("res://scripts/hud.gd")

const SHADOWS := true          # turn off if the Pi struggles
const CAMERA_SMOOTH := 2.5     # higher = camera reaches its new spot faster

var jump: Jump
var jumper: Jumper3D
var camera: Camera3D
var hud: Hud

# The camera's offset from the jumper and where it looks, smoothed so it
# swings between shots instead of cutting.
var cam_offset := Vector3.ZERO
var look_offset := Vector3.ZERO


func _ready() -> void:
	jump = Jump.new()
	add_child(jump)
	var hill := Hill3D.new()
	hill.profile = jump.hill
	add_child(hill)
	var details := HillDetails.new()
	details.hill = hill
	add_child(details)
	jumper = Jumper3D.new()
	add_child(jumper)
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.far = 3000.0
	add_child(camera)
	_add_world()
	hud = Hud.new()
	add_child(hud)
	jump.run_reset.connect(_snap_camera)
	_snap_camera()


func _process(delta: float) -> void:
	var feet := Hill3D.to_3d(jump.pos)
	jumper.position = feet
	jumper.rotation = Vector3(0, 0, -jump.angle)
	jumper.pose = jump.pose
	jumper.lean = jump.lean

	var k := 1.0 - exp(-CAMERA_SMOOTH * delta)
	cam_offset = cam_offset.lerp(_camera_offset(), k)
	look_offset = look_offset.lerp(_look_offset(), k)
	_place_camera(feet)
	hud.refresh(jump)


func _camera_offset() -> Vector3:
	match jump.state:
		Jump.State.FLIGHT:
			return Vector3(-9, 1.5, 7.5)   # level with the jumper, so the drop shows
		Jump.State.LANDED:
			return Vector3(-4, 3, 12)
	# Behind and above, in the frame of the slope
	var a := jump.angle
	var uphill := Vector3(-cos(a), sin(a), 0)
	var up := Vector3(sin(a), cos(a), 0)
	return uphill * 6.0 + up * 2.2


func _look_offset() -> Vector3:
	match jump.state:
		Jump.State.FLIGHT:
			return Hill3D.to_3d(jump.vel * 0.12) + Vector3(0, 0.8, 0)
		Jump.State.LANDED:
			return Vector3(0, 0.8, 0)
	var a := jump.angle
	return Vector3(cos(a), -sin(a), 0) * 10.0 + Vector3(0, 0.8, 0)


func _place_camera(feet: Vector3) -> void:
	camera.position = feet + cam_offset
	camera.look_at(feet + look_offset)


func _snap_camera() -> void:
	cam_offset = _camera_offset()
	look_offset = _look_offset()
	_place_camera(Hill3D.to_3d(jump.pos))


func _add_world() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.25, 0.5, 0.85)
	sky_material.sky_horizon_color = Color(0.75, 0.85, 0.95)
	sky_material.ground_horizon_color = Color(0.75, 0.85, 0.95)
	sky_material.ground_bottom_color = Color(0.6, 0.65, 0.7)
	var sky := Sky.new()
	sky.sky_material = sky_material

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.86, 0.95)
	env.fog_density = 0.0008
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -17, 0)   # low, from the side: shades the slopes
	sun.light_energy = 1.0
	sun.shadow_enabled = SHADOWS
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)
