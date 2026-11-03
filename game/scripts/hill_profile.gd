extends RefCounted
## Hill profile, in metres. The take-off lip is at (0, 0), +x is downhill
## and +y is down (Godot's 2D convention). The 3D view maps it to (x, -y).

const TABLE_M := 7.0           # flat-ish part just before the lip
const CURVE_M := 30.0          # transition from the steep part to the table
const STRAIGHT_M := 60.0       # steep top part of the in-run
const TABLE_DEG := 11.0
const INRUN_DEG := 35.0
const EDGE_DROP := 3.0         # the landing slope starts this far below the lip
const KNOLL_X := 60.0          # the slope steepens from flat to SLOPE_DEG over this
const SLOPE_DEG := 36.0
const SLOPE_END_X := 300.0     # then flattens out until OUTRUN_X
const OUTRUN_X := 380.0
const K_POINT := 240           # a great jump, in metres along the slope
const HILL_SIZE := 340         # a perfect one
const STEP := 0.5              # profile sampling, metres
const LENGTH_X := 480.0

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


## In-run height at x (x goes from inrun[0].x at the gate to 0 at the lip).
func inrun_y(x: float) -> float:
	for i in range(1, inrun.size()):
		if inrun[i].x >= x:
			var a := inrun[i - 1]
			var b := inrun[i]
			return lerpf(a.y, b.y, clampf((x - a.x) / (b.x - a.x), 0.0, 1.0))
	return 0.0


func landing_y(x: float) -> float:
	return _sample(_land_y, x)


func landing_angle(x: float) -> float:
	return deg_to_rad(_landing_deg(x))


## Jump distance for a landing at x, measured along the slope.
func landing_distance(x: float) -> float:
	return _sample(_land_d, x)


## Inverse of landing_distance: where on the slope a distance lands.
func distance_x(d: float) -> float:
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
	if x < KNOLL_X:
		return SLOPE_DEG * x / KNOLL_X
	if x < SLOPE_END_X:
		return SLOPE_DEG
	if x < OUTRUN_X:
		return SLOPE_DEG * (1.0 - (x - SLOPE_END_X) / (OUTRUN_X - SLOPE_END_X))
	return 0.0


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
