extends Node2D
## Hill profile, in metres. The take-off lip is at (0, 0), +x is downhill
## and +y is down (Godot's 2D convention).

const TABLE_M := 7.0           # flat-ish part just before the lip
const CURVE_M := 30.0          # transition from the steep part to the table
const STRAIGHT_M := 60.0       # steep top part of the in-run
const TABLE_DEG := 11.0
const INRUN_DEG := 35.0
const EDGE_DROP := 3.0         # the landing slope starts this far below the lip
const K_POINT := 90            # "par" distance, in metres along the slope
const STEP := 0.5              # profile sampling, metres
const LENGTH_X := 260.0

const SNOW := Color(0.96, 0.97, 1.0)
const TRACK := Color(0.45, 0.55, 0.7)
const MARK := Color(0.2, 0.4, 0.9)
const K_MARK := Color(0.9, 0.15, 0.15)

var inrun_length := TABLE_M + CURVE_M + STRAIGHT_M
var inrun := PackedVector2Array()        # from the start gate to the lip, every STEP
var _land_y := PackedFloat32Array()      # landing slope height at x = i * STEP
var _land_d := PackedFloat32Array()      # distance along the slope at x = i * STEP


func _init() -> void:
	_build_inrun()
	_build_landing()


func inrun_point(s: float) -> Vector2:
	var f := clampf(s, 0.0, inrun_length) / STEP
	var i := mini(int(f), inrun.size() - 2)
	return inrun[i].lerp(inrun[i + 1], f - i)


## Slope angle in radians at distance s from the start gate.
func inrun_angle(s: float) -> float:
	return deg_to_rad(_inrun_deg(inrun_length - s))


func landing_y(x: float) -> float:
	return _sample(_land_y, x)


func landing_angle(x: float) -> float:
	return deg_to_rad(_landing_deg(x))


## Jump distance for a landing at x, measured along the slope.
func landing_distance(x: float) -> float:
	return _sample(_land_d, x)


func _distance_x(d: float) -> float:
	for i in _land_d.size():
		if _land_d[i] >= d:
			return i * STEP
	return LENGTH_X


func _inrun_deg(from_lip: float) -> float:
	if from_lip < TABLE_M:
		return TABLE_DEG
	if from_lip < TABLE_M + CURVE_M:
		return lerpf(TABLE_DEG, INRUN_DEG, (from_lip - TABLE_M) / CURVE_M)
	return INRUN_DEG


func _landing_deg(x: float) -> float:
	if x < 35.0:
		return 36.0 * x / 35.0          # knoll
	if x < 100.0:
		return 36.0                     # landing zone
	if x < 160.0:
		return 36.0 * (1.0 - (x - 100.0) / 60.0)
	return 0.0                          # outrun


func _build_inrun() -> void:
	# Walk up from the lip, then reverse so the array starts at the gate.
	var p := Vector2.ZERO
	var pts: Array[Vector2] = [p]
	var d := 0.0
	while d < inrun_length:
		var a := deg_to_rad(_inrun_deg(d + STEP * 0.5))
		p -= Vector2(cos(a), sin(a)) * STEP
		pts.append(p)
		d += STEP
	pts.reverse()
	inrun = PackedVector2Array(pts)


func _build_landing() -> void:
	var y := EDGE_DROP
	var d := 0.0
	for i in int(LENGTH_X / STEP) + 1:
		_land_y.append(y)
		_land_d.append(d)
		var a := deg_to_rad(_landing_deg((i + 0.5) * STEP))
		y += tan(a) * STEP
		d += STEP / cos(a)


func _sample(values: PackedFloat32Array, x: float) -> float:
	var f := clampf(x, 0.0, LENGTH_X) / STEP
	var i := mini(int(f), values.size() - 2)
	return lerpf(values[i], values[i + 1], f - i)


func _draw() -> void:
	var bottom := _land_y[_land_y.size() - 1] + 60.0
	var hill := PackedVector2Array(inrun)
	for i in _land_y.size():
		hill.append(Vector2(i * STEP, _land_y[i]))
	hill.append(Vector2(LENGTH_X, bottom))
	hill.append(Vector2(inrun[0].x, bottom))
	draw_colored_polygon(hill, SNOW)

	draw_polyline(inrun, TRACK, 0.4)
	draw_line(Vector2.ZERO, Vector2(0, EDGE_DROP), K_MARK, 0.3)
	for d in range(20, 150, 10):
		var x := _distance_x(d)
		var y := landing_y(x)
		var tall := 2.5 if d == K_POINT else 1.0
		draw_line(Vector2(x, y), Vector2(x, y - tall), K_MARK if d == K_POINT else MARK, 0.3)
