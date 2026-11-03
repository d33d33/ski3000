extends CanvasLayer
## On-screen text and balance gauges, shared by the 2D and 3D views: the
## race's message in the middle, and for each player a panel and a gauge on
## their side of the screen (player 1 left, player 2 right).

const Jump = preload("res://scripts/jump.gd")
const Race = preload("res://scripts/race.gd")
const BalanceMeter = preload("res://scripts/balance_meter.gd")

var message: Label
var panels: Array[Label] = []
var meters: Array[BalanceMeter] = []


func _ready() -> void:
	message = Label.new()
	message.anchor_right = 1.0
	message.offset_top = 40
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 44)
	message.add_theme_constant_override("outline_size", 10)
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(message)

	for i in Race.PLAYERS:
		var right := i % 2 == 1
		var panel := Label.new()
		panel.add_theme_font_size_override("font_size", 20)
		panel.add_theme_constant_override("outline_size", 8)
		panel.add_theme_color_override("font_outline_color", Race.COLORS[i].darkened(0.3))
		if right:
			panel.anchor_left = 1.0
			panel.anchor_right = 1.0
			panel.offset_left = -440
			panel.offset_right = -24
			panel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		else:
			panel.offset_left = 24
			panel.offset_right = 440
		panel.offset_top = 20
		panels.append(panel)
		add_child(panel)

		var meter := BalanceMeter.new()
		meter.color = Race.COLORS[i]
		meter.anchor_top = 0.5
		meter.anchor_bottom = 0.5
		meter.offset_top = -160
		meter.offset_bottom = 160
		if right:
			meter.anchor_left = 1.0
			meter.anchor_right = 1.0
			meter.offset_left = -80
			meter.offset_right = -44
		else:
			meter.offset_left = 44
			meter.offset_right = 80
		meters.append(meter)
		add_child(meter)


func refresh(race: Race) -> void:
	message.text = race.message()
	for i in race.jumps.size():
		var jump := race.jumps[i]
		var playing := jump.is_present() or jump.is_racing()
		meters[i].visible = playing
		meters[i].lean = jump.lean
		meters[i].target = jump.target_lean()
		meters[i].dead_zone = jump.dead_zone()
		meters[i].queue_redraw()
		if not playing:
			panels[i].text = "Player %d\nStep on board %d to play,\nor keyboard: %s" \
					% [jump.player, jump.player, BoardInput.KEY_HINTS[jump.player]]
			continue
		var source: String = "Balance Board" if BoardInput.has_board(jump.player) \
				else "Keyboard: " + BoardInput.KEY_HINTS[jump.player]
		var title := "Player %d" % jump.player
		if jump.state >= Jump.State.READY:
			title += "  -  " + Jump.LEVELS[jump.level].name
		panels[i].text = "%s\n%s\nSpeed %d km/h   Best %.1f m\n%s" \
				% [title, jump.message(), roundi(jump.speed_kmh()), jump.best, source]
