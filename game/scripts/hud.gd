extends CanvasLayer
## On-screen text and balance gauge, shared by the 2D and 3D views.

const Jump = preload("res://scripts/jump.gd")
const BalanceMeter = preload("res://scripts/balance_meter.gd")

var message: Label
var stats: Label
var meter: BalanceMeter


func _ready() -> void:
	message = Label.new()
	message.anchor_right = 1.0
	message.offset_top = 40
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 44)
	message.add_theme_constant_override("outline_size", 10)
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(message)

	stats = Label.new()
	stats.position = Vector2(24, 20)
	stats.add_theme_font_size_override("font_size", 22)
	stats.add_theme_constant_override("outline_size", 6)
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(stats)

	meter = BalanceMeter.new()
	meter.dead_zone = Jump.DEAD_ZONE
	meter.anchor_left = 1.0
	meter.anchor_right = 1.0
	meter.anchor_top = 0.5
	meter.anchor_bottom = 0.5
	meter.offset_left = -80
	meter.offset_right = -44
	meter.offset_top = -160
	meter.offset_bottom = 160
	add_child(meter)


func refresh(jump: Jump) -> void:
	message.text = jump.message()
	meter.lean = jump.lean
	meter.queue_redraw()
	var source := "Balance Board" if BoardInput.has_board(jump.player) \
			else "Keyboard: Up/Down to balance, Space to push off"
	stats.text = "Speed %d km/h\nBest %.1f m\n%s" % [roundi(jump.speed_kmh()), jump.best, source]
