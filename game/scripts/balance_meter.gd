extends Control
## Vertical gauge of forward / back lean: keep the marker in the green band.

var lean := 0.0
var dead_zone := 0.15
var color := Color.WHITE       # the player's color, on the frame


func _draw() -> void:
	var mid := size.y * 0.5
	var band := dead_zone * mid
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(0, mid - band, size.x, band * 2.0), Color(0.3, 0.8, 0.3, 0.8))
	var y := mid - lean * mid          # toes up, heels down
	draw_rect(Rect2(-4, y - 4, size.x + 8, 8), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), color, false, 3.0)
