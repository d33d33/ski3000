extends Node
## The race: one jump per player, side by side on the same ramp. Players
## step on their board and are weighed. Once the first one is ready, the
## others have START_WAIT_S to join, then everyone ready starts together
## (straight away if every connected board has a ready player). A board
## left empty sits the run out. When everyone has slid down to the finish
## the results show, and stepping off the boards (or Enter) starts the next
## run.
##
## The longest jump of the day without a fall is the record, shared by
## everyone who plays that day and saved so a restart keeps it. Only jumps
## on a board count: the keyboard is for test runs.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Jump = preload("res://scripts/jump.gd")

enum Phase { GATHER, RUN, RESULTS }

signal run_reset               # everyone back on the start bar; views snap their cameras

const PLAYERS := 4             # one lane each in the 3D view (Hill3D.LANES)
# Blue, red, green, orange: match the stickers on the boards
const COLORS := [Color(0.15, 0.35, 0.9), Color(0.9, 0.2, 0.15), Color(0.15, 0.65, 0.3), Color(1.0, 0.5, 0.0)]
const RETRY_S := 1.5           # how long the results show before you can go again
const START_WAIT_S := 5.0      # after the first player is ready, the others have this long to join
const RECORD_PATH := "user://record.cfg"

var hill := HillProfile.new()
var jumps: Array[Jump] = []
var phase := Phase.GATHER
var phase_time := 0.0
var start_in := -1.0           # seconds until the start, -1 until someone is ready
var _record := 0.0
var _record_date := ""         # the day _record was set, YYYY-MM-DD


func _ready() -> void:
	for i in PLAYERS:
		var jump := Jump.new()
		jump.player = i + 1
		jump.hill = hill
		jump.landed.connect(_on_landed.bind(jump))
		jumps.append(jump)
		add_child(jump)
	var file := ConfigFile.new()
	if file.load(RECORD_PATH) == OK:
		_record = file.get_value("record", "distance", 0.0)
		_record_date = file.get_value("record", "date", "")


## The longest jump today without a fall, 0 before the first one.
func day_record() -> float:
	return _record if _record_date == _today() else 0.0


static func _today() -> String:
	return Time.get_date_string_from_system()


func _on_landed(jump: Jump) -> void:
	if jump.fell or not BoardInput.has_board(jump.player):
		return
	if absf(jump.distance - day_record()) < 0.05:
		# Equals the record: shares it if it was set in this very run.
		jump.record = jumps.any(func(j): return j.record)
		return
	if jump.distance < day_record():
		return
	for other in jumps:
		other.record = false       # beaten in the same run: only the best one shows
	jump.record = true
	_record = jump.distance
	_record_date = _today()
	var file := ConfigFile.new()
	file.set_value("record", "distance", _record)
	file.set_value("record", "date", _record_date)
	file.save(RECORD_PATH)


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
			var ready := present.filter(func(j): return j.state == Jump.State.READY)
			if ready.is_empty():
				start_in = -1.0
			else:
				if start_in < 0.0:
					start_in = START_WAIT_S
				start_in = maxf(start_in - delta, 0.0)
				var weighing := present.any(func(j): return j.state == Jump.State.WEIGHING)
				if ready.size() == present.size() or (start_in == 0.0 and not weighing):
					for jump in ready:
						jump.start()
					_set_phase(Phase.RUN)
		Phase.RUN:
			if racers().all(func(j): return j.is_finished()):
				_set_phase(Phase.RESULTS)
				_celebrate()
		Phase.RESULTS:
			if phase_time > RETRY_S and _boards_empty():
				_reset()


## On screen: everyone present while gathering, then only the racers.
func is_shown(jump: Jump) -> bool:
	return jump.is_racing() or (phase == Phase.GATHER and jump.is_present())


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
			if start_in >= 0.0:
				var text := "Départ dans %d" % maxi(ceili(start_in), 1)   # holds at 1 for a late weigh-in
				if present_jumps().any(func(j): return j.state == Jump.State.WAITING):
					text += "\nMontez vite sur les boards libres !"
				return text
			if present_jumps().size() > 1:
				return "Montez sur vos boards !"
			return "Monte sur la board !"
		Phase.RUN:
			var several := racers().size() > 1
			for jump: Jump in racers():
				if jump.state == Jump.State.COUNTDOWN:
					var text := "Accroupissez-vous et restez au centre" if several \
							else "Accroupis-toi et reste au centre"
					return "%s\n%d" % [text, ceili(Jump.COUNTDOWN_S - jump.state_time)]
		Phase.RESULTS:
			var everyone := racers()
			var text: String = everyone[0].result() if everyone.size() == 1 \
					else _winners_text()
			if everyone.size() > 1 and winner().record:
				text += "  Nouveau record !"
			var boards := everyone.filter(func(j): return BoardInput.has_board(j.player))
			if phase_time > RETRY_S and not boards.is_empty():
				text += "\nDescendez des boards pour rejouer" if boards.size() > 1 \
						else "\nDescends de la board pour rejouer"
			return text
	return ""


func _winners_text() -> String:
	var names := winners().map(func(j): return str(j.player))
	if names.size() == 1:
		return "Le joueur %s gagne !" % names[0]
	if names.size() == racers().size():
		return "Égalité !"
	return "Les joueurs %s et %s gagnent !" % [", ".join(names.slice(0, -1)), names[-1]]


## The winners hop and cheer at the finish (nobody does if they all fell).
func _celebrate() -> void:
	for jump: Jump in winners():
		if not jump.fell:
			jump.pose = Jump.Pose.CELEBRATE


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0
	start_in = -1.0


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
