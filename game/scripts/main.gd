extends Node2D
## Single-player ski jump. Weigh in on the board, stay centered down the
## in-run, push off (stand up quickly) at the end of the ramp, then hold
## steady in the air.

const Hill = preload("res://scripts/hill.gd")
const Jumper = preload("res://scripts/jumper.gd")
const BalanceMeter = preload("res://scripts/balance_meter.gd")

enum State { WAITING, WEIGHING, COUNTDOWN, INRUN, FLIGHT, LANDED }

const PLAYER := 1
const G := 9.81

const STEP_ON_KG := 20.0       # more than this on the board = someone is on it
const WEIGH_S := 1.5
const COUNTDOWN_S := 3.0
const RETRY_S := 1.5           # how long the result shows before you can go again

# In-run
const FRICTION := 0.03
const INRUN_DRAG := 0.0025     # air drag per metre, crouched and centered
const WOBBLE_DRAG := 0.004     # extra drag at full lean
const STAND_DRAG := 0.004      # extra drag after standing up too early
const PUSH_WINDOW_M := 10.0    # a push in the last metres before the lip counts
const PERFECT_M := 4.0         # ...and in the very last ones it is perfect
const PUSH_SPEED := 2.8        # m/s added perpendicular to the ramp by a perfect push
const PUSH_RATIO := 1.25       # load / body weight that counts as a push-off
const PUSH_REARM := 1.1        # load / body weight to drop under before the next push

# Flight
const AIR_DRAG := 0.004
const AIR_LIFT := 0.003
const DEAD_ZONE := 0.15        # lean this small costs nothing
const CRASH_LEAN := 0.7        # landing with more lean than this is a fall
const OUTRUN_BRAKE := 6.0      # m/s² after landing

var hill: Hill
var jumper: Jumper
var camera: Camera2D
var message: Label
var stats: Label
var meter: BalanceMeter

var state := State.WAITING
var state_time := 0.0
var body_weight := 0.0
var weigh_sum := 0.0
var weigh_n := 0

var s := 0.0                   # distance travelled down the in-run
var speed := 0.0
var vel := Vector2.ZERO
var quality := 0.0             # take-off quality, 0..1
var feedback := ""
var pushed := false            # pushed off inside the window
var pushed_early := false
var push_armed := false
var distance := 0.0
var fell := false
var record := false
var best := 0.0


func _ready() -> void:
	hill = Hill.new()
	add_child(hill)
	jumper = Jumper.new()
	add_child(jumper)
	camera = Camera2D.new()
	camera.zoom = Vector2(16, 16)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)
	_build_hud()
	_enter(State.WAITING)


func _build_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	message = Label.new()
	message.anchor_right = 1.0
	message.offset_top = 40
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 44)
	message.add_theme_constant_override("outline_size", 10)
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(message)

	stats = Label.new()
	stats.position = Vector2(24, 20)
	stats.add_theme_font_size_override("font_size", 22)
	stats.add_theme_constant_override("outline_size", 6)
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(stats)

	meter = BalanceMeter.new()
	meter.dead_zone = DEAD_ZONE
	meter.anchor_left = 1.0
	meter.anchor_right = 1.0
	meter.anchor_top = 0.5
	meter.anchor_bottom = 0.5
	meter.offset_left = -80
	meter.offset_right = -44
	meter.offset_top = -160
	meter.offset_bottom = 160
	ui.add_child(meter)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ENTER \
			and state == State.LANDED and state_time > RETRY_S:
		_enter(State.WAITING)


func _physics_process(delta: float) -> void:
	state_time += delta
	var total: float = BoardInput.total(PLAYER)
	var lean: float = BoardInput.lean(PLAYER)

	match state:
		State.WAITING:
			if total > STEP_ON_KG:
				_enter(State.WEIGHING)
		State.WEIGHING:
			if total < STEP_ON_KG:
				_enter(State.WAITING)
			else:
				weigh_sum += total
				weigh_n += 1
				if state_time >= WEIGH_S:
					body_weight = weigh_sum / weigh_n
					_enter(State.COUNTDOWN)
		State.COUNTDOWN:
			if state_time >= COUNTDOWN_S:
				_enter(State.INRUN)
		State.INRUN:
			_inrun(delta, total, lean)
		State.FLIGHT:
			_flight(delta, lean)
		State.LANDED:
			_outrun(delta)
			if state_time > RETRY_S and BoardInput.has_board(PLAYER) and total < STEP_ON_KG:
				_enter(State.WAITING)

	_update_view(total, lean)


func _enter(new_state: State) -> void:
	state = new_state
	state_time = 0.0
	match new_state:
		State.WAITING:
			_reset_run()
		State.WEIGHING:
			weigh_sum = 0.0
			weigh_n = 0
		State.INRUN:
			push_armed = false


func _reset_run() -> void:
	s = 0.0
	speed = 0.0
	quality = 0.0
	pushed = false
	pushed_early = false
	jumper.pose = Jumper.Pose.CROUCH
	jumper.position = hill.inrun_point(0.0)
	jumper.rotation = hill.inrun_angle(0.0)
	camera.position = _camera_target()
	camera.reset_smoothing()
	BoardInput.reset_keyboard()


func _inrun(delta: float, total: float, lean: float) -> void:
	var a := hill.inrun_angle(s)
	var drag := INRUN_DRAG + WOBBLE_DRAG * _wobble(lean)
	if pushed_early:
		drag += STAND_DRAG
	speed += (G * sin(a) - FRICTION * G * cos(a) - drag * speed * speed) * delta
	s += speed * delta

	var to_lip := hill.inrun_length - s
	if _pushed(total) and not pushed and not pushed_early:
		if to_lip <= PUSH_WINDOW_M:
			# The jump itself happens at the lip, whenever the push came.
			var late := clampf((to_lip - PERFECT_M) / (PUSH_WINDOW_M - PERFECT_M), 0.0, 1.0)
			quality = 1.0 - 0.5 * late
			pushed = true
		else:
			pushed_early = true
		jumper.pose = Jumper.Pose.STAND
	if to_lip <= 0.0:
		s = hill.inrun_length
		if pushed:
			_take_off(quality, "Perfect take-off!" if quality == 1.0 else "Good take-off")
		else:
			_take_off(0.0, "Too early!" if pushed_early else "Too late!")
		return

	jumper.position = hill.inrun_point(s)
	jumper.rotation = a


## True once per push-off: the load spikes well above body weight when you
## stand up quickly.
func _pushed(total: float) -> bool:
	var ratio := total / body_weight
	if ratio < PUSH_REARM:
		push_armed = true
	elif push_armed and ratio > PUSH_RATIO:
		push_armed = false
		return true
	return false


func _take_off(q: float, text: String) -> void:
	quality = q
	feedback = text
	var a := hill.inrun_angle(s)
	vel = Vector2(cos(a), sin(a)) * speed + Vector2(sin(a), -cos(a)) * PUSH_SPEED * q
	jumper.position = hill.inrun_point(s)
	jumper.pose = Jumper.Pose.FLY
	_enter(State.FLIGHT)


func _flight(delta: float, lean: float) -> void:
	var bad := _wobble(lean)
	var sp := vel.length()
	var drag := AIR_DRAG * (1.0 + 0.5 * bad)
	var lift := AIR_LIFT * (0.85 + 0.15 * quality) * (1.0 - 0.4 * bad)
	vel += (Vector2(0, G) - drag * sp * vel + lift * sp * Vector2(vel.y, -vel.x)) * delta
	jumper.position += vel * delta
	jumper.rotation = vel.angle() - 0.2
	if jumper.position.y >= hill.landing_y(jumper.position.x):
		_land(lean)


func _land(lean: float) -> void:
	var x := jumper.position.x
	jumper.position.y = hill.landing_y(x)
	distance = hill.landing_distance(x)
	fell = absf(lean) > CRASH_LEAN
	record = not fell and distance > best
	if record:
		best = distance
	speed = vel.length()
	print("%s %.1f m%s" % [feedback, distance, " (fell)" if fell else ""])
	jumper.pose = Jumper.Pose.FALLEN if fell else Jumper.Pose.STAND
	_enter(State.LANDED)


func _outrun(delta: float) -> void:
	speed = maxf(speed - OUTRUN_BRAKE * delta, 0.0)
	var a := hill.landing_angle(jumper.position.x)
	jumper.position.x += speed * cos(a) * delta
	jumper.position.y = hill.landing_y(jumper.position.x)
	jumper.rotation = a


## How badly off-center a lean is, from 0 (inside the dead zone) to 1.
func _wobble(lean: float) -> float:
	return maxf(absf(lean) - DEAD_ZONE, 0.0) / (1.0 - DEAD_ZONE)


func _camera_target() -> Vector2:
	return jumper.position + Vector2(10, 2)


func _update_view(total: float, lean: float) -> void:
	jumper.lean = lean
	camera.position = _camera_target()
	meter.lean = lean
	meter.queue_redraw()
	message.text = _message(total)

	var kmh := (vel.length() if state == State.FLIGHT else speed) * 3.6
	var source := "Balance Board" if BoardInput.has_board(PLAYER) \
			else "Keyboard: Up/Down to balance, Space to push off"
	stats.text = "Speed %d km/h\nBest %.1f m\n%s" % [roundi(kmh), best, source]


func _message(total: float) -> String:
	match state:
		State.WAITING:
			return "Step on the board"
		State.WEIGHING:
			return "Hold still... %d kg" % roundi(total)
		State.COUNTDOWN:
			return "Crouch and stay centered\n%d" % ceili(COUNTDOWN_S - state_time)
		State.INRUN:
			return "Too early!" if pushed_early else "Stay centered, stand up at the lip!"
		State.FLIGHT:
			return feedback + "\nHold steady!"
		State.LANDED:
			var text := "%.1f m" % distance
			if fell:
				text += "  Fell!"
			elif record:
				text += "  New record!"
			if state_time > RETRY_S:
				text += "\nStep off the board to jump again" if BoardInput.has_board(PLAYER) \
						else "\nPress Enter to jump again"
			return text
	return ""
