extends Node3D
## The things that make it look like a real venue: start gate and starter's
## hut, banners along the landing slope and outrun, the judges' tower, and
## a crowd behind the finish fence. All placed from the hill's shape.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Hill3D = preload("res://scripts/hill_3d.gd")

const BANNER_STEP := 3.2       # banner length along x, metres
const BANNER_TEXT := "SKI 3000"
const BANNER_COLORS := [
	Color(0.15, 0.35, 0.85), Color(0.9, 0.2, 0.15), Color(0.95, 0.8, 0.15),
	Color(0.95, 0.95, 0.95), Color(0.15, 0.6, 0.3),
]
const SHIRT_COLORS := [
	Color(0.85, 0.15, 0.15), Color(0.15, 0.3, 0.8), Color(0.95, 0.75, 0.1),
	Color(0.1, 0.55, 0.3), Color(0.9, 0.9, 0.9), Color(0.2, 0.2, 0.25), Color(0.85, 0.4, 0.1),
]
const CROWD := 400

const GATE := Color(0.85, 0.15, 0.15)
const WOOD := Color(0.5, 0.28, 0.16)
const ROOF := Color(0.28, 0.12, 0.1)
const CONCRETE := Color(0.62, 0.62, 0.65)
const GLASS := Color(0.12, 0.22, 0.35)
const SKIN := Color(0.95, 0.78, 0.62)

var hill: Hill3D


func _ready() -> void:
	_build_start()
	_build_banners()
	_build_judges_tower()
	_build_finish()


## Gate across the top of the in-run, just ahead of the jumper, and the
## starter's hut beside it.
func _build_start() -> void:
	var gate := Hill3D.to_3d(hill.profile.inrun_point(1.5))
	var half := Hill3D.INRUN_HALF + 0.15
	for z in [-half, half]:
		_box(Vector3(0.15, 2.8, 0.15), gate + Vector3(0, 1.4, z), GATE)
	_box(Vector3(0.25, 0.5, half * 2.0 + 0.15), gate + Vector3(0, 2.8, 0), GATE)
	var label := _label("START", 48)
	label.rotation.y = -PI / 2.0     # readable from behind the jumper
	label.position = gate + Vector3(-0.14, 2.8, 0)
	add_child(label)

	# On a platform off the side of the tower, ahead-left of the camera
	var beside := Hill3D.to_3d(hill.profile.inrun_point(6.0))
	var hut := Vector3(beside.x, beside.y - 0.3, -(Hill3D.INRUN_HALF + Hill3D.WALL_THICK + 1.8))
	var ground := hill.height(hut.x, hut.z) - 1.0
	_box(Vector3(0.6, hut.y - ground, 0.6), Vector3(hut.x, (hut.y + ground) * 0.5, hut.z), Hill3D.STEEL)
	_box(Vector3(3.6, 0.4, 3.6), hut + Vector3(0, -0.2, 0), Hill3D.STEEL)
	_box(Vector3(3, 2.6, 3), hut + Vector3(0, 1.3, 0), WOOD)
	_box(Vector3(3.6, 0.3, 3.6), hut + Vector3(0, 2.75, 0), ROOF)


## Advertising boards along both edges of the landing slope and outrun.
func _build_banners() -> void:
	var xforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var x := 12.0
	var i := 0
	while x < HillProfile.LENGTH_X - 20.0:
		var x2 := x + BANNER_STEP
		var edge := hill.half_width((x + x2) * 0.5) + 0.6
		for side in [-1.0, 1.0]:
			var z: float = side * edge
			var a := Vector3(x, hill.height(x, z), z)
			var b := Vector3(x2, hill.height(x2, z), z)
			var tilt := Basis(Vector3.BACK, atan2(b.y - a.y, b.x - a.x))
			var center := (a + b) * 0.5 + Vector3(0, 0.55, 0)
			xforms.append(Transform3D(tilt.scaled_local(Vector3(a.distance_to(b) - 0.15, 1, 1)), center))
			colors.append(BANNER_COLORS[(i + (0 if side < 0.0 else 2)) % BANNER_COLORS.size()])
			if i % 8 == 1:
				# Text on the side facing the hill
				var label := _label(BANNER_TEXT, 56)
				label.basis = tilt if side < 0.0 else tilt * Basis(Vector3.UP, PI)
				label.position = center - Vector3(0, 0, side * 0.05)
				add_child(label)
		x = x2
		i += 1

	var board := BoxMesh.new()
	board.size = Vector3(1, 1, 0.08)
	add_child(Hill3D.multimesh(board, xforms, Color.WHITE, colors))


## Beside the landing zone, looking down on the K-point.
func _build_judges_tower() -> void:
	var x := hill.profile.distance_x(HillProfile.K_POINT) - 12.0
	var z := -(hill.half_width(x) + 10.0)
	var ground := minf(hill.height(x + 2.5, z + 2.5), hill.height(x + 2.5, z - 2.5)) - 1.0
	var top := maxf(-hill.profile.landing_y(x) + 14.0, ground + 8.0)
	_box(Vector3(5, top - ground, 5), Vector3(x, (top + ground) * 0.5, z), CONCRETE)
	_box(Vector3(6, 2.4, 6.5), Vector3(x, top + 1.2, z), GLASS)
	_box(Vector3(6.8, 0.35, 7.2), Vector3(x, top + 2.55, z), ROOF)


## Fence across the end of the outrun, with the crowd behind it and along
## the sides of the outrun.
func _build_finish() -> void:
	var fence_x := HillProfile.LENGTH_X - 15.0
	var hw := hill.half_width(fence_x)
	var xforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var z := -hw
	var i := 0
	while z < hw:
		var center := Vector3(fence_x, hill.height(fence_x, z + 2.0) + 0.55, z + 2.0)
		xforms.append(Transform3D(Basis(Vector3.UP, PI / 2.0).scaled_local(Vector3(3.85, 1, 1)), center))
		colors.append(BANNER_COLORS[i % BANNER_COLORS.size()])
		z += 4.0
		i += 1
	var board := BoxMesh.new()
	board.size = Vector3(1, 1, 0.08)
	add_child(Hill3D.multimesh(board, xforms, Color.WHITE, colors))

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var bodies: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var shirts := PackedColorArray()
	for n in CROWD:
		var p: Vector3
		if n % 2 == 0:
			p = Vector3(rng.randf_range(fence_x + 1.5, fence_x + 12.0), 0, rng.randf_range(-hw, hw))
		else:
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			p.x = rng.randf_range(HillProfile.OUTRUN_X - 10.0, fence_x)
			p.z = side * (hill.half_width(p.x) + rng.randf_range(1.5, 8.0))
		p.y = hill.height(p.x, p.z)
		bodies.append(Transform3D(Basis(), p + Vector3(0, 0.8, 0)))
		heads.append(Transform3D(Basis(), p + Vector3(0, 1.72, 0)))
		shirts.append(SHIRT_COLORS[rng.randi() % SHIRT_COLORS.size()])

	var body := CapsuleMesh.new()
	body.radius = 0.25
	body.height = 1.6
	body.radial_segments = 6
	body.rings = 1
	add_child(Hill3D.multimesh(body, bodies, Color.WHITE, shirts))
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	head.radial_segments = 6
	head.rings = 3
	add_child(Hill3D.multimesh(head, heads, SKIN))


func _box(size: Vector3, center: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var part := MeshInstance3D.new()
	part.mesh = box
	part.material_override = Hill3D.material(color)
	part.position = center
	add_child(part)


func _label(text: String, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.01
	label.outline_size = 12
	label.modulate = Color.WHITE
	label.outline_modulate = Color.BLACK
	return label
