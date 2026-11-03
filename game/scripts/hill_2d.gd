extends Node2D
## Side view of the hill, drawn in metres straight from the profile.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Jump = preload("res://scripts/jump.gd")

const SNOW := Color(0.96, 0.97, 1.0)
const TRACK := Color(0.45, 0.55, 0.7)
const MARK := Color(0.2, 0.4, 0.9)
const K_MARK := Color(0.9, 0.15, 0.15)
const PUSH_RED := Color(1.0, 0.12, 0.1)

var profile: HillProfile


func _draw() -> void:
	var step := HillProfile.STEP
	var length := HillProfile.LENGTH_X
	var bottom := profile.landing_y(length) + 60.0
	var hill := PackedVector2Array(profile.inrun)
	for i in int(length / step) + 1:
		hill.append(Vector2(i * step, profile.landing_y(i * step)))
	hill.append(Vector2(length, bottom))
	hill.append(Vector2(profile.inrun[0].x, bottom))
	draw_colored_polygon(hill, SNOW)

	draw_polyline(profile.inrun, TRACK, 0.4)
	var window := PackedVector2Array()       # where to push off
	for i in profile.inrun.size():
		if i * step >= profile.inrun_length - Jump.PUSH_WINDOW_M:
			window.append(profile.inrun[i])
	draw_polyline(window, PUSH_RED, 0.6)
	draw_line(Vector2.ZERO, Vector2(0, HillProfile.EDGE_DROP), K_MARK, 0.3)
	for d in range(20, HillProfile.HILL_SIZE + 50, 10):
		var x := profile.distance_x(d)
		var y := profile.landing_y(x)
		var k := d == HillProfile.K_POINT
		draw_line(Vector2(x, y), Vector2(x, y - (2.5 if k else 1.0)), K_MARK if k else MARK, 0.3)
