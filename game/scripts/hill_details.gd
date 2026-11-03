extends Node3D
## The things that make it look like a real venue: the start bar, start
## house and stairs at the top, banners along the landing slope and outrun,
## the judges' tower, and a crowd behind the finish fence. All placed from
## the hill's shape.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Hill3D = preload("res://scripts/hill_3d.gd")
const Jumper3D = preload("res://scripts/jumper_3d.gd")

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
const HOUSE_GAP := 7.5         # start platform between the deck and the house: room for the camera
const HOUSE_DEPTH := 7.0
const HOUSE_H := 4.0           # low enough for the camera to circle over it
const ICICLES := 45
const STAIR_W := 1.4
const STAIRS_M := 30.0         # how far down the in-run the stairs go

const BAR := Color(0.75, 0.4, 0.15)
const CUSHION := Color(0.95, 0.78, 0.3)
const FRAME := Color(0.92, 0.94, 0.96)
const SNOW := Color(0.95, 0.97, 1.0)
const ICE := Color(0.82, 0.92, 1.0)
const STEP_GREEN := Color(0.45, 0.62, 0.25)
const HANDRAIL := Color(0.95, 0.85, 0.45)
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


## Top of the in-run, like the Wii one: the start bar the jumper sits on,
## the glass start house behind it, and stairs down both sides of the ramp.
func _build_start() -> void:
	var feet := Hill3D.to_3d(hill.profile.inrun_point(0.0))
	var stair_z := Hill3D.INRUN_HALF + Hill3D.WALL_THICK + STAIR_W * 0.5
	var outer := stair_z + STAIR_W * 0.5

	# Level start platform from the top of the deck back to the house
	_box(Vector3(HOUSE_GAP, Hill3D.DECK_M, outer * 2.0),
			feet + Vector3(-HOUSE_GAP * 0.5, -Hill3D.DECK_M * 0.5, 0), Hill3D.RAMP)

	# Start bar with a seat cushion, right under the sitting jumper's hips
	var bar := feet + Vector3(Jumper3D.SEAT_HIP.x, Jumper3D.SEAT_HIP.y - 0.23, 0)
	var across := Basis(Vector3.RIGHT, PI / 2.0)      # cylinders lie along z
	_part(_cylinder(0.05, Hill3D.INRUN_HALF * 2.0), Transform3D(across, bar), BAR)
	_part(_cylinder(0.13, 0.9), Transform3D(across, bar), CUSHION)
	for side in [-1.0, 1.0]:
		var post_h := bar.y - feet.y
		_box(Vector3(0.12, post_h, 0.12),
				Vector3(bar.x, feet.y + post_h * 0.5, side * (Hill3D.INRUN_HALF - 0.06)), BAR)

	_build_start_house(feet, outer)
	_build_stairs(stair_z)


func _build_start_house(feet: Vector3, outer: float) -> void:
	var front := feet.x - HOUSE_GAP
	var base := feet.y - Hill3D.DECK_M
	var width := outer * 2.0 + 2.0
	var roof := base + HOUSE_H
	_box(Vector3(HOUSE_DEPTH, HOUSE_H, width), Vector3(front - HOUSE_DEPTH * 0.5, base + HOUSE_H * 0.5, 0), CONCRETE)

	# Big windows across the front, split by white frames
	var sill := feet.y + 0.4
	var top := roof - 1.0
	_box(Vector3(0.1, top - sill, width - 1.0), Vector3(front + 0.03, (sill + top) * 0.5, 0), GLASS)
	var z := -width * 0.5 + 0.5
	while z <= width * 0.5 - 0.5:
		_box(Vector3(0.14, top - sill, 0.15), Vector3(front + 0.06, (sill + top) * 0.5, z), FRAME)
		z += 3.0

	# Roof overhanging the front, with snow on it and icicles under its edge
	_box(Vector3(HOUSE_DEPTH + 1.5, 0.5, width + 1.0), Vector3(front - HOUSE_DEPTH * 0.5 + 0.75, roof + 0.25, 0), CONCRETE)
	_box(Vector3(HOUSE_DEPTH + 1.5, 0.35, width + 1.0), Vector3(front - HOUSE_DEPTH * 0.5 + 0.75, roof + 0.67, 0), SNOW)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var icicles: Array[Transform3D] = []
	for i in ICICLES:
		var length := rng.randf_range(0.3, 1.3)
		var at := Vector3(front + 1.4 + rng.randf_range(-0.1, 0.1),
				roof - length * 0.5, rng.randf_range(-width * 0.5, width * 0.5))
		icicles.append(Transform3D(Basis.from_scale(Vector3(1, length, 1)), at))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.07
	cone.bottom_radius = 0.0
	cone.height = 1.0
	cone.radial_segments = 5
	cone.rings = 1
	add_child(Hill3D.multimesh(cone, icicles, ICE))

	var label := _label("START", 96)
	label.rotation.y = PI / 2.0      # facing down the hill
	label.position = Vector3(front + 0.1, roof - 0.5, 0)
	add_child(label)

	# Two legs under the back of the house
	for side in [-1.0, 1.0]:
		var leg := Vector3(front - HOUSE_DEPTH + 0.5, 0, side * (width * 0.5 - 0.5))
		var ground := hill.height(leg.x, leg.z) - 1.0
		_box(Vector3(0.6, base - ground, 0.6), Vector3(leg.x, (base + ground) * 0.5, leg.z), Hill3D.STEEL)


## Stairs down both sides of the top of the in-run: concrete steps with green
## edges on a sloping slab, and a yellow hand rail on the outside.
func _build_stairs(stair_z: float) -> void:
	var parts: Array[Transform3D] = []
	var colors := PackedColorArray()
	var s := 0.0
	while s < STAIRS_M:
		var p := Hill3D.to_3d(hill.profile.inrun_point(s))
		for side in [-1.0, 1.0]:
			var z: float = side * stair_z
			parts.append(Transform3D(Basis.from_scale(Vector3(0.45, 0.3, STAIR_W)), p + Vector3(0, -0.15, z)))
			colors.append(CONCRETE)
			parts.append(Transform3D(Basis.from_scale(Vector3(0.06, 0.06, STAIR_W)), p + Vector3(0.2, 0.0, z)))
			colors.append(STEP_GREEN)
			if is_zero_approx(fmod(s, 2.0)):
				parts.append(Transform3D(Basis.from_scale(Vector3(0.06, 1.0, 0.06)),
						p + Vector3(0, 0.5, side * (stair_z + STAIR_W * 0.5 - 0.05))))
				colors.append(HANDRAIL)
		s += 0.5

	var a := hill.profile.inrun_angle(0.0)     # constant over the top of the in-run
	var tilt := Basis(Vector3.BACK, -a)
	var up := Vector3(sin(a), cos(a), 0)
	var mid := Hill3D.to_3d(hill.profile.inrun_point(STAIRS_M * 0.5))
	for side in [-1.0, 1.0]:
		parts.append(Transform3D(tilt.scaled_local(Vector3(STAIRS_M, 0.8, STAIR_W)),
				mid - up * 0.7 + Vector3(0, 0, side * stair_z)))
		colors.append(CONCRETE)
		parts.append(Transform3D(tilt.scaled_local(Vector3(STAIRS_M, 0.08, 0.08)),
				mid + Vector3(0, 1.0, side * (stair_z + STAIR_W * 0.5 - 0.05))))
		colors.append(HANDRAIL)
	add_child(Hill3D.multimesh(BoxMesh.new(), parts, Color.WHITE, colors))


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
	_part(box, Transform3D(Basis(), center), color)


func _part(mesh: Mesh, xform: Transform3D, color: Color) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = Hill3D.material(color)
	part.transform = xform
	add_child(part)


func _cylinder(radius: float, length: float) -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 12
	cylinder.rings = 1
	return cylinder


func _label(text: String, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.01
	label.outline_size = 12
	label.modulate = Color.WHITE
	label.outline_modulate = Color.BLACK
	return label
