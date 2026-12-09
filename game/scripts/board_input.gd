extends Node
## Balance Board input for every player, received from balance_bridge.py
## over UDP. A player without a board can play on the keyboard instead: the
## first press of one of their keys joins them (their lean drifts on its
## own, so they keep correcting it).

const PORT := 4242
const TIMEOUT_MS := 500        # no packet for this long = board gone
const LEAN_RANGE_CM := 6.0     # center-of-mass shift that counts as full lean
const LEAN_SIGN := 1.0         # flip if leaning on your toes reads as leaning back

const KEYBOARD_WEIGHT := 40.0      # medium difficulty
const KEYBOARD_PUSH_S := 0.25
# Per player: lean forward, lean back, push off
const KEYS := {
	1: [KEY_UP, KEY_DOWN, KEY_SPACE],
	2: [KEY_W, KEY_S, KEY_E],
	3: [KEY_T, KEY_G, KEY_Y],
	4: [KEY_I, KEY_K, KEY_O],
}
const KEY_HINTS := {
	1: "Up/Down to balance, Space to push off",
	2: "W/S to balance, E to push off",
	3: "T/G to balance, Y to push off",
	4: "I/K to balance, O to push off",
}

var _udp := PacketPeerUDP.new()
var _boards := {}              # player id -> {total, y, seen}
var _keyboards := {}           # player id -> {lean, push}, once they joined
var _kb_time := 0.0


func _ready() -> void:
	var err := _udp.bind(PORT, "*")
	if err != OK:
		push_error("Cannot listen on UDP port %d (error %d)" % [PORT, err])


func _process(delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var msg = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		if msg is Dictionary and msg.has("player"):
			_boards[int(msg.player)] = {
				total = float(msg.total),
				y = float(msg.y),
				seen = Time.get_ticks_msec(),
			}
	_update_keyboards(delta)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		get_tree().quit()           # the only way out when run full screen
		return
	for player in KEYS:
		var keys: Array = KEYS[player]
		if event.keycode in keys:
			join_keyboard(player)
			if event.keycode == keys[2]:
				_keyboards[player].push = KEYBOARD_PUSH_S


func has_board(player: int) -> bool:
	return _boards.has(player) \
			and Time.get_ticks_msec() - int(_boards[player].seen) < TIMEOUT_MS


func has_keyboard(player: int) -> bool:
	return _keyboards.has(player) and not has_board(player)


## Playing at all: on a board, or joined on the keyboard.
func is_present(player: int) -> bool:
	return has_board(player) or _keyboards.has(player)


func join_keyboard(player: int) -> void:
	if not _keyboards.has(player):
		_keyboards[player] = {lean = 0.0, push = 0.0}


## Load on the board in kg. A keyboard player always stands on theirs.
func total(player: int) -> float:
	if has_board(player):
		return _boards[player].total
	if _keyboards.has(player):
		return KEYBOARD_WEIGHT * (1.4 if _keyboards[player].push > 0.0 else 1.0)
	return 0.0


## Forward / back lean from -1 (heels) to 1 (toes).
func lean(player: int) -> float:
	if has_board(player):
		return clampf(LEAN_SIGN * float(_boards[player].y) / LEAN_RANGE_CM, -1.0, 1.0)
	if _keyboards.has(player):
		return _keyboards[player].lean
	return 0.0


func reset_keyboard(player: int) -> void:
	if _keyboards.has(player):
		_keyboards[player].lean = 0.0
		_keyboards[player].push = 0.0


func _update_keyboards(delta: float) -> void:
	_kb_time += delta
	for player in _keyboards:
		var kb: Dictionary = _keyboards[player]
		var keys: Array = KEYS[player]
		var push := 0.0
		if Input.is_key_pressed(keys[0]):
			push += 1.0
		if Input.is_key_pressed(keys[1]):
			push -= 1.0
		var t: float = _kb_time + player * 2.0   # each player drifts differently
		var drift := sin(t * 0.9) * 0.5 + sin(t * 2.3 + 1.0) * 0.3
		kb.lean = clampf(kb.lean + (push * 1.6 + drift) * delta, -1.0, 1.0)
		kb.push = maxf(kb.push - delta, 0.0)
