extends Node
## Balance Board input for every player, received from balance_bridge.py
## over UDP. Without a board, player 1 falls back to the keyboard:
## Up/Down to balance (the lean drifts on its own), Space to push off.

const PORT := 4242
const TIMEOUT_MS := 500        # no packet for this long = board gone
const LEAN_RANGE_CM := 6.0     # center-of-mass shift that counts as full lean
const LEAN_SIGN := 1.0         # flip if leaning on your toes reads as leaning back

const KEYBOARD_WEIGHT := 70.0
const KEYBOARD_PUSH_S := 0.25

var _udp := PacketPeerUDP.new()
var _boards := {}              # player id -> {total, y, seen}
var _kb_lean := 0.0
var _kb_push := 0.0            # seconds of push-off left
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
	_update_keyboard(delta)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_SPACE:
		_kb_push = KEYBOARD_PUSH_S


func has_board(player: int) -> bool:
	return _boards.has(player) \
			and Time.get_ticks_msec() - int(_boards[player].seen) < TIMEOUT_MS


## Load on the board in kg.
func total(player: int) -> float:
	if has_board(player):
		return _boards[player].total
	if player == 1:
		return KEYBOARD_WEIGHT * (1.4 if _kb_push > 0.0 else 1.0)
	return 0.0


## Forward / back lean from -1 (heels) to 1 (toes).
func lean(player: int) -> float:
	if has_board(player):
		return clampf(LEAN_SIGN * float(_boards[player].y) / LEAN_RANGE_CM, -1.0, 1.0)
	if player == 1:
		return _kb_lean
	return 0.0


func reset_keyboard() -> void:
	_kb_lean = 0.0
	_kb_push = 0.0


func _update_keyboard(delta: float) -> void:
	_kb_time += delta
	var push := 0.0
	if Input.is_key_pressed(KEY_UP):
		push += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		push -= 1.0
	var drift := sin(_kb_time * 0.9) * 0.5 + sin(_kb_time * 2.3 + 1.0) * 0.3
	_kb_lean = clampf(_kb_lean + (push * 1.6 + drift) * delta, -1.0, 1.0)
	_kb_push = maxf(_kb_push - delta, 0.0)
