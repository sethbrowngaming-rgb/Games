extends Node3D
## Builds the low-poly 3D sector from World and mirrors Sim state every frame (camera, weather, lights,
## wraiths, the Weaver, flares, pods, station windows). Reads the sim; never changes game rules.

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const World = preload("res://scripts/world.gd")
const WRAITH_SHADER = preload("res://shaders/wraith.gdshader")

const PRESETS := [
	{"sky": Color(0.40, 0.50, 0.66), "amb": Color(0.40, 0.47, 0.63), "amb_e": 0.4, "sun": Color(0.95, 0.92, 0.88),
		"sun_e": 0.6, "sun_pitch": -24.0, "fog": Color(0.50, 0.58, 0.72), "fog_d": 0.012},
	{"sky": Color(0.22, 0.26, 0.35), "amb": Color(0.32, 0.36, 0.48), "amb_e": 0.45, "sun": Color(0.78, 0.62, 0.58),
		"sun_e": 0.32, "sun_pitch": -9.0, "fog": Color(0.30, 0.34, 0.43), "fog_d": 0.03},
	{"sky": Color(0.04, 0.06, 0.11), "amb": Color(0.16, 0.21, 0.34), "amb_e": 0.45, "sun": Color(0.5, 0.6, 0.9),
		"sun_e": 0.1, "sun_pitch": -40.0, "fog": Color(0.09, 0.11, 0.17), "fog_d": 0.085},
]

var sim: Sim
var world: World
var camera: Camera3D
var env: Environment
var sun: DirectionalLight3D
var flash_light: SpotLight3D
var heater_light: OmniLight3D
var beacon_light: OmniLight3D
var beacon_mesh: MeshInstance3D
var station_lights: Array = []
var snow: Array = []
var breath: CPUParticles3D
var stalker_nodes: Dictionary = {}
var weaver_node: Node3D
var weaver_mat: ShaderMaterial
var weaver_ribbons: Array = []
var film_weaver_vis := -1.0   # film mode: >= 0 pins the Weaver's visibility for a shot
var flare_nodes: Dictionary = {}
var pod_nodes: Dictionary = {}
var window_mats: Array = []
var loot_mats: Dictionary = {}
var bridge_node: Node3D
var stakes_node: Node3D
var iceshed_light: OmniLight3D
var breaker_mat: StandardMaterial3D
var hatch_node: Node3D
var dish_light: OmniLight3D
var dish_lamp_mat: StandardMaterial3D
var mast_light: OmniLight3D
var console_mat: StandardMaterial3D
var gen_lamp_mat: StandardMaterial3D
var map_texture: ImageTexture
var phantom_nodes: Array = []
var soft_dot: Texture2D
var bob_t := 0.0
var shake := 0.0
var film_cam_active := false
var film_cam_pos := Vector3.ZERO
var film_cam_look := Vector3.FORWARD
var film_fov := 60.0
var anim_t := 0.0  # animation clock driven by frame delta (stays correct under Movie Maker)
var title_t := 0.0
var low_end := false
var indoor_blend := 0.0


func setup(p_sim: Sim, p_low_end: bool = false) -> void:
	sim = p_sim
	world = sim.world
	low_end = p_low_end
	soft_dot = _make_soft_dot()
	_build_environment()
	_build_terrain()
	_build_crevasse_fill()
	_build_buildings()
	_build_station_interior()
	_build_landmarks()
	_build_rocks()
	_build_bridge()
	_build_camera()
	_build_snow()
	_build_weaver()


func reset() -> void:
	## Drop per-run dynamic nodes (pods, wraiths, flares) so a new or loaded run rebuilds them.
	for d in pod_nodes.values():
		(d.root as Node3D).queue_free()
	pod_nodes.clear()
	for d in stalker_nodes.values():
		(d.root as Node3D).queue_free()
	stalker_nodes.clear()
	for d in flare_nodes.values():
		(d.root as Node3D).queue_free()
	flare_nodes.clear()
	for d in phantom_nodes:
		(d.root as Node3D).queue_free()
	phantom_nodes.clear()


# ======================================================================== helpers

func _mat(color: Color, rough: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m


func _emit(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _flat(mesh: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


func _mi(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	(parent if parent != null else self).add_child(m)
	return m


func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node3D = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mi(b, mat, pos, parent, rot)


func _cyl(top_r: float, bot_r: float, h: float, mat: Material, pos: Vector3, parent: Node3D = null, rot: Vector3 = Vector3.ZERO, segs: int = 8) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return _mi(_flat(c), mat, pos, parent, rot)


func _omni(color: Color, energy: float, rng: float, pos: Vector3, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	(parent if parent != null else self).add_child(l)
	return l


func gy(p: Vector2) -> float:
	return world.height(p.x, p.y)


func _hash(x: float, z: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)


func _make_soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


func _particle_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = soft_dot
	return m


# ======================================================================== environment

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = not low_end
	sun.directional_shadow_max_distance = 70.0
	sun.rotation_degrees = Vector3(-28, 35, 0)
	add_child(sun)
	_apply_preset(PRESETS[0])


func _apply_preset(p: Dictionary) -> void:
	env.background_color = p.sky
	env.ambient_light_color = p.amb
	env.ambient_light_energy = p.amb_e
	env.fog_light_color = p.fog
	env.fog_density = p.fog_d
	sun.light_color = p.sun
	sun.light_energy = p.sun_e
	sun.rotation_degrees.x = p.sun_pitch


func _blend_presets(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		if a[k] is Color:
			out[k] = (a[k] as Color).lerp(b[k], t)
		else:
			out[k] = lerpf(float(a[k]), float(b[k]), t)
	return out


func current_preset() -> Dictionary:
	var L: Array = sim.phase_len
	var t := sim.phase_time
	match sim.phase:
		R.PHASE_CALM:
			if sim.day > 1 and t < 15.0:
				return _blend_presets(PRESETS[2], PRESETS[0], smoothstep(0.0, 15.0, t))
			return _blend_presets(PRESETS[0], PRESETS[1], smoothstep(float(L[0]) - 35.0, float(L[0]), t))
		R.PHASE_STORM:
			return _blend_presets(PRESETS[1], PRESETS[2], smoothstep(float(L[1]) - 40.0, float(L[1]), t))
		_:
			return PRESETS[2]


# ======================================================================== terrain

func _build_terrain() -> void:
	var half := 262.0
	var n := 96 if low_end else 132
	var cell := half * 2.0 / n
	var verts: Array = []
	for j in n + 1:
		for i in n + 1:
			var x := -half + i * cell
			var z := -half + j * cell
			if i > 0 and i < n and j > 0 and j < n:
				x += (_hash(x, z) - 0.5) * cell * 0.45
				z += (_hash(z, x) - 0.5) * cell * 0.45
			verts.append(Vector3(x, world.ground_height(x, z), z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var a: Vector3 = verts[j * (n + 1) + i]
			var b: Vector3 = verts[j * (n + 1) + i + 1]
			var c: Vector3 = verts[(j + 1) * (n + 1) + i]
			var d: Vector3 = verts[(j + 1) * (n + 1) + i + 1]
			if (i + j) % 2 == 0:
				_tri(st, a, b, d)
				_tri(st, a, d, c)
			else:
				_tri(st, a, b, c)
				_tri(st, b, d, c)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	var cen := (a + b + c) / 3.0
	var walk := world.height(cen.x, cen.z)
	var depth := walk - cen.y
	var v := 0.93 + 0.07 * _hash(cen.x, cen.z)
	var col := Color(0.63 * v, 0.71 * v, 0.86 * v)
	var slope := 1.0 - nrm.y
	if slope > 0.22:
		col = col.lerp(Color(0.34, 0.38, 0.47), clampf((slope - 0.22) * 3.0, 0.0, 0.85))
	if depth > 0.8:
		col = col.lerp(Color(0.1, 0.16, 0.3), clampf(depth / 7.0, 0.0, 1.0))
	for p in [a, b, c]:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(p)


func _build_crevasse_fill() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := world.crevasse
	for i in range(pts.size() - 1):
		var steps := int(pts[i].distance_to(pts[i + 1]) / 3.0) + 1
		for k in steps:
			var p0 := pts[i].lerp(pts[i + 1], float(k) / steps)
			var p1 := pts[i].lerp(pts[i + 1], float(k + 1) / steps)
			if p0.distance_to(world.natural_bridge) < World.BRIDGE_RADIUS + 1.0:
				continue
			var dir := (p1 - p0).normalized()
			var nrm := Vector2(-dir.y, dir.x) * (World.CREVASSE_HALF - 0.6)
			var y0 := world.height(p0.x, p0.y) - 5.5
			var y1 := world.height(p1.x, p1.y) - 5.5
			var a := Vector3(p0.x + nrm.x, y0, p0.y + nrm.y)
			var b := Vector3(p0.x - nrm.x, y0, p0.y - nrm.y)
			var c := Vector3(p1.x + nrm.x, y1, p1.y + nrm.y)
			var d := Vector3(p1.x - nrm.x, y1, p1.y - nrm.y)
			for v in [a, b, c, b, d, c]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.02, 0.04, 0.09)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)


# ======================================================================== buildings

func _build_buildings() -> void:
	var colors := {"station": Color(0.36, 0.4, 0.46), "depot": Color(0.5, 0.4, 0.22), "workshop": Color(0.46, 0.33, 0.27),
		"iceshed": Color(0.34, 0.4, 0.46), "masthut": Color(0.48, 0.3, 0.24)}
	var trim := _mat(Color(0.16, 0.18, 0.21), 0.6, 0.4)
	var roof := _mat(Color(0.8, 0.84, 0.9), 0.95)
	var floor_m := _mat(Color(0.22, 0.2, 0.19), 0.95)
	var ceiling_m := _mat(Color(0.2, 0.19, 0.18), 0.95)
	var inner_m := _mat(Color(0.42, 0.38, 0.33), 0.95)
	for id in world.buildings:
		var b: Dictionary = world.buildings[id]
		var c: Vector2 = b.center
		var size: Vector2 = b.size
		var hgt := 3.4 if id == "station" else 2.6
		var base := gy(c)
		var wall_m := _mat(colors[id], 0.8, 0.1)
		var outer: Rect2 = (b.rect as Rect2).grow(0.35)
		for w in world.walls:
			var r: Rect2 = w
			if outer.encloses(r):
				var cen := r.get_center()
				_box(Vector3(r.size.x, hgt + 0.6, r.size.y), wall_m, Vector3(cen.x, base + hgt * 0.5 - 0.3, cen.y))
				_box(Vector3(r.size.x + 0.04, 0.18, r.size.y + 0.04), trim, Vector3(cen.x, base + 0.25, cen.y))
				_box(Vector3(r.size.x + 0.04, 0.14, r.size.y + 0.04), trim, Vector3(cen.x, base + hgt - 0.1, cen.y))
		_box(Vector3(size.x + 0.7, 0.3, size.y + 0.7), roof, Vector3(c.x, base + hgt + 0.15, c.y))
		_box(Vector3(size.x - 0.2, 0.08, size.y - 0.2), floor_m, Vector3(c.x, base + 0.04, c.y))
		_box(Vector3(size.x - 0.2, 0.06, size.y - 0.2), ceiling_m, Vector3(c.x, base + hgt - 0.03, c.y))
		# warm wainscot band inside so interiors read as rooms, not boxes
		var inr: Rect2 = b.inner
		for side in 4:
			var horiz := side < 2
			var along := inr.size.x if horiz else inr.size.y
			var pos2: Vector2
			match side:
				0: pos2 = Vector2(inr.get_center().x, inr.position.y + 0.02)
				1: pos2 = Vector2(inr.get_center().x, inr.end.y - 0.02)
				2: pos2 = Vector2(inr.position.x + 0.02, inr.get_center().y)
				_: pos2 = Vector2(inr.end.x - 0.02, inr.get_center().y)
			var door: String = b.door
			if (side == 1 and door == "s") or (side == 0 and door == "n") or (side == 2 and door == "w") or (side == 3 and door == "e"):
				continue
			var sz := Vector3(along, 1.0, 0.04) if horiz else Vector3(0.04, 1.0, along)
			_box(sz, inner_m, Vector3(pos2.x, base + 0.55, pos2.y))
		if id == "station":
			continue
		var lamp_pos := Vector3(c.x, base + hgt - 0.4, c.y)
		if id == "iceshed":
			iceshed_light = _omni(Color(0.75, 0.9, 1.0), 1.3, 7.0, lamp_pos)
			iceshed_light.visible = false
		else:
			_omni(Color(1.0, 0.8, 0.55), 0.45, 5.0, lamp_pos)
	# loot props
	var crate_m := _mat(Color(0.45, 0.32, 0.2))
	var drum_m := _mat(Color(0.55, 0.12, 0.08), 0.6, 0.3)
	var shelf_m := _mat(Color(0.3, 0.3, 0.32), 0.7, 0.4)
	for l in sim.loot:
		var p: Vector2 = l.pos
		var y := gy(p)
		var id: String = l.id
		var m: StandardMaterial3D
		if id.begins_with("dp_drum"):
			m = drum_m.duplicate()
			_cyl(0.32, 0.32, 0.95, m, Vector3(p.x, y + 0.48, p.y), null, Vector3.ZERO, 10)
		elif id == "ws_shelf" or id == "st_locker":
			m = shelf_m.duplicate()
			_box(Vector3(0.9, 1.7, 0.45), m, Vector3(p.x, y + 0.85, p.y))
		else:
			m = crate_m.duplicate()
			_box(Vector3(0.9, 0.62, 0.62), m, Vector3(p.x, y + 0.31, p.y), null, Vector3(0, _hash(p.x, p.y) * 0.6, 0))
		m.set_meta("base", m.albedo_color)
		loot_mats[id] = m
	# ice shed breaker box & core racks
	var bp := Sim.BREAKER_POS
	breaker_mat = _emit(Color(1.0, 0.15, 0.1), 1.5)
	_box(Vector3(0.6, 0.8, 0.25), _mat(Color(0.3, 0.33, 0.36), 0.5, 0.6), Vector3(bp.x, gy(bp) + 1.3, bp.y - 0.4))
	_box(Vector3(0.1, 0.1, 0.1), breaker_mat, Vector3(bp.x + 0.18, gy(bp) + 1.55, bp.y - 0.25))
	for k in 3:
		_cyl(0.12, 0.12, 1.4, _mat(Color(0.85, 0.92, 1.0), 0.2), Vector3(70.5 + k * 0.5, gy(bp) + 0.7, -116.4), null, Vector3.ZERO, 6)
	# mast hut hatch
	var hp := Sim.HATCH_POS
	hatch_node = _box(Vector3(1.0, 0.06, 1.0), _mat(Color(0.25, 0.25, 0.27), 0.5, 0.7), Vector3(hp.x, gy(hp) + 0.1, hp.y))


func _build_station_interior() -> void:
	var base := gy(Vector2.ZERO)
	for p in [Vector3(-3.5, base + 3.0, 0.0), Vector3(3.5, base + 3.0, 0.0)]:
		station_lights.append(_omni(Color(1.0, 0.68, 0.36), 1.6, 9.0, p))
		_cyl(0.25, 0.12, 0.2, _emit(Color(1.0, 0.75, 0.45), 2.0), p + Vector3(0, 0.25, 0))
	var metal := _mat(Color(0.3, 0.32, 0.35), 0.5, 0.6)
	var dark := _mat(Color(0.12, 0.13, 0.15), 0.6, 0.4)
	# console bank with green CRT
	var cp: Vector2 = Sim.STATION_SPOTS.console
	_box(Vector3(2.6, 1.0, 0.7), metal, Vector3(cp.x, base + 0.5, cp.y - 0.45))
	_box(Vector3(2.6, 0.9, 0.35), dark, Vector3(cp.x, base + 1.45, cp.y - 0.65))
	console_mat = _emit(Color(0.2, 0.9, 0.5), 1.0)
	_box(Vector3(0.9, 0.55, 0.02), console_mat, Vector3(cp.x - 0.6, base + 1.5, cp.y - 0.46))
	_box(Vector3(0.6, 0.4, 0.02), console_mat, Vector3(cp.x + 0.7, base + 1.48, cp.y - 0.46))
	for k in 4:
		_box(Vector3(0.28, 0.18, 0.02), _emit(Color(1.0, 0.6, 0.2), 0.6), Vector3(cp.x - 0.9 + k * 0.6, base + 1.05, cp.y - 0.09))
	for k in 2:
		_cyl(0.22, 0.22, 0.04, _mat(Color(0.15, 0.15, 0.17), 0.4, 0.5), Vector3(cp.x - 1.0 + k * 0.5, base + 1.95, cp.y - 0.47), null, Vector3(PI * 0.5, 0, 0), 12)
	# wall map
	var mp: Vector2 = Sim.STATION_SPOTS.map
	map_texture = ImageTexture.create_from_image(make_map_image(256))
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = map_texture
	mm.roughness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.2)
	_mi(q, mm, Vector3(mp.x, base + 1.7, -4.83))
	# workbench
	var wp: Vector2 = Sim.STATION_SPOTS.workbench
	_box(Vector3(0.9, 0.9, 2.2), _mat(Color(0.42, 0.3, 0.2)), Vector3(wp.x - 0.3, base + 0.45, wp.y))
	_box(Vector3(0.2, 0.25, 0.2), metal, Vector3(wp.x - 0.3, base + 1.02, wp.y - 0.6))
	_box(Vector3(0.35, 0.18, 0.25), _emit(Color(0.4, 1.0, 0.5), 0.5), Vector3(wp.x - 0.35, base + 0.99, wp.y + 0.5))
	_omni(Color(1.0, 0.75, 0.45), 0.6, 3.0, Vector3(wp.x, base + 1.8, wp.y))
	# generator + power board
	var gp: Vector2 = Sim.STATION_SPOTS.generator
	_cyl(0.55, 0.55, 1.6, metal, Vector3(gp.x + 0.6, base + 0.6, gp.y), null, Vector3(PI * 0.5, 0, 0), 10)
	_box(Vector3(0.12, 1.1, 0.9), dark, Vector3(7.75, base + 1.5, gp.y + 1.0))
	gen_lamp_mat = _emit(Color(1.0, 0.7, 0.2), 1.5)
	_box(Vector3(0.05, 0.12, 0.12), gen_lamp_mat, Vector3(7.68, base + 1.8, gp.y + 1.0))
	# boiler
	_cyl(0.8, 0.8, 2.6, _mat(Color(0.45, 0.25, 0.18), 0.5, 0.5), Vector3(6.6, base + 1.3, 3.2), null, Vector3.ZERO, 10)
	_cyl(0.12, 0.12, 2.0, metal, Vector3(6.6, base + 3.0, 3.2))
	# bunk
	var bk: Vector2 = Sim.STATION_SPOTS.bunk
	_box(Vector3(1.0, 0.5, 2.2), dark, Vector3(bk.x - 0.4, base + 0.25, bk.y + 0.4))
	_box(Vector3(0.95, 0.15, 2.0), _mat(Color(0.5, 0.18, 0.15)), Vector3(bk.x - 0.4, base + 0.57, bk.y + 0.4))
	# windows (one box seen from both sides; colour depends on which side you are on)
	for i in world.windows.size():
		var w: Dictionary = world.windows[i]
		var p: Vector2 = w.pos
		var m := _emit(Color(1.0, 0.68, 0.3), 1.2)
		window_mats.append(m)
		var size := Vector3(0.36, 0.9, 1.4) if absf(p.x) > 7.0 else Vector3(1.4, 0.9, 0.36)
		_box(size, m, Vector3(p.x, base + 1.7, p.y))
		var frame_sz := size + Vector3(0.08, 0.12, 0.08)
		_box(Vector3(frame_sz.x, 0.06, frame_sz.z), dark, Vector3(p.x, base + 1.7 - 0.48, p.y))
		_box(Vector3(frame_sz.x, 0.06, frame_sz.z), dark, Vector3(p.x, base + 1.7 + 0.48, p.y))
	# roof beacon, antenna
	_cyl(0.06, 0.06, 4.0, metal, Vector3(3.0, base + 5.4, -2.0))
	_cyl(0.05, 0.05, 2.5, metal, Vector3(-2.0, base + 4.7, 1.0))
	beacon_mesh = _mi(SphereMesh.new(), _emit(Color(1.0, 0.65, 0.15), 4.0), Vector3(-2.0, base + 6.0, 1.0))
	beacon_mesh.scale = Vector3.ONE * 0.5
	beacon_light = _omni(Color(1.0, 0.62, 0.2), 3.0, 45.0, Vector3(-2.0, base + 6.2, 1.0))
	# door frame and porch lamp
	_box(Vector3(2.9, 0.25, 0.5), dark, Vector3(0, base + 2.6, 5.0))
	_omni(Color(1.0, 0.7, 0.4), 0.8, 7.0, Vector3(0, base + 2.9, 6.0))


func make_map_image(size: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.86, 0.82, 0.7))
	var s := float(size) / (R.MAP_HALF * 2.0)
	var to_px := func(p: Vector2) -> Vector2i:
		return Vector2i(int((p.x + R.MAP_HALF) * s), int((p.y + R.MAP_HALF) * s))
	for gx in range(0, size, int(size / 11.0)):
		for k in size:
			img.set_pixel(gx, k, Color(0.78, 0.74, 0.62))
			img.set_pixel(k, gx, Color(0.78, 0.74, 0.62))
	for i in range(world.crevasse.size() - 1):
		var a: Vector2 = world.crevasse[i]
		var b: Vector2 = world.crevasse[i + 1]
		for t in 60:
			var p: Vector2i = to_px.call(a.lerp(b, t / 60.0))
			for o in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0)]:
				var q: Vector2i = p + o
				if q.x >= 0 and q.y >= 0 and q.x < size and q.y < size:
					img.set_pixel(q.x, q.y, Color(0.15, 0.2, 0.35))
	for id in world.buildings:
		var r: Rect2 = world.buildings[id].rect
		var a: Vector2i = to_px.call(r.position)
		var b: Vector2i = to_px.call(r.end)
		for x in range(a.x - 1, b.x + 2):
			for y in range(a.y - 1, b.y + 2):
				if x >= 0 and y >= 0 and x < size and y < size:
					img.set_pixel(x, y, Color(0.75, 0.2, 0.12) if id == "station" else Color(0.25, 0.25, 0.28))
	for p in [Vector2(-132, -104), Vector2(130, 52)]:
		var c: Vector2i = to_px.call(p)
		for x in range(c.x - 2, c.x + 3):
			for y in range(c.y - 2, c.y + 3):
				img.set_pixel(x, y, Color(0.2, 0.3, 0.6))
	return img


func _build_landmarks() -> void:
	var metal := _mat(Color(0.55, 0.58, 0.62), 0.5, 0.6)
	var white := _mat(Color(0.86, 0.88, 0.92), 0.6, 0.2)
	# Mast 9 lattice tower
	var mp := Vector2(130, 52)
	var my := gy(mp)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		_box(Vector3(0.12, 22.0, 0.12), metal, Vector3(mp.x + cos(a) * 0.8, my + 11.0, mp.y + sin(a) * 0.8))
	for h in range(2, 22, 3):
		_box(Vector3(1.7, 0.08, 0.08), metal, Vector3(mp.x, my + h, mp.y - 0.57))
		_box(Vector3(0.08, 0.08, 1.7), metal, Vector3(mp.x - 0.57, my + h, mp.y))
	_mi(SphereMesh.new(), _emit(Color(1.0, 0.1, 0.05), 5.0), Vector3(mp.x, my + 22.3, mp.y)).scale = Vector3.ONE * 0.35
	mast_light = _omni(Color(1.0, 0.15, 0.1), 2.0, 30.0, Vector3(mp.x, my + 22.0, mp.y))
	# snowcat wreck
	var sp := Vector2(112, 68)
	var sy := gy(sp)
	var paint := _mat(Color(0.72, 0.32, 0.15), 0.8, 0.2)
	var tread := _mat(Color(0.12, 0.12, 0.13), 0.9)
	var wreck := Node3D.new()
	wreck.position = Vector3(sp.x, sy, sp.y)
	wreck.rotation = Vector3(0.12, 0.7, -0.18)
	add_child(wreck)
	_box(Vector3(2.4, 1.2, 4.0), paint, Vector3(0, 1.0, 0), wreck)
	_box(Vector3(2.2, 1.1, 1.8), paint, Vector3(0, 2.1, -0.8), wreck)
	_box(Vector3(2.0, 0.7, 0.05), _mat(Color(0.2, 0.3, 0.35), 0.1, 0.3), Vector3(0, 2.2, -1.72), wreck)
	_box(Vector3(0.6, 0.8, 4.4), tread, Vector3(-1.4, 0.4, 0), wreck)
	_box(Vector3(0.6, 0.8, 4.4), tread, Vector3(1.4, 0.4, 0), wreck)
	_box(Vector3(2.5, 0.25, 3.0), _mat(Color(0.82, 0.86, 0.92)), Vector3(0, 2.75, 0.4), wreck)
	# Relay Alpha dish
	var dp := Vector2(-132, -104)
	var dy := gy(dp)
	_cyl(0.5, 0.9, 5.0, metal, Vector3(dp.x, dy + 2.5, dp.y))
	_cyl(4.2, 0.4, 1.4, white, Vector3(dp.x, dy + 6.2, dp.y + 0.5), null, Vector3(deg_to_rad(-55), 0, 0), 12)
	_cyl(0.06, 0.06, 3.2, metal, Vector3(dp.x, dy + 7.0, dp.y + 1.6), null, Vector3(deg_to_rad(-55), 0, 0))
	var bx := Sim.DISH_BOX_POS
	_box(Vector3(0.8, 1.2, 0.5), _mat(Color(0.35, 0.38, 0.32), 0.6, 0.5), Vector3(bx.x, gy(bx) + 0.6, bx.y - 0.35))
	dish_lamp_mat = _emit(Color(1.0, 0.2, 0.1), 2.0)
	_box(Vector3(0.12, 0.12, 0.12), dish_lamp_mat, Vector3(bx.x, gy(bx) + 1.3, bx.y - 0.35))
	dish_light = _omni(Color(0.3, 1.0, 0.4), 1.5, 12.0, Vector3(dp.x, dy + 8.0, dp.y))
	dish_light.visible = false
	# signposts by sheds
	var post := _mat(Color(0.2, 0.2, 0.22))
	for id in ["depot", "workshop", "iceshed", "masthut"]:
		var op := world.door_outside(id, 3.5) + Vector2(1.5, 0)
		_cyl(0.05, 0.05, 2.0, post, Vector3(op.x, gy(op) + 1.0, op.y))
		_box(Vector3(0.9, 0.35, 0.05), _emit(Color(0.95, 0.55, 0.15), 0.25), Vector3(op.x, gy(op) + 1.9, op.y))
	# guide-rope posts from the station door to the two near sheds (orientation in whiteouts)
	var rope_m := _emit(Color(1.0, 0.45, 0.1), 0.35)
	for shed in ["depot", "workshop"]:
		var from := world.door_outside("station", 3.0)
		var to := world.door_outside(shed, 3.0)
		var n := int(from.distance_to(to) / 6.0)
		for k in range(1, n):
			var q := from.lerp(to, float(k) / n)
			if world.building_at(q) != "":
				continue
			_cyl(0.04, 0.04, 1.3, rope_m, Vector3(q.x, gy(q) + 0.65, q.y), null, Vector3.ZERO, 5)


func _build_rocks() -> void:
	var rock_m := _mat(Color(0.32, 0.36, 0.44), 0.95)
	var snowcap := _mat(Color(0.76, 0.81, 0.9), 0.95)
	var sph := SphereMesh.new()
	sph.radial_segments = 6
	sph.rings = 3
	var rock_mesh := _flat(sph)
	for o in world.obstacles:
		if o.kind != "rock":
			continue
		var p: Vector2 = o.pos
		var r: float = o.r
		var h := _hash(p.x, p.y)
		var m := _mi(rock_mesh, rock_m, Vector3(p.x, gy(p) + r * 0.25, p.y), null, Vector3(h * 0.4, h * TAU, 0))
		m.scale = Vector3(r * 2.0, r * 1.3, r * 2.2)
		var cap := _mi(rock_mesh, snowcap, Vector3(p.x, gy(p) + r * 0.62, p.y), null, Vector3(0, h * TAU, 0))
		cap.scale = Vector3(r * 1.5, r * 0.5, r * 1.6)


func _build_bridge() -> void:
	var sb := world.shortcut_bridge
	var i := 0
	for k in range(world.crevasse.size() - 1):
		if sb.x >= world.crevasse[k].x and sb.x <= world.crevasse[k + 1].x:
			i = k
	var dir := (world.crevasse[i + 1] - world.crevasse[i]).normalized()
	var yaw := atan2(dir.x, dir.y)
	var y := gy(sb)
	stakes_node = Node3D.new()
	add_child(stakes_node)
	var flag := _emit(Color(1.0, 0.45, 0.05), 0.6)
	for side: float in [-1.2, 1.2]:
		var p := sb + Vector2(0, 4.2) + dir * side
		_cyl(0.04, 0.04, 1.4, _mat(Color(0.3, 0.25, 0.2)), Vector3(p.x, gy(p) + 0.7, p.y), stakes_node)
		_box(Vector3(0.3, 0.2, 0.02), flag, Vector3(p.x + 0.15, gy(p) + 1.3, p.y), stakes_node)
	bridge_node = Node3D.new()
	bridge_node.position = Vector3(sb.x, y + 0.1, sb.y)
	bridge_node.rotation.y = yaw
	bridge_node.visible = false
	add_child(bridge_node)
	var wood := _mat(Color(0.45, 0.33, 0.22))
	for k in 14:
		_box(Vector3(2.2, 0.08, 0.5), wood, Vector3(0, 0, -4.6 + k * 0.7), bridge_node)
	var cable := _mat(Color(0.15, 0.15, 0.15), 0.4, 0.8)
	for side: float in [-1.1, 1.1]:
		_box(Vector3(0.04, 0.04, 10.0), cable, Vector3(side, 0.9, 0), bridge_node)
		for e: float in [-5.0, 5.0]:
			_cyl(0.06, 0.06, 1.2, cable, Vector3(side, 0.5, e), bridge_node)


func _make_pod(pod: Dictionary) -> void:
	var p: Vector2 = pod.pos
	var root := Node3D.new()
	root.position = Vector3(p.x, gy(p), p.y)
	root.rotation.y = _hash(p.x, p.y) * TAU
	add_child(root)
	var orange := _mat(Color(0.95, 0.42, 0.08), 0.6, 0.2)
	var white := _mat(Color(0.88, 0.9, 0.93), 0.7)
	_cyl(0.6, 0.6, 2.2, orange, Vector3(0, 0.5, 0), root, Vector3(0, 0, deg_to_rad(78)), 10)
	_cyl(0.62, 0.62, 0.35, white, Vector3(0.1, 0.52, 0), root, Vector3(0, 0, deg_to_rad(78)), 10)
	var chute := _mi(_flat(SphereMesh.new()), white, Vector3(-2.6, 0.05, 1.2), root)
	chute.scale = Vector3(2.4, 0.35, 1.8)
	var lamp := _emit(Color(1.0, 0.2, 0.15), 3.0)
	var bulb := _mi(SphereMesh.new(), lamp, Vector3(1.0, 1.1, 0), root)
	bulb.scale = Vector3.ONE * 0.18
	var light := _omni(Color(1.0, 0.2, 0.12), 0.7, 6.0, Vector3(1.0, 1.4, 0), root)
	pod_nodes[pod.id] = {"root": root, "light": light, "bulb": bulb}


# ======================================================================== camera, weather, actors

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 420.0
	add_child(camera)
	camera.current = true
	flash_light = SpotLight3D.new()
	flash_light.light_color = Color(1.0, 0.95, 0.82)
	flash_light.light_energy = 2.4
	flash_light.spot_range = 30.0
	flash_light.spot_angle = 26.0
	flash_light.position = Vector3(0.2, -0.2, 0)
	flash_light.visible = false
	camera.add_child(flash_light)
	heater_light = OmniLight3D.new()
	heater_light.light_color = Color(1.0, 0.55, 0.2)
	heater_light.light_energy = 0.9
	heater_light.omni_range = 5.0
	heater_light.position = Vector3(0.3, -0.6, -0.4)
	heater_light.visible = false
	camera.add_child(heater_light)
	breath = CPUParticles3D.new()
	breath.one_shot = true
	breath.emitting = false
	breath.amount = 12
	breath.lifetime = 1.6
	breath.explosiveness = 0.7
	breath.local_coords = false
	breath.direction = Vector3(0, 0.1, -1)
	breath.spread = 14.0
	breath.initial_velocity_min = 0.5
	breath.initial_velocity_max = 0.9
	breath.gravity = Vector3(0, 0.15, 0)
	breath.scale_amount_min = 0.7
	breath.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(1.0, 1.0))
	breath.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.22))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	breath.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = _particle_mat(Color(0.92, 0.95, 1.0))
	breath.mesh = q
	breath.position = Vector3(0, -0.2, -0.55)
	camera.add_child(breath)


func _build_snow() -> void:
	var specs := [[350, 2.0, 0.05, 0.3], [1100, 6.0, 0.06, 1.0], [2400, 11.0, 0.07, 2.2]]
	for sp in specs:
		var p := CPUParticles3D.new()
		p.amount = int(sp[0] * (0.5 if low_end else 1.0))
		p.lifetime = 2.6
		p.preprocess = 2.6
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(20, 7, 20)
		p.direction = Vector3(float(sp[3]), -1.0, 0.35).normalized()
		p.spread = 12.0
		p.initial_velocity_min = float(sp[1]) * 0.7
		p.initial_velocity_max = float(sp[1])
		p.gravity = Vector3(0, -0.6, 0)
		var q := QuadMesh.new()
		q.size = Vector2(sp[2], sp[2]) * 1.6
		q.material = _particle_mat(Color(0.95, 0.97, 1.0, 0.9))
		p.mesh = q
		p.emitting = false
		p.visible = false
		add_child(p)
		snow.append(p)


func _wraith_mat(tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WRAITH_SHADER
	m.set_shader_parameter("tint", tint)
	return m


func _make_stalker(id: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var m := _wraith_mat(Color(0.72, 0.9, 1.0))
	var body := CapsuleMesh.new()
	body.radius = 0.32
	body.height = 2.7
	body.radial_segments = 8
	body.rings = 4
	_mi(body, m, Vector3(0, 1.45, 0), root)
	var head := SphereMesh.new()
	head.radius = 0.24
	head.height = 0.6
	_mi(head, m, Vector3(0, 2.95, -0.12), root)
	var arm := CapsuleMesh.new()
	arm.radius = 0.07
	arm.height = 2.3
	_mi(arm, m, Vector3(-0.45, 1.45, -0.05), root, Vector3(0, 0, 0.12))
	_mi(arm, m, Vector3(0.45, 1.45, -0.05), root, Vector3(0, 0, -0.12))
	var d := {"root": root, "mat": m}
	stalker_nodes[id] = d
	return d


func _build_weaver() -> void:
	weaver_node = Node3D.new()
	weaver_node.visible = false
	add_child(weaver_node)
	weaver_mat = _wraith_mat(Color(0.85, 0.88, 0.95))
	weaver_mat.set_shader_parameter("scan_density", 14.0)
	for k in 9:
		var rib := BoxMesh.new()
		rib.size = Vector3(0.35, 18.0, 0.06)
		var a := k * TAU / 9.0
		var node := _mi(rib, weaver_mat, Vector3(cos(a) * 2.2, 8.0, sin(a) * 2.2), weaver_node, Vector3(0.25, a, 0.15))
		weaver_ribbons.append(node)
	var core_m := CapsuleMesh.new()
	core_m.radius = 1.8
	core_m.height = 15.0
	_mi(core_m, weaver_mat, Vector3(0, 7.5, 0), weaver_node)


# ======================================================================== per-frame update

func update_view(delta: float, title_mode: bool) -> void:
	anim_t += delta
	var p := current_preset()
	var indoor := 0.0 if title_mode or sim.inside == "" else 1.0
	indoor_blend = lerpf(indoor_blend, indoor, clampf(delta * 3.0, 0.0, 1.0))
	if indoor_blend > 0.001:
		p = p.duplicate()
		p.amb_e = lerpf(float(p.amb_e), 0.16, indoor_blend)
		p.fog_d = lerpf(float(p.fog_d), 0.004, indoor_blend)
		p.sun_e = lerpf(float(p.sun_e), float(p.sun_e) * 0.3, indoor_blend)
	_apply_preset(p)
	if title_mode:
		_title_camera(delta)
	elif film_cam_active:
		camera.position = film_cam_pos
		camera.look_at(film_cam_look, Vector3.UP)
		camera.fov = film_fov
		flash_light.visible = false
		heater_light.visible = false
	else:
		camera.fov = 72.0
		_player_camera(delta)
	_update_snow(title_mode)
	_update_stalkers()
	_update_weaver(delta)
	_update_flares()
	_update_pods()
	_update_station_bits()


func _title_camera(delta: float) -> void:
	title_t += delta * 0.05
	var base := gy(Vector2.ZERO)
	var ang := title_t + 0.6
	camera.position = Vector3(cos(ang) * 30.0 + 8.0, base + 6.5, sin(ang) * 30.0 + 8.0)
	camera.look_at(Vector3(-4.0, base + 2.5, 0.0), Vector3.UP)
	flash_light.visible = false
	heater_light.visible = false


func _player_camera(delta: float) -> void:
	var speed := 0.0
	if sim.moving:
		speed = R.SPRINT if sim.sprinting else (R.CROUCH_SPEED if sim.crouch else R.WALK)
	bob_t += delta * speed * 2.1
	var bob := sin(bob_t) * 0.035 * clampf(speed / R.WALK, 0.0, 1.5)
	var shiver := sim.stiffness() * 0.012
	shake = maxf(0.0, shake - delta * 2.0)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (shiver + shake * 0.06)
	var eye := lerpf(camera.position.y - gy(sim.pos), sim.eye_height(), clampf(delta * 10.0, 0.0, 1.0))
	if absf(eye) > 3.0 or not is_finite(eye):
		eye = sim.eye_height()
	camera.position = Vector3(sim.pos.x, gy(sim.pos) + eye + bob, sim.pos.y) + jitter * 0.5
	camera.rotation = Vector3(sim.pitch + jitter.y * 0.3, sim.yaw + jitter.x * 0.3, 0)
	flash_light.visible = sim.flashlight and sim.battery > 0.0
	flash_light.light_energy = 2.4 * clampf(sim.battery / 25.0, 0.3, 1.0)
	heater_light.visible = sim.heater_on
	heater_light.light_energy = 0.8 + 0.15 * sin(anim_t * 13.0)


func puff_breath(heavy: bool) -> void:
	breath.amount = 16 if heavy else 12
	breath.scale_amount_max = 1.6 + sim.stiffness() * 1.0
	breath.restart()
	breath.emitting = true


func _update_snow(title_mode: bool) -> void:
	var p := current_preset()
	var heaviness := clampf((float(p.fog_d) - 0.011) / (0.085 - 0.011), 0.0, 1.0)
	var idx := 0 if heaviness < 0.18 else (1 if heaviness < 0.6 else 2)
	var show := title_mode or sim.inside == ""
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	for i in snow.size():
		var on := i == idx and show
		var sp: CPUParticles3D = snow[i]
		if sp.emitting != on:
			sp.emitting = on
		if on:
			sp.visible = true
		elif not show:
			sp.visible = false
		sp.global_position = camera.global_position + fwd * 6.0 + Vector3(-float(i) * 3.0, 5.0, -2.0)


func _update_stalkers() -> void:
	var seen := {}
	var t := anim_t
	for s in sim.stalkers:
		var id: int = s.id
		seen[id] = true
		var d: Dictionary = stalker_nodes[id] if stalker_nodes.has(id) else _make_stalker(id)
		var root: Node3D = d.root
		if float(s.respawn) > 0.0:
			root.visible = false
			continue
		root.visible = true
		var sp: Vector2 = s.pos
		root.position = Vector3(sp.x, gy(sp) + 0.15 + sin(t * 1.3 + id) * 0.18, sp.y)
		var h := float(s.heading)
		root.rotation.y = atan2(-cos(h), -sin(h))
		var dist := sp.distance_to(sim.pos)
		var vis := 0.12 + 0.3 * clampf(1.0 - dist / 60.0, 0.0, 1.0)
		if sim.radio.get("on", false):
			vis += 0.6 * clampf(1.0 - dist / 35.0, 0.0, 1.0)
		if s.state == "window" and sim.inside == "station":
			vis += 0.45
		vis *= clampf(1.0 - dist / 120.0, 0.0, 1.0)
		var m: ShaderMaterial = d.mat
		m.set_shader_parameter("visibility", vis)
		m.set_shader_parameter("flicker", 0.85 if float(s.blind) > 0.0 else 0.0)
	for id in stalker_nodes.keys():
		if not seen.has(id):
			(stalker_nodes[id].root as Node3D).queue_free()
			stalker_nodes.erase(id)
	# Dead Air phantoms: false silhouettes at the edge of vision
	var want := 3 if sim.hallucination > 0.35 else 0
	while phantom_nodes.size() < want:
		var pid := -100 - phantom_nodes.size()
		var pd := _make_stalker(pid)
		stalker_nodes.erase(pid)
		phantom_nodes.append(pd)
	for i in phantom_nodes.size():
		var pd: Dictionary = phantom_nodes[i]
		var root: Node3D = pd.root
		root.visible = i < want
		if not root.visible:
			continue
		var a := sim.yaw + (i - 1) * 0.9 + sin(t * 0.7 + i) * 0.2
		var pp := sim.pos + Vector2(-sin(a), -cos(a)) * (14.0 + i * 4.0)
		root.position = Vector3(pp.x, gy(pp) + 0.1, pp.y)
		(pd.mat as ShaderMaterial).set_shader_parameter("visibility", sim.hallucination * (0.35 + 0.3 * sin(t * 9.0 + i)))


func _update_weaver(delta: float) -> void:
	var on: bool = sim.weaver.get("active", false)
	weaver_node.visible = on
	if not on:
		return
	var wp: Vector2 = sim.weaver.pos
	weaver_node.position = Vector3(wp.x, gy(wp) - 1.0, wp.y)
	weaver_node.rotation.y += delta * 0.4
	for i in weaver_ribbons.size():
		(weaver_ribbons[i] as Node3D).rotation.x = 0.25 + sin(anim_t * 0.7 + i) * 0.2
	var expose := float(sim.weaver.expose)
	var vis := 0.16 + expose * 1.5
	if film_weaver_vis >= 0.0:
		vis = film_weaver_vis
	weaver_mat.set_shader_parameter("visibility", vis)


func _update_flares() -> void:
	var seen := {}
	for f in sim.flare_list:
		var uid: int = f.uid
		seen[uid] = true
		if not flare_nodes.has(uid):
			var root := Node3D.new()
			add_child(root)
			var s := _mi(SphereMesh.new(), _emit(Color(1.0, 0.3, 0.25), 6.0), Vector3.ZERO, root)
			s.scale = Vector3.ONE * 0.22
			var l := _omni(Color(1.0, 0.36, 0.2), 4.0, 16.0, Vector3(0, 0.4, 0), root)
			flare_nodes[uid] = {"root": root, "light": l}
		var fd: Dictionary = flare_nodes[uid]
		(fd.root as Node3D).position = f.p
		var fl: OmniLight3D = fd.light
		var life := clampf(float(f.t) / 3.0, 0.0, 1.0) if f.burning else 1.0
		fl.light_energy = (3.5 + randf() * 1.5) * life
	for uid in flare_nodes.keys():
		if not seen.has(uid):
			(flare_nodes[uid].root as Node3D).queue_free()
			flare_nodes.erase(uid)


func _update_pods() -> void:
	var blink := fmod(anim_t, 1.2) < 0.25
	for p in sim.pods:
		if not pod_nodes.has(p.id):
			_make_pod(p)
		var d: Dictionary = pod_nodes[p.id]
		(d.light as OmniLight3D).visible = blink and not p.opened
		(d.bulb as Node3D).visible = not p.opened
	for id in pod_nodes.keys():
		var exists := false
		for p in sim.pods:
			if p.id == id:
				exists = true
		if not exists:
			(pod_nodes[id].root as Node3D).queue_free()
			pod_nodes.erase(id)


func _update_station_bits() -> void:
	var t := anim_t
	var powered := sim.gen_output() > 0.0
	for l in station_lights:
		(l as OmniLight3D).light_energy = 1.6 if powered else 0.12
	beacon_light.light_energy = (2.0 + 2.0 * maxf(0.0, sin(t * 2.4))) if powered else 0.0
	beacon_mesh.visible = powered
	console_mat.emission_energy_multiplier = (1.0 + 0.15 * sin(t * 30.0)) if powered else 0.0
	gen_lamp_mat.emission_energy_multiplier = 1.5 if powered else 0.0
	var in_station := sim.inside == "station"
	var day_glow: Color = (current_preset().fog as Color).lightened(0.15)
	for i in window_mats.size():
		var ws: Dictionary = sim.window_state[i]
		var m: StandardMaterial3D = window_mats[i]
		var frac := clampf(float(ws.integrity) / sim.window_max(), 0.0, 1.0)
		var c: Color
		var e := 0.0
		if ws.breached:
			c = Color(0.05, 0.06, 0.08)
		elif in_station:
			# from inside: the weather outside, frosting white as the wards fail
			c = day_glow.lerp(Color(0.9, 0.95, 1.0), 1.0 - frac)
			e = 0.7
		else:
			# from outside: warm lamplight, frosting over
			c = Color(0.85, 0.92, 1.0).lerp(Color(1.0, 0.66, 0.32), frac)
			e = 1.2 if powered else 0.15
		m.albedo_color = c
		m.emission = c
		m.emission_energy_multiplier = e
	for l in sim.loot:
		if loot_mats.has(l.id):
			var lm: StandardMaterial3D = loot_mats[l.id]
			var base: Color = lm.get_meta("base")
			lm.albedo_color = base.darkened(0.55) if l.searched else base
	iceshed_light.visible = sim.fuse_installed
	breaker_mat.albedo_color = Color(0.2, 1.0, 0.3) if sim.fuse_installed else Color(1.0, 0.15, 0.1)
	breaker_mat.emission = breaker_mat.albedo_color
	hatch_node.visible = not sim.hatch_opened
	dish_light.visible = sim.dish_repaired and fmod(t, 1.5) < 0.4
	dish_lamp_mat.emission = Color(0.2, 1.0, 0.3) if sim.dish_repaired else Color(1.0, 0.2, 0.1)
	dish_lamp_mat.albedo_color = dish_lamp_mat.emission
	mast_light.visible = fmod(t, 2.0) < 0.5
	bridge_node.visible = world.bridge_placed
	stakes_node.visible = not world.bridge_placed
