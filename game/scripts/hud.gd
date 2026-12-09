extends CanvasLayer
## On-screen text and balance gauges, shared by the 2D and 3D views: the
## race's message in the middle, and for each player a panel and a gauge on
## their side of the screen. Players 1 and 3 are on the left, 2 and 4 on the
## right, like their lanes; 1 and 2 have the top panels and outer gauges,
## 3 and 4 the bottom panels and inner gauges. The day's record sits at the
## bottom, between the panels.

const Jump = preload("res://scripts/jump.gd")
const Race = preload("res://scripts/race.gd")
const BalanceMeter = preload("res://scripts/balance_meter.gd")

var message: Label
var record: Label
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

	record = Label.new()
	record.anchor_top = 1.0
	record.anchor_bottom = 1.0
	record.anchor_right = 1.0
	record.offset_top = -64
	record.offset_bottom = -20
	record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	record.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	record.add_theme_font_size_override("font_size", 28)
	record.add_theme_constant_override("outline_size", 8)
	record.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(record)

	for i in Race.PLAYERS:
		var right := i % 2 == 1
		var inner := i >= 2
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
		if inner:
			panel.anchor_top = 1.0
			panel.anchor_bottom = 1.0
			panel.offset_top = -150
			panel.offset_bottom = -20
			panel.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		else:
			panel.offset_top = 20
		panels.append(panel)
		add_child(panel)

		var meter := BalanceMeter.new()
		meter.color = Race.COLORS[i]
		meter.anchor_top = 0.5
		meter.anchor_bottom = 0.5
		meter.offset_top = -160
		meter.offset_bottom = 160
		var edge := 92.0 if inner else 44.0       # distance from the screen edge
		if right:
			meter.anchor_left = 1.0
			meter.anchor_right = 1.0
			meter.offset_left = -edge - 36.0
			meter.offset_right = -edge
		else:
			meter.offset_left = edge
			meter.offset_right = edge + 36.0
		meters.append(meter)
		add_child(meter)


func refresh(race: Race) -> void:
	message.text = race.message()
	var best := race.day_record()
	record.text = "Record : " + Jump.metres(best) if best > 0.0 else ""
	for i in race.jumps.size():
		var jump := race.jumps[i]
		var playing := race.is_shown(jump)
		meters[i].visible = playing
		meters[i].lean = jump.lean
		meters[i].target = jump.target_lean()
		meters[i].dead_zone = jump.dead_zone()
		meters[i].queue_redraw()
		if not jump.is_present() and not jump.is_racing():
			panels[i].text = "Joueur %d\nBoard non connectée" % jump.player
			continue
		if not playing:
			panels[i].text = "Joueur %d\nAttends le prochain départ" % jump.player
			continue
		var title := "Joueur %d" % jump.player
		if jump.state >= Jump.State.READY:
			title += "  -  " + Jump.LEVELS[jump.level].name
		panels[i].text = "%s\n%s" % [title, jump.message()]
