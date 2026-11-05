extends Node3D
## 3D view of the race, with a camera that moves like the Wii Fit one:
## facing the jumpers on the start bar, a quarter turn round them once
## everyone is ready, then a cut to behind them for the in-run, and in the
## air swinging to the side, pulled back far enough to keep every jumper
## still flying in the frame. Once the last one lands it follows the winner
## down to the finish, then swings round in front of them as they celebrate.

const Race = preload("res://scripts/race.gd")
const Jump = preload("res://scripts/jump.gd")
const Hill3D = preload("res://scripts/hill_3d.gd")
const HillDetails = preload("res://scripts/hill_details.gd")
const Jumper3D = preload("res://scripts/jumper_3d.gd")
const Hud = preload("res://scripts/hud.gd")

const SHADOWS := true          # turn off if the Pi struggles
const CAMERA_SMOOTH := 2.5     # higher = camera reaches its new spot faster
const FOCUS_SMOOTH := 2.0      # how fast the camera moves over when the group changes
const FRAME_FILL := 0.75       # the group stays inside this share of the screen, from the middle
const ZOOM_OUT := 5.0          # pulls back quickly so nobody leaves the frame
const ZOOM_IN := 1.2           # and comes back in gently when the group shrinks
const MAX_ZOOM := 6.0          # the furthest it pulls back, times the usual distance
const ORBIT_S := 1.2           # time for the quarter turn round the jumpers
const FRONT_M := 7.0           # how far down the ramp the front view stands
const ORBIT_LIFT := 1.0        # the camera rises this much over the quarter turn
const CLEARANCE := 3.0         # the camera never gets closer to the snow than this
const SETTLE := 1.5            # how fast it eases back down once the snow drops away
const TURN_SPEED := 3.0        # how fast a celebrating winner turns to face the camera
const PODIUM := Vector3(5.5, 1.6, 2.2)   # the celebration shot: ahead of the winner, off to their side

var race: Race
var hill: Hill3D
var details: HillDetails
var jumpers: Array[Jumper3D] = []
var camera: Camera3D
var hud: Hud

# The camera follows a group of jumpers (Race.camera_group), centred between
# them and between the lanes. Its offset from them and where it looks are
# smoothed so it swings between shots instead of cutting, and when the group
# changes (someone lands, then the winner) the centre slides over too.
var group: Array = []
var focus_blend := Vector3.ZERO
var cam_offset := Vector3.ZERO
var look_offset := Vector3.ZERO
var orbit := 0.0               # 0 facing the jumpers, 1 a quarter turn round: then cut
var lift := 0.0                # extra height keeping the camera above the snow
var zoom := 1.0                # how many times further back than usual
var turns: Array[float] = []   # each jumper's turn round, radians: winners face the camera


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
		turns.append(0.0)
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
		jumper.position = Hill3D.to_3d(jump.pos, Hill3D.lane_z(i)) + Vector3(0, jumper.hop, 0)
		var facing := 0.0
		if jump.pose == Jump.Pose.CELEBRATE:
			var to_camera := camera.position - jumper.position
			facing = atan2(-to_camera.z, to_camera.x)
		turns[i] = lerp_angle(turns[i], facing, 1.0 - exp(-TURN_SPEED * delta))
		jumper.rotation = Vector3(0, turns[i], -jump.angle)
		jumper.pose = jump.pose
		jumper.lean = jump.lean
		jumper.slope = jump.angle

	var new_group := race.camera_group()
	if new_group != group:
		var before := _focus_point()
		group = new_group
		focus_blend = before - _group_point()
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
	var wanted := _zoom()
	zoom = lerpf(zoom, wanted, 1.0 - exp(-(ZOOM_OUT if wanted > zoom else ZOOM_IN) * delta))
	_place_camera(delta)
	hud.refresh(race)


## Where the camera is centred: between the group's feet and the lanes.
func _focus_point() -> Vector3:
	return _group_point() + focus_blend


func _group_point() -> Vector3:
	return Hill3D.to_3d(Race.middle(group))


## What the group is doing: flying if anyone is, else what they all do
## (they start together, and nobody who has landed stays in the group
## while others are still going).
func _shot() -> Jump.State:
	for jump: Jump in group:
		if jump.state == Jump.State.FLIGHT:
			return Jump.State.FLIGHT
	return group[0].state


## How much further back than usual the camera should stand so every
## jumper in the group fits in the frame: the smallest zoom that does, found
## by trying where each of them would land on screen.
func _zoom() -> float:
	if _at_start() or group.size() < 2 or _fits(1.0):
		return 1.0
	if not _fits(MAX_ZOOM):
		return MAX_ZOOM
	var low := 1.0
	var high := MAX_ZOOM
	for i in 10:
		var mid := (low + high) * 0.5
		if _fits(mid):
			high = mid
		else:
			low = mid
	return high


## Whether the whole group shows with the camera pulled back `z` times.
func _fits(z: float) -> bool:
	var at := _focus_point()
	var eye := at + cam_offset * z + Vector3(0, lift, 0)
	var view := Basis.looking_at(at + look_offset - eye).inverse()
	var tan_v := tan(deg_to_rad(camera.fov * 0.5))
	var size := get_viewport().get_visible_rect().size
	var tan_h := tan_v * size.x / size.y
	for jump: Jump in group:
		var body := Hill3D.to_3d(jump.pos, Hill3D.lane_z(jump.player - 1)) + Vector3(0, 0.8, 0)
		var p := view * (body - eye)
		if p.z > -1.0 or absf(p.x / -p.z) > tan_h * FRAME_FILL \
				or absf(p.y / -p.z) > tan_v * FRAME_FILL:
			return false
	return true


func _camera_offset() -> Vector3:
	match _shot():
		Jump.State.FLIGHT:
			return Vector3(-6, 3, 9)     # about level with the jumper, so the drop shows
		Jump.State.LANDED:
			if _celebrating():
				var lane := Hill3D.lane_z(group[0].player - 1)
				return Vector3(PODIUM.x, PODIUM.y, lane + signf(lane) * PODIUM.z)
			return Vector3(-6, 5, 12)
	var a := _angle()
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
	match _shot():
		Jump.State.FLIGHT:
			var vel := Vector2.ZERO
			var flying := group.filter(func(j): return j.state == Jump.State.FLIGHT)
			for jump: Jump in flying:
				vel += jump.vel
			return Hill3D.to_3d(vel / flying.size() * 0.12) + Vector3(0, 0.8, 0)
		Jump.State.LANDED:
			if _celebrating():
				return Vector3(0, 1.1, Hill3D.lane_z(group[0].player - 1))
			return Vector3(0, 0.8, 0)
	var a := _angle()
	if _circling():
		return Vector3(Jumper3D.SEAT_HIP.x, 1.1, 0)   # the sitting jumpers
	return Vector3(cos(a), -sin(a), 0) * 10.0 + Vector3(0, 0.8, 0)


## The slope under the group, for the shots that follow it.
func _angle() -> float:
	var sum := 0.0
	for jump: Jump in group:
		sum += jump.angle
	return sum / group.size()


## The race is over and the camera's winner is celebrating (not when
## everyone fell).
func _celebrating() -> bool:
	return race.phase == Race.Phase.RESULTS and group[0].pose == Jump.Pose.CELEBRATE


## Still at the top: on the bar or in the countdown.
func _at_start() -> bool:
	return _shot() <= Jump.State.COUNTDOWN


## At the top and not cut to behind the jumpers yet.
func _circling() -> bool:
	return _at_start() and orbit < 1.0


## Puts the camera at its offset, lifted at once if the snow would cover it
## (behind and beside a low jumper the hill is higher), easing back down after.
func _place_camera(delta := 0.0) -> void:
	var at := _focus_point()
	var spot := at + cam_offset * zoom
	var need := maxf(hill.height(spot.x, spot.z) + CLEARANCE - spot.y, 0.0)
	lift = need if need > lift else lerpf(lift, need, 1.0 - exp(-SETTLE * delta))
	camera.position = spot + Vector3(0, lift, 0)
	camera.look_at(at + look_offset)


func _snap_camera() -> void:
	turns.fill(0.0)
	group = race.camera_group()
	focus_blend = Vector3.ZERO
	orbit = 0.0
	lift = 0.0
	zoom = 1.0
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
