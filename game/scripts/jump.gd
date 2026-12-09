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
enum Pose { CROUCH, STAND, FLY, FALLEN, SIT, CHEER, CELEBRATE }
enum Level { EASY, MEDIUM, HARD }

signal landed                  # the race decides whether it is the day's record

const G := 9.81

const STEP_ON_KG := 10.0       # more than this on the board = someone is on it
const WEIGH_S := 1.5
const COUNTDOWN_S := 3.0

# Difficulty, from the weight measured at the weigh-in: the lighter (younger)
# the player, the more forgiving the jump. Medium is the base tuning.
#   dead_zone   this close to the target lean costs nothing
#   perfect_m   a push in the last metres before the lip is perfect
#   push_ratio  load / body weight that counts as a push-off
#   sink        the glide sinks this much faster at full lean
const EASY_BELOW_KG := 22.0
const HARD_ABOVE_KG := 50.0
const LEVELS := {
	Level.EASY: {name = "Facile", dead_zone = 0.3, perfect_m = 7.0, push_ratio = 1.15, sink = 2.5},
	Level.MEDIUM: {name = "Moyen", dead_zone = 0.15, perfect_m = 4.0, push_ratio = 1.25, sink = 5.0},
	Level.HARD: {name = "Difficile", dead_zone = 0.1, perfect_m = 2.5, push_ratio = 1.25, sink = 6.5},
}

# In-run
const FRICTION := 0.03
const INRUN_DRAG := 0.003      # air drag per metre, crouched and centered
const WOBBLE_DRAG := 0.004     # extra drag at full lean
const CENTRE_DRAG := 0.0005    # less drag in the green band's middle, none at its edge
const STAND_DRAG := 0.004      # extra drag after standing up too early
const PUSH_WINDOW_M := 10.0    # a push in the last metres before the lip counts
const PUSH_REARM := 1.1        # load / body weight to drop under before the next push

# Flight, measured as height above the slope. A perfect jump flies ~340 m,
# an average one ~170 m, no push at all ~110 m.
const POP_SPEED := 14.0        # m/s up off the slope after a perfect push
const POP_MIN := 0.3           # share of it you get with no push at all
const POP_GRAVITY := 5.0       # m/s² slowing the pop
const GLIDE_GRAVITY := 0.8     # m/s² pulling you back down while gliding
const LATE_SINK := 1.5         # the glide sinks this much faster after a bad push
const GLIDE_BOOST := 4.0       # m/s added to the glide by a perfect push
const FLIGHT_LEAN := 0.5       # in the air the target is this far forward, on the toes
# Touching down further than this many green bands' half-widths from the
# target lean is a fall, leaning back or forward; so is an empty board.
const CRASH_BANDS := 2.0
# Inside the green band, staying near its exact middle still pays: the
# glide sinks this much slower in its middle than at its edge (and outside
# the band). The boards are noisy and nobody stays dead centre, so the best
# jumps spread out instead of all landing at the same distance, and the
# day's record keeps moving.
const CENTRE_GLIDE := 0.08

# After landing everyone slides all the way down to the finish, fast (arcade:
# extra gravity), and stops on the flat. With ~6.5 s on the in-run and an
# average flight, a run lasts about 20 s from the start to the finish.
const SLIDE_BOOST := 1.5       # times gravity down the slope
const SLIDE_DRAG := 0.002      # per metre: tops out near 190 km/h
const FINISH_X := HillProfile.OUTRUN_X + 20.0   # where everyone comes to a stop

var player := 1
var hill: HillProfile          # shared by all players, set before adding the node
var level := Level.MEDIUM      # set at the weigh-in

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
var record := false            # the day's record (set by the race)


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
					level = level_for(body_weight)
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


## This player's line on screen.
func message() -> String:
	match state:
		State.WAITING:
			return "Monte sur ta board !"
		State.WEIGHING:
			return "Ne bouge plus..."      # never the weight: it's a public event
		State.READY, State.COUNTDOWN:
			return "Prêt !"
		State.INRUN:
			return "Trop tôt !" if pushed_early else "Saute au bout du tremplin !"
		State.FLIGHT:
			if lean < FLIGHT_LEAN - dead_zone():
				return feedback + "\nPenche-toi en avant !"
			if lean > FLIGHT_LEAN + dead_zone():
				return feedback + "\nMoins penché !"
			return feedback + "\nReste comme ça !"
		State.LANDED:
			return feedback + "\n" + result()      # how the take-off went, then the distance
	return ""


func result() -> String:
	var text := metres(distance)
	if fell:
		text += "  Chute !"
	elif record:
		text += "  Nouveau record !"
	return text


## A distance written the French way: 245,3 m.
static func metres(d: float) -> String:
	return ("%.1f m" % d).replace(".", ",")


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
	record = false
	pose = Pose.SIT                # on the start bar
	pos = hill.inrun_point(0.0)
	angle = hill.inrun_angle(0.0)
	BoardInput.reset_keyboard(player)


func _inrun(delta: float, total: float) -> void:
	var a := hill.inrun_angle(s)
	var drag := INRUN_DRAG - CENTRE_DRAG * _centred(lean) + WOBBLE_DRAG * _wobble(lean)
	if pushed_early:
		drag += STAND_DRAG
	speed += (G * sin(a) - FRICTION * G * cos(a) - drag * speed * speed) * delta
	s += speed * delta

	var to_lip := hill.inrun_length - s
	if _pushed(total) and not pushed and not pushed_early:
		if to_lip <= PUSH_WINDOW_M:
			# The jump itself happens at the lip, whenever the push came.
			var perfect_m: float = LEVELS[level].perfect_m
			var late := clampf((to_lip - perfect_m) / (PUSH_WINDOW_M - perfect_m), 0.0, 1.0)
			quality = 1.0 - 0.5 * late
			pushed = true
		else:
			pushed_early = true
		pose = Pose.STAND
	if to_lip <= 0.0:
		s = hill.inrun_length
		if pushed:
			_take_off(quality, "Envol parfait !" if quality == 1.0 else "Bel envol")
		else:
			_take_off(0.0, "Trop tôt !" if pushed_early else "Trop tard !")
		return

	pos = hill.inrun_point(s)
	angle = a


## True once per push-off: the load spikes well above body weight when you
## stand up quickly.
func _pushed(total: float) -> bool:
	var ratio := total / body_weight
	if ratio < PUSH_REARM:
		push_armed = true
	elif push_armed and ratio > LEVELS[level].push_ratio:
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
		gravity = GLIDE_GRAVITY * (1.0 + LEVELS[level].sink * _wobble(lean)) \
				* (1.0 + LATE_SINK * (1.0 - quality)) \
				* (1.0 - CENTRE_GLIDE * _centred(lean))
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
	fell = BoardInput.total(player) < STEP_ON_KG \
			or absf(lean - target_lean()) > CRASH_BANDS * dead_zone()
	print("Player %d: %s %.1f m%s" % [player, feedback, distance, " (fell)" if fell else ""])
	pose = Pose.FALLEN if fell else Pose.STAND
	_enter(State.LANDED)
	landed.emit()


## Down to the bottom of the hill, then braking on the flat to stop at the
## finish.
func _outrun(delta: float) -> void:
	var a := hill.landing_angle(pos.x)
	if pos.x >= HillProfile.OUTRUN_X:
		speed -= speed * speed / (2.0 * maxf(FINISH_X - pos.x, 0.5)) * delta
	else:
		speed += (G * sin(a) * SLIDE_BOOST - FRICTION * G * cos(a) - SLIDE_DRAG * speed * speed) * delta
	speed = maxf(speed, 0.0)
	pos.x = minf(pos.x + speed * cos(a) * delta, FINISH_X)
	if speed < 0.5 or pos.x >= FINISH_X - 0.05:
		speed = 0.0
	pos.y = hill.landing_y(pos.x)
	angle = a


## Landed and stopped at the finish.
func is_finished() -> bool:
	return state == State.LANDED and speed == 0.0


## The lean to hold right now: centered on the in-run, forward in the air.
func target_lean() -> float:
	return FLIGHT_LEAN if state == State.FLIGHT else 0.0


## How close to the target lean counts as on it, at this player's level.
func dead_zone() -> float:
	return LEVELS[level].dead_zone


static func level_for(kg: float) -> Level:
	if kg < EASY_BELOW_KG:
		return Level.EASY
	if kg > HARD_ABOVE_KG:
		return Level.HARD
	return Level.MEDIUM


## How close to the middle of the green band a lean is, from 1 (dead
## centre) to 0 (its edge, and beyond).
func _centred(l: float) -> float:
	return maxf(1.0 - absf(l - target_lean()) / dead_zone(), 0.0)


## How far off the target a lean is, from 0 (inside the dead zone) to 1.
func _wobble(l: float) -> float:
	var zone := dead_zone()
	return minf(maxf(absf(l - target_lean()) - zone, 0.0) / (1.0 - zone), 1.0)
