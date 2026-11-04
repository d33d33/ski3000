extends Node3D
## 3D view of the race, with a camera that moves like the Wii Fit one:
## facing the jumpers on the start bar, a quarter turn round them once
## everyone is ready, then a cut to behind them for the in-run, and in the
## air swinging to the side of whoever is flying furthest.

const Race = preload("res://scripts/race.gd")
const Jump = preload("res://scripts/jump.gd")
const Hill3D = preload("res://scripts/hill_3d.gd")
const HillDetails = preload("res://scripts/hill_details.gd")
const Jumper3D = preload("res://scripts/jumper_3d.gd")
const Hud = preload("res://scripts/hud.gd")

const SHADOWS := true          # turn off if the Pi struggles
const CAMERA_SMOOTH := 2.5     # higher = camera reaches its new spot faster
const FOCUS_SMOOTH := 4.0      # how fast the camera moves over to a new leader
const ORBIT_S := 1.2           # time for the quarter turn round the jumpers
const FRONT_M := 7.0           # how far down the ramp the front view stands
const ORBIT_LIFT := 1.0        # the camera rises this much over the quarter turn
const CLEARANCE := 3.0         # the camera never gets closer to the snow than this
const SETTLE := 1.5            # how fast it eases back down once the snow drops away

var race: Race
var hill: Hill3D
var details: HillDetails
var jumpers: Array[Jumper3D] = []
var camera: Camera3D
var hud: Hud

# The camera follows one jumper (the leader), between the lanes. Its offset
# from them and where it looks are smoothed so it swings between shots
# instead of cutting, and a change of leader slides over too.
var focus: Jump
var focus_blend := Vector3.ZERO
var cam_offset := Vector3.ZERO
var look_offset := Vector3.ZERO
var orbit := 0.0               # 0 facing the jumpers, 1 a quarter turn round: then cut
var lift := 0.0                # extra height keeping the camera above the snow


func _ready() -> void:
	race = Race.new()
	add_child(race)
	hill = Hill3D.new()
	hill.profile = race.hill
	add_child(hill)
	details = HillDetails.new()
	details.hill = hill
	add_child(details)
	for i in Race.PLAYERS:
		var jumper := Jumper3D.new(Race.COLORS[i])
		jumpers.append(jumper)
		add_child(jumper)
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.far = 3000.0
	add_child(camera)
	_add_world()
	hud = Hud.new()
	add_child(hud)
	race.run_reset.connect(_snap_camera)
	_snap_camera()


func _process(delta: float) -> void:
	for i in jumpers.size():
		var jump := race.jumps[i]
		var jumper := jumpers[i]
		jumper.visible = jump.is_present() or jump.is_racing()
		jumper.position = Hill3D.to_3d(jump.pos, Hill3D.lane_z(i))
		jumper.rotation = Vector3(0, 0, -jump.angle)
		jumper.pose = jump.pose
		jumper.lean = jump.lean
		jumper.slope = jump.angle

	var leader := race.leader()
	if leader != focus:
		focus_blend += _focus_point() - Hill3D.to_3d(leader.pos)
		focus = leader
	focus_blend = focus_blend.lerp(Vector3.ZERO, 1.0 - exp(-FOCUS_SMOOTH * delta))

	# Once everyone is ready, start circling. After the quarter turn the
	# camera cuts to behind the jumpers, and the start house, which would be
	# in the way there, is hidden until the next run.
	if race.phase == Race.Phase.GATHER:
		orbit = 0.0
	else:
		orbit = minf(orbit + delta / ORBIT_S, 1.0)
	details.start_house.visible = orbit < 1.0

	var k := 1.0 - exp(-CAMERA_SMOOTH * delta)
	if _at_start():
		k = 1.0                    # the orbit is smooth already, and the cut is a cut
	cam_offset = cam_offset.lerp(_camera_offset(), k)
	look_offset = look_offset.lerp(_look_offset(), k)
	_place_camera(delta)
	hud.refresh(race)


## Where the camera is centred: the leader's feet, between the lanes.
func _focus_point() -> Vector3:
	return Hill3D.to_3d(focus.pos) + focus_blend


func _camera_offset() -> Vector3:
	match focus.state:
		Jump.State.FLIGHT:
			return Vector3(-6, 3, 9)     # about level with the jumper, so the drop shows
		Jump.State.LANDED:
			return Vector3(-6, 5, 12)
	var a := focus.angle
	var downhill := Vector3(cos(a), -sin(a), 0)
	var up := Vector3(sin(a), cos(a), 0)
	if _circling():
		# Facing the jumpers on the bar, then round to their left
		var turn := PI * 0.5 * smoothstep(0.0, 1.0, orbit)
		var around := downhill * cos(turn) + Vector3.BACK * sin(turn)
		return around * FRONT_M + up * (2.2 + ORBIT_LIFT * sin(turn))
	# Behind and above, in the frame of the slope
	return -downhill * 6.0 + up * 2.2


func _look_offset() -> Vector3:
	match focus.state:
		Jump.State.FLIGHT:
			return Hill3D.to_3d(focus.vel * 0.12) + Vector3(0, 0.8, 0)
		Jump.State.LANDED:
			return Vector3(0, 0.8, 0)
	var a := focus.angle
	if _circling():
		return Vector3(Jumper3D.SEAT_HIP.x, 1.1, 0)   # the sitting jumpers
	return Vector3(cos(a), -sin(a), 0) * 10.0 + Vector3(0, 0.8, 0)


## Still at the top: on the bar or in the countdown.
func _at_start() -> bool:
	return focus.state <= Jump.State.COUNTDOWN


## At the top and not cut to behind the jumpers yet.
func _circling() -> bool:
	return _at_start() and orbit < 1.0


## Puts the camera at its offset, lifted at once if the snow would cover it
## (behind and beside a low jumper the hill is higher), easing back down after.
func _place_camera(delta := 0.0) -> void:
	var at := _focus_point()
	var spot := at + cam_offset
	var need := maxf(hill.height(spot.x, spot.z) + CLEARANCE - spot.y, 0.0)
	lift = need if need > lift else lerpf(lift, need, 1.0 - exp(-SETTLE * delta))
	camera.position = spot + Vector3(0, lift, 0)
	camera.look_at(at + look_offset)


func _snap_camera() -> void:
	focus = race.leader()
	focus_blend = Vector3.ZERO
	orbit = 0.0
	lift = 0.0
	cam_offset = _camera_offset()
	look_offset = _look_offset()
	_place_camera()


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
