extends Node
## The race: one jump per player, side by side on the same ramp. Everyone
## present (on a board, or joined on the keyboard) steps on and is weighed;
## once they are all ready, their countdowns start together. When everyone
## has slid down to the finish the results show, and stepping off the
## boards (or Enter) starts the next run.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Jump = preload("res://scripts/jump.gd")

enum Phase { GATHER, RUN, RESULTS }

signal run_reset               # everyone back on the start bar; views snap their cameras

const PLAYERS := 4             # one lane each in the 3D view (Hill3D.LANES)
# Blue, red, green, yellow
const COLORS := [Color(0.15, 0.35, 0.9), Color(0.9, 0.2, 0.15), Color(0.15, 0.65, 0.3), Color(0.95, 0.75, 0.1)]
const RETRY_S := 1.5           # how long the results show before you can go again

var hill := HillProfile.new()
var jumps: Array[Jump] = []
var phase := Phase.GATHER
var phase_time := 0.0


func _ready() -> void:
	for i in PLAYERS:
		var jump := Jump.new()
		jump.player = i + 1
		jump.hill = hill
		jumps.append(jump)
		add_child(jump)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ENTER \
			and phase == Phase.RESULTS and phase_time > RETRY_S:
		_reset()


func _physics_process(delta: float) -> void:
	phase_time += delta
	match phase:
		Phase.GATHER:
			var present := present_jumps()
			if not present.is_empty() and present.all(func(j): return j.state == Jump.State.READY):
				for jump in present:
					jump.start()
				_set_phase(Phase.RUN)
		Phase.RUN:
			if racers().all(func(j): return j.is_finished()):
				_set_phase(Phase.RESULTS)
				_celebrate()
		Phase.RESULTS:
			if phase_time > RETRY_S and _boards_empty():
				_reset()


func present_jumps() -> Array:
	return jumps.filter(func(j): return j.is_present())


## The players in this run.
func racers() -> Array:
	return jumps.filter(func(j): return j.is_racing())


## Who the camera frames: everyone still on the in-run or in the air, so
## nobody loses sight of their jumper; once the last one has landed, the
## winner, all the way down to the finish and on the results.
func camera_group() -> Array:
	var everyone := racers()
	if everyone.is_empty():
		return [jumps[0]]            # on the start bar everyone sits together
	var airborne := everyone.filter(func(j): return j.state < Jump.State.LANDED)
	return airborne if not airborne.is_empty() else [winner()]


## The middle of a group of jumpers, in the profile plane.
static func middle(group: Array) -> Vector2:
	var sum := Vector2.ZERO
	for jump: Jump in group:
		sum += jump.pos
	return sum / group.size()


## Longest jump without a fall (or the longest fall, if everyone fell).
func winner() -> Jump:
	var best: Jump = null
	for jump: Jump in racers():
		if best == null:
			best = jump
		elif jump.fell != best.fell:
			if best.fell:
				best = jump
		elif jump.distance > best.distance:
			best = jump
	return best


## Everyone who tied with the winner (perfect jumps all fly the same).
func winners() -> Array:
	var best := winner()
	return racers().filter(func(j): return j.fell == best.fell \
			and absf(j.distance - best.distance) < 0.05)


## The line in the middle of the screen.
func message() -> String:
	match phase:
		Phase.GATHER:
			if present_jumps().size() > 1:
				return "Step on your boards!"
			return "Step on the board"
		Phase.RUN:
			for jump: Jump in racers():
				if jump.state == Jump.State.COUNTDOWN:
					return "Crouch and stay centered\n%d" % ceili(Jump.COUNTDOWN_S - jump.state_time)
		Phase.RESULTS:
			var everyone := racers()
			var text: String = everyone[0].result() if everyone.size() == 1 \
					else _winners_text()
			if phase_time > RETRY_S:
				var boards := everyone.any(func(j): return BoardInput.has_board(j.player))
				text += "\nStep off to jump again" if boards else "\nPress Enter to jump again"
			return text
	return ""


func _winners_text() -> String:
	var names := winners().map(func(j): return str(j.player))
	if names.size() == 1:
		return "Player %s wins!" % names[0]
	if names.size() == racers().size():
		return "It's a tie!"
	return "Players %s and %s win!" % [", ".join(names.slice(0, -1)), names[-1]]


## The winners hop and cheer at the finish (nobody does if they all fell).
func _celebrate() -> void:
	for jump: Jump in winners():
		if not jump.fell:
			jump.pose = Jump.Pose.CELEBRATE


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0


func _reset() -> void:
	for jump in jumps:
		jump.reset()
	_set_phase(Phase.GATHER)
	run_reset.emit()


## Everyone racing on a board has stepped off (keyboard players use Enter).
func _boards_empty() -> bool:
	var boards := racers().filter(func(j): return BoardInput.has_board(j.player))
	return not boards.is_empty() \
			and boards.all(func(j): return BoardInput.total(j.player) < Jump.STEP_ON_KG)
