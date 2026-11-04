extends Node3D
## 3D hill, generated from the profile: a snowy valley around the landing
## slope, the in-run ramp, distance lines, trees and far mountains.
## Profile (x, y down) maps to 3D (x, -y); z is across the hill.

const HillProfile = preload("res://scripts/hill_profile.gd")
const Jump = preload("res://scripts/jump.gd")

const INRUN_HALF := 3.2        # half width of the in-run deck
# One per player, across the in-run (Race.PLAYERS). Seen from behind, players
# 1 and 3 are on the left, 2 and 4 on the right, like their HUD panels.
const LANES := [-2.4, 2.4, -0.8, 0.8]
const DECK_M := 1.0            # deck thickness
const WALL_M := 1.0            # side walls stand this high above the deck
const WALL_THICK := 0.3
const PILLAR_STEP_M := 8.0     # a pair of tower legs every this many metres
const PILLAR_SPLAY := 0.12     # how much the legs spread per metre of height
const BRACE_STEP_M := 10.0
const RIDGE_FALL := 0.3        # around the top, the snow falls away beside the hill...
const SIDE_RISE := 0.15        # ...and further down it rises into a valley
const ROW_M := 2.0             # terrain resolution along the hill
# Terrain columns beyond the edge of the hill, in metres
const EXTRA := [4.0, 10.0, 20.0, 35.0, 60.0, 100.0, 160.0]
const TREES := 900

const SNOW := Color(0.88, 0.91, 0.96)
const RAMP := Color(0.62, 0.65, 0.7)
const TRACK := Color(0.25, 0.35, 0.55)
const WALL := Color(0.3, 0.42, 0.55)
const RAIL := Color(0.82, 0.86, 0.9)
const STEEL := Color(0.32, 0.38, 0.45)
const PUSH_RED := Color(1.0, 0.12, 0.1)
const MARK := Color(0.2, 0.4, 0.9)
const K_MARK := Color(0.9, 0.15, 0.15)
const HS_MARK := Color(1.0, 0.75, 0.05)   # gold: the perfect-jump line
const TREE := Color(0.08, 0.22, 0.13)
const MOUNTAIN := Color(0.75, 0.8, 0.9)

var profile: HillProfile


static func to_3d(p: Vector2, z := 0.0) -> Vector3:
	return Vector3(p.x, -p.y, z)


## Across-the-hill position of a player's lane; index from 0.
static func lane_z(index: int) -> float:
	return LANES[index]


func _ready() -> void:
	_build_terrain()
	_build_inrun()
	_build_markers()
	_build_trees()
	_build_mountains()


## Snow height at (x, z).
func height(x: float, z: float) -> float:
	var side := maxf(absf(z) - half_width(x), 0.0)
	var slope := lerpf(-RIDGE_FALL, SIDE_RISE, smoothstep(-20.0, 200.0, x))
	return -_ground_y(x) + side * slope + sin(x * 0.04 + z * 0.07) * side * 0.06


## Profile depth of the snow along the line of the jump: a plateau level
## with the top of the landing slope, with the in-run tower standing on it.
func _ground_y(x: float) -> float:
	return profile.landing_y(maxf(x, 0.0))


## Half width of the flat part of the hill.
func half_width(x: float) -> float:
	if x < 0.0:
		return lerpf(INRUN_HALF + 1.0, 10.0, smoothstep(-4.0, 0.0, x))   # a narrow ridge under the tower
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


## The in-run is a deck on a steel tower, built from boxes one metre long:
## the deck, two tracks, side walls with a rail on top, and splayed pillars.
func _build_inrun() -> void:
	var deck: Array[Transform3D] = []
	var tracks: Array[Transform3D] = []
	var walls: Array[Transform3D] = []      # unit boxes from here on
	var rails: Array[Transform3D] = []
	var steel: Array[Transform3D] = []
	var glow: Array[Transform3D] = []       # red edges of the push window
	var pts := profile.inrun
	var window_start := profile.inrun_length - Jump.PUSH_WINDOW_M
	var wall_z := INRUN_HALF + WALL_THICK * 0.5
	var pillar_every := int(PILLAR_STEP_M / HillProfile.STEP)
	for i in range(0, pts.size() - 1, 2):
		var a := pts[i]
		var b := pts[mini(i + 2, pts.size() - 1)]
		var angle := (b - a).angle()
		var tilt := Basis(Vector3.BACK, -angle)
		var length := (b - a).length() + 0.05
		var seg := tilt.scaled_local(Vector3(length, 1, 1))
		var mid := to_3d((a + b) * 0.5)
		var up := Vector3(sin(angle), cos(angle), 0)
		deck.append(Transform3D(seg, mid - up * DECK_M * 0.5))
		for lane in LANES:
			for z in [-0.15, 0.15]:
				tracks.append(Transform3D(seg, mid + up * 0.015 + Vector3(0, 0, lane + z)))
		for side in [-1.0, 1.0]:
			var wall := mid + Vector3(0, 0, side * wall_z)
			walls.append(Transform3D(tilt.scaled_local(Vector3(length, WALL_M + DECK_M, WALL_THICK)),
					wall + up * (WALL_M - DECK_M) * 0.5))
			rails.append(Transform3D(tilt.scaled_local(Vector3(length, 0.08, WALL_THICK + 0.1)),
					wall + up * (WALL_M + 0.04)))
			if i * HillProfile.STEP >= window_start:
				glow.append(Transform3D(tilt.scaled_local(Vector3(length, 0.03, 0.2)),
						mid + up * 0.03 + Vector3(0, 0, side * (INRUN_HALF - 0.12))))
		if i % pillar_every == 0:
			_add_pillars(steel, mid - up * DECK_M)

	var deck_box := BoxMesh.new()
	deck_box.size = Vector3(1, DECK_M, INRUN_HALF * 2.0)
	add_child(multimesh(deck_box, deck, RAMP))
	var track_box := BoxMesh.new()
	track_box.size = Vector3(1, 0.03, 0.08)
	add_child(multimesh(track_box, tracks, TRACK))
	add_child(multimesh(BoxMesh.new(), walls, WALL))
	add_child(multimesh(BoxMesh.new(), rails, RAIL))
	add_child(multimesh(BoxMesh.new(), steel, STEEL))
	var edges := multimesh(BoxMesh.new(), glow, PUSH_RED)
	edges.material_override = glow_material(PUSH_RED)
	add_child(edges)
	_build_push_zone()


## Two legs under the deck at `under`, splayed outwards, with cross braces.
func _add_pillars(steel: Array[Transform3D], under: Vector3) -> void:
	var ground := height(under.x, 0.0) - 1.0      # sunk into the snow
	var tall := under.y - ground
	if tall < 1.0:
		return
	var leg_z := INRUN_HALF - 0.4
	for side in [-1.0, 1.0]:
		var top := Vector3(under.x, under.y, side * leg_z)
		var foot := Vector3(under.x, ground, side * (leg_z + tall * PILLAR_SPLAY))
		var d := top - foot
		var turn := Basis(Quaternion(Vector3.UP, d.normalized()))
		steel.append(Transform3D(turn * Basis.from_scale(Vector3(0.6, d.length(), 0.6)), (top + foot) * 0.5))
	var y := ground + BRACE_STEP_M
	while y < under.y - 2.0:
		var span := 2.0 * (leg_z + (under.y - y) * PILLAR_SPLAY)
		steel.append(Transform3D(Basis.from_scale(Vector3(0.3, 0.3, span)), Vector3(under.x, y, 0)))
		y += BRACE_STEP_M


## The push window glows red, deepening towards the lip, so you can see
## where to stand up.
func _build_push_zone() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := profile.inrun_length - Jump.PUSH_WINDOW_M
	var rows := int(Jump.PUSH_WINDOW_M / HillProfile.STEP) + 1
	for r in rows:
		var s := minf(start + r * HillProfile.STEP, profile.inrun_length)
		var a := profile.inrun_angle(s)
		var p := to_3d(profile.inrun_point(s)) + Vector3(sin(a), cos(a), 0) * 0.025
		var color := Color(PUSH_RED, 0.85 * smoothstep(0.0, 1.0, float(r) / (rows - 1)))
		for z in [-INRUN_HALF, INRUN_HALF]:
			st.set_color(color)
			st.add_vertex(p + Vector3(0, 0, z))
	for r in rows - 1:
		var i := r * 2
		st.add_index(i)
		st.add_index(i + 2)
		st.add_index(i + 1)
		st.add_index(i + 1)
		st.add_index(i + 2)
		st.add_index(i + 3)
	var zone := MeshInstance3D.new()
	zone.mesh = st.commit()
	var m := glow_material(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zone.material_override = m
	add_child(zone)

	# A solid band right at the lip
	var band := BoxMesh.new()
	band.size = Vector3(0.4, 0.04, INRUN_HALF * 2.0)
	var lip := MeshInstance3D.new()
	lip.mesh = band
	lip.material_override = glow_material(PUSH_RED)
	var a := profile.inrun_angle(profile.inrun_length)
	lip.position = to_3d(profile.inrun_point(profile.inrun_length - 0.2)) + Vector3(sin(a), cos(a), 0) * 0.03
	lip.rotation.z = -a
	add_child(lip)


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
	# x, z, width scale, height scale. Their tops stay well below the lip, so
	# the in-run tower looks out over them.
	for m in [Vector4(end + 500, -700, 1.0, 0.5), Vector4(end + 800, 250, 1.4, 0.46),
			Vector4(end + 400, 800, 1.1, 0.44), Vector4(-500, -800, 1.2, 0.52),
			Vector4(-450, 750, 1.0, 0.5), Vector4(end + 1100, -100, 1.6, 0.55)]:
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


## Flat bright color that ignores the light, so it looks lit up.
static func glow_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func material(color: Color, vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex_colors
	m.roughness = 0.9
	return m
