extends Control
## Vertical gauge of forward / back lean: keep the marker in the green band,
## which sits around the target lean (forward in the air), as close to the
## dark line in its middle as you can.

var lean := 0.0
var target := 0.0
var dead_zone := 0.15
var color := Color.WHITE       # the player's color, on the frame


func _draw() -> void:
	var mid := size.y * 0.5
	var band := dead_zone * mid
	var center := mid - target * mid
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.4))
	draw_line(Vector2(0, mid), Vector2(size.x, mid), Color(1, 1, 1, 0.3), 2.0)
	draw_rect(Rect2(0, center - band, size.x, band * 2.0), Color(0.3, 0.8, 0.3, 0.8))
	# Its exact middle: the closer, the further you fly.
	draw_line(Vector2(0, center), Vector2(size.x, center), Color(0.05, 0.4, 0.1), 3.0)
	var y := mid - lean * mid          # toes up, heels down
	draw_rect(Rect2(-4, y - 4, size.x + 8, 8), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), color, false, 3.0)
