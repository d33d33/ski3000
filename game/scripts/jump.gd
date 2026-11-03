extends Node
## One player's ski jump: weigh in on the board, stay centered down the
## in-run, push off (stand up quickly) at the end of the ramp, then hold
## steady in the air. Pure game logic in the hill's 2D profile plane; the
## 2D and 3D views read pos / angle / pose / lean every frame. The race
## starts every player's countdown together and resets them after.
##
## The flight is arcade, tuned for fun rather than physics: a good push pops
## you up off the lip, then you glide high above the slope, and how steady
## you stay decides how fast you sink back down.

const HillProfile = preload("res://scripts/hill_profile.gd")

enum State { WAITING, WEIGHING, READY, COUNTDOWN, INRUN, FLIGHT, LANDED }
enum Pose { CROUCH, STAND, FLY, FALLEN, SIT, CHEER }

const G := 9.81

const STEP_ON_KG := 10.0       # more than this on the board = someone is on it
const WEIGH_S := 1.5
const COUNTDOWN_S := 3.0

# In-run
const FRICTION := 0.03
const INRUN_DRAG := 0.0025     # air drag per metre, crouched and centered
const WOBBLE_DRAG := 0.004     # extra drag at full lean
const STAND_DRAG := 0.004      # extra drag after standing up too early
const PUSH_WINDOW_M := 10.0    # a push in the last metres before the lip counts
const PERFECT_M := 4.0         # ...and in the very last ones it is perfect
const PUSH_RATIO := 1.25       # load / body weight that counts as a push-off
const PUSH_REARM := 1.1        # load / body weight to drop under before the next push

# Flight, measured as height above the slope. A perfect jump flies ~340 m,
# an average one ~170 m, no push at all ~110 m.
const POP_SPEED := 14.0        # m/s up off the slope after a perfect push
const POP_MIN := 0.3           # share of it you get with no push at all
const POP_GRAVITY := 5.0       # m/s² slowing the pop
const GLIDE_GRAVITY := 0.85    # m/s² pulling you back down while gliding
const WOBBLE_SINK := 5.0       # glide sinks this much faster at full lean...
const LATE_SINK := 1.5         # ...and this much faster after a bad push
const GLIDE_BOOST := 4.0       # m/s added to the glide by a perfect push
const DEAD_ZONE := 0.15        # this close to the target lean costs nothing
const FLIGHT_LEAN := 0.5       # in the air the target is this far forward, on the toes
const CRASH_LEAN := 0.7        # landing this far off the target is a fall
const OUTRUN_BRAKE := 6.0      # m/s² after landing

var player := 1
var hill: HillProfile          # shared by all players, set before adding the node

# What the views draw
var pos := Vector2.ZERO        # feet, in the profile plane
var angle := 0.0               # skis' angle, radians, positive = nose down
var pose := Pose.CROUCH
var lean := 0.0

var state := State.WAITING
var state_time := 0.0
var body_weight := 0.0
var weigh_sum := 0.0
var weigh_n := 0

var s := 0.0                   # distance travelled down the in-run
var speed := 0.0               # along the in-run, then along the slope
var vel := Vector2.ZERO        # in flight, for the camera
var fly_x := 0.0               # slope point under the jumper in flight
var height := 0.0              # above the slope, in flight
var climb := 0.0               # rate of change of height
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
	reset()


## Back on the start bar.
func reset() -> void:
	_enter(State.WAITING)


## Everyone is ready: crouch, the in-run starts after the countdown.
func start() -> void:
	_enter(State.COUNTDOWN)


func is_present() -> bool:
	return BoardInput.is_present(player)


## In this run: from the countdown until after landing.
func is_racing() -> bool:
	return state >= State.COUNTDOWN


func _physics_process(delta: float) -> void:
	state_time += delta
	var total: float = BoardInput.total(player)
	lean = BoardInput.lean(player)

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
					_enter(State.READY)
		State.READY:
			if total < STEP_ON_KG:
				_enter(State.WAITING)
		State.COUNTDOWN:
			if state_time >= COUNTDOWN_S:
				_enter(State.INRUN)
		State.INRUN:
			_inrun(delta, total)
		State.FLIGHT:
			_flight(delta)
		State.LANDED:
			_outrun(delta)


func speed_kmh() -> float:
	return (vel.length() if state == State.FLIGHT else speed) * 3.6


## This player's line on screen.
func message() -> String:
	match state:
		State.WAITING:
			return "Step on your board!"
		State.WEIGHING:
			return "Hold still... %d kg" % roundi(BoardInput.total(player))
		State.READY, State.COUNTDOWN:
			return "Ready!"
		State.INRUN:
			return "Too early!" if pushed_early else "Stand up at the lip!"
		State.FLIGHT:
			if lean < FLIGHT_LEAN - DEAD_ZONE:
				return feedback + "\nLean forward!"
			if lean > FLIGHT_LEAN + DEAD_ZONE:
				return feedback + "\nNot so far!"
			return feedback + "\nHold it!"
		State.LANDED:
			return result()
	return ""


func result() -> String:
	var text := "%.1f m" % distance
	if fell:
		text += "  Fell!"
	elif record:
		text += "  New record!"
	return text


func _enter(new_state: State) -> void:
	state = new_state
	state_time = 0.0
	match new_state:
		State.WAITING:
			_reset_run()
		State.WEIGHING:
			weigh_sum = 0.0
			weigh_n = 0
			pose = Pose.CHEER          # stepped on the board: cheers until the countdown
		State.COUNTDOWN:
			pose = Pose.SIT
		State.INRUN:
			push_armed = false
			pose = Pose.CROUCH


func _reset_run() -> void:
	s = 0.0
	speed = 0.0
	vel = Vector2.ZERO
	quality = 0.0
	pushed = false
	pushed_early = false
	pose = Pose.SIT                # on the start bar
	pos = hill.inrun_point(0.0)
	angle = hill.inrun_angle(0.0)
	BoardInput.reset_keyboard(player)


func _inrun(delta: float, total: float) -> void:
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
		pose = Pose.STAND
	if to_lip <= 0.0:
		s = hill.inrun_length
		if pushed:
			_take_off(quality, "Perfect take-off!" if quality == 1.0 else "Good take-off")
		else:
			_take_off(0.0, "Too early!" if pushed_early else "Too late!")
		return

	pos = hill.inrun_point(s)
	angle = a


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
	speed += GLIDE_BOOST * q
	fly_x = 0.0
	height = HillProfile.EDGE_DROP          # the lip stands this high above the slope
	climb = POP_SPEED * lerpf(POP_MIN, 1.0, q)
	pose = Pose.FLY
	_enter(State.FLIGHT)
	_flight(0.0)


func _flight(delta: float) -> void:
	var gravity := POP_GRAVITY
	if climb <= 0.0:
		gravity = GLIDE_GRAVITY * (1.0 + WOBBLE_SINK * _wobble(lean)) \
				* (1.0 + LATE_SINK * (1.0 - quality))
	climb -= gravity * delta
	height += climb * delta
	var a := hill.landing_angle(fly_x)
	fly_x += speed * cos(a) * delta

	var along := Vector2(cos(a), sin(a))
	var normal := Vector2(sin(a), -cos(a))
	pos = Vector2(fly_x, hill.landing_y(fly_x)) + normal * maxf(height, 0.0)
	vel = along * speed + normal * climb
	angle = vel.angle() - 0.2
	if height <= 0.0:
		_land()


func _land() -> void:
	pos = Vector2(fly_x, hill.landing_y(fly_x))
	distance = hill.landing_distance(fly_x)
	fell = absf(lean - target_lean()) > CRASH_LEAN   # leaning back on landing
	record = not fell and distance > best
	if record:
		best = distance
	print("Player %d: %s %.1f m%s" % [player, feedback, distance, " (fell)" if fell else ""])
	pose = Pose.FALLEN if fell else Pose.STAND
	_enter(State.LANDED)


func _outrun(delta: float) -> void:
	speed = maxf(speed - OUTRUN_BRAKE * delta, 0.0)
	var a := hill.landing_angle(pos.x)
	pos.x += speed * cos(a) * delta
	pos.y = hill.landing_y(pos.x)
	angle = a


## The lean to hold right now: centered on the in-run, forward in the air.
func target_lean() -> float:
	return FLIGHT_LEAN if state == State.FLIGHT else 0.0


## How far off the target a lean is, from 0 (inside the dead zone) to 1.
func _wobble(l: float) -> float:
	return minf(maxf(absf(l - target_lean()) - DEAD_ZONE, 0.0) / (1.0 - DEAD_ZONE), 1.0)
