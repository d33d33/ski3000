extends Node3D
## 3D hill, generated from the profile: a snowy valley around the landing
## slope, the in-run ramp, distance lines, trees and far mountains.
## Profile (x, y down) maps to 3D (x, -y); z is across the hill.

const HillProfile = preload("res://scripts/hill_profile.gd")

const TOWER_M := 1.5           # the in-run ramp stands this far above the snow
const INRUN_HALF := 1.4        # half width of the in-run ramp
const SIDE_RISE := 0.35        # how steeply the valley rises beside the hill
const ROW_M := 2.0             # terrain resolution along the hill
# Terrain columns beyond the edge of the hill, in metres
const EXTRA := [4.0, 10.0, 20.0, 35.0, 60.0, 100.0, 160.0]
const TREES := 900

const SNOW := Color(0.88, 0.91, 0.96)
const RAMP := Color(0.5, 0.53, 0.58)
const TRACK := Color(0.25, 0.35, 0.55)
const RAIL := Color(0.35, 0.12, 0.1)
const MARK := Color(0.2, 0.4, 0.9)
const K_MARK := Color(0.9, 0.15, 0.15)
const HS_MARK := Color(1.0, 0.75, 0.05)   # gold: the perfect-jump line
const TREE := Color(0.08, 0.22, 0.13)
const MOUNTAIN := Color(0.75, 0.8, 0.9)

var profile: HillProfile


static func to_3d(p: Vector2, z := 0.0) -> Vector3:
	return Vector3(p.x, -p.y, z)


func _ready() -> void:
	_build_terrain()
	_build_inrun()
	_build_markers()
	_build_trees()
	_build_mountains()


## Snow height at (x, z).
func height(x: float, z: float) -> float:
	var side := maxf(absf(z) - half_width(x), 0.0)
	return -_ground_y(x) + side * SIDE_RISE + sin(x * 0.04 + z * 0.07) * side * 0.06


## Profile depth of the snow along the line of the jump.
func _ground_y(x: float) -> float:
	if x < 0.0:
		return profile.inrun_y(x) + TOWER_M
	return profile.landing_y(x)


## Half width of the flat part of the hill.
func half_width(x: float) -> float:
	if x < 0.0:
		return lerpf(INRUN_HALF + 1.0, 10.0, smoothstep(-20.0, 0.0, x))
	return lerpf(10.0, 40.0, clampf(x / HillProfile.OUTRUN_X, 0.0, 1.0))


func _columns(x: float) -> PackedFloat32Array:
	var hw := half_width(x)
	var zs := PackedFloat32Array()
	for i in range(EXTRA.size() - 1, -1, -1):
		zs.append(-hw - EXTRA[i])
	for u in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		zs.append(hw * u)
	for e in EXTRA:
		zs.append(hw + e)
	return zs


func _build_terrain() -> void:
	var xs := PackedFloat32Array()
	var x := floorf((profile.inrun[0].x - 40.0) / ROW_M) * ROW_M
	while x <= HillProfile.LENGTH_X + 60.0:
		if x == 0.0:
			xs.append(-0.05)   # sharp step from the ramp's base to the landing slope
		xs.append(x)
		x += ROW_M

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for row_x in xs:
		var zs := _columns(row_x)
		n = zs.size()
		for z in zs:
			st.add_vertex(Vector3(row_x, height(row_x, z), z))
	for i in xs.size() - 1:
		for j in n - 1:
			var a := i * n + j
			var b := a + n
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
			st.add_index(a + 1)
	st.generate_normals()

	var terrain := MeshInstance3D.new()
	terrain.mesh = st.commit()
	terrain.material_override = material(SNOW)
	add_child(terrain)


## The in-run is a chain of boxes, one per metre, their top faces on the profile.
func _build_inrun() -> void:
	var ramp: Array[Transform3D] = []
	var tracks: Array[Transform3D] = []
	var rails: Array[Transform3D] = []      # unit boxes: hand rails and their posts
	var pts := profile.inrun
	var thick := TOWER_M + 1.0
	for i in range(0, pts.size() - 1, 2):
		var a := pts[i]
		var b := pts[mini(i + 2, pts.size() - 1)]
		var angle := (b - a).angle()
		var tilt := Basis(Vector3.BACK, -angle)
		var length := (b - a).length() + 0.05
		var seg := tilt.scaled_local(Vector3(length, 1, 1))
		var mid := to_3d((a + b) * 0.5)
		var up := Vector3(sin(angle), cos(angle), 0)
		ramp.append(Transform3D(seg, mid - up * thick * 0.5))
		for z in [-0.15, 0.15]:
			tracks.append(Transform3D(seg, mid + up * 0.015 + Vector3(0, 0, z)))
		for z in [-INRUN_HALF + 0.05, INRUN_HALF - 0.05]:
			var edge := mid + Vector3(0, 0, z)
			rails.append(Transform3D(tilt.scaled_local(Vector3(length, 0.06, 0.06)), edge + up * 0.9))
			if i % 8 == 0:
				rails.append(Transform3D(tilt.scaled_local(Vector3(0.06, 0.9, 0.06)), edge + up * 0.45))

	var ramp_box := BoxMesh.new()
	ramp_box.size = Vector3(1, thick, INRUN_HALF * 2.0)
	add_child(multimesh(ramp_box, ramp, RAMP))
	var track_box := BoxMesh.new()
	track_box.size = Vector3(1, 0.03, 0.08)
	add_child(multimesh(track_box, tracks, TRACK))
	add_child(multimesh(BoxMesh.new(), rails, RAIL))


## A line across the slope every 10 m, numbered every 20 m. The K-point is
## red and the hill size (a perfect jump) gold.
func _build_markers() -> void:
	var lines: Array[Transform3D] = []
	var colors := PackedColorArray()
	for d in range(20, HillProfile.HILL_SIZE + 50, 10):
		var x := profile.distance_x(d)
		var y := -profile.landing_y(x)
		var hw := half_width(x)
		var special := d == HillProfile.K_POINT or d == HillProfile.HILL_SIZE
		var color := MARK
		if d == HillProfile.K_POINT:
			color = K_MARK
		elif d == HillProfile.HILL_SIZE:
			color = HS_MARK
		var tilt := Basis(Vector3.BACK, -profile.landing_angle(x))
		lines.append(Transform3D(tilt.scaled_local(Vector3(0.8 if special else 0.3, 0.05, hw * 2.0)),
				Vector3(x, y + 0.02, 0)))
		colors.append(color)
		if d % 20 != 0 and not special:
			continue

		for side in [-1.0, 1.0]:
			var label := Label3D.new()
			label.text = str(d)
			label.font_size = 96
			label.outline_size = 24
			label.pixel_size = 0.02
			label.modulate = color
			label.outline_modulate = Color.WHITE
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position = Vector3(x, y + 1.5, side * (hw + 1.5))
			add_child(label)

	add_child(multimesh(BoxMesh.new(), lines, Color.WHITE, colors))


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000
	var xforms: Array[Transform3D] = []
	var x_min := profile.inrun[0].x - 40.0
	while xforms.size() < TREES:
		var x := rng.randf_range(x_min, HillProfile.LENGTH_X + 60.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var z := side * (half_width(x) + rng.randf_range(12.0, 95.0))   # clear of the banners and crowd
		var size := rng.randf_range(0.7, 1.6)
		xforms.append(Transform3D(Basis.from_scale(Vector3.ONE * size),
				Vector3(x, height(x, z) + 2.5 * size, z)))

	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.6
	cone.height = 5.0
	cone.radial_segments = 6
	cone.rings = 1
	add_child(multimesh(cone, xforms, TREE))


func _build_mountains() -> void:
	var base := -profile.landing_y(HillProfile.LENGTH_X) - 30.0
	var end := HillProfile.LENGTH_X
	var xforms: Array[Transform3D] = []
	# x, z, width scale, height scale
	for m in [Vector4(end + 500, -700, 1.0, 1.2), Vector4(end + 800, 250, 1.4, 1.0),
			Vector4(end + 400, 800, 1.1, 0.9), Vector4(-500, -800, 1.2, 1.1),
			Vector4(-450, 750, 1.0, 1.3), Vector4(end + 1100, -100, 1.6, 1.4)]:
		xforms.append(Transform3D(Basis.from_scale(Vector3(m.z, m.w, m.z)),
				Vector3(m.x, base + 200.0 * m.w, m.y)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 380.0
	cone.height = 400.0
	cone.radial_segments = 7
	cone.rings = 1
	add_child(multimesh(cone, xforms, MOUNTAIN))


## Many copies of one mesh in a single draw call. With colors, each copy gets
## its own color; otherwise they all use color.
static func multimesh(mesh: Mesh, xforms: Array[Transform3D], color: Color,
		colors := PackedColorArray()) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material(Color.WHITE if mm.use_colors else color, mm.use_colors)
	return mmi


static func material(color: Color, vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex_colors
	m.roughness = 0.9
	return m
