extends Node3D
## Builds and animates the 3D scene for one dive from a Sim. Reads only.

const R = preload("res://scripts/rules.gd")
const SHADER = preload("res://shaders/sonar.gdshader")

const SimC = preload("res://scripts/sim.gd")
var sim: SimC
var root3: Node3D
var mats: Array = []
var mat_cache := {}
var cam: Camera3D
var spot: SpotLight3D
var sun: DirectionalLight3D
var env: Environment
var world_env: WorldEnvironment
var snow: CPUParticles3D
var bell: Node3D
var rack: Node3D
var claw_arm: Node3D
var claw_fore: Node3D
var claw_jaw_a: Node3D
var claw_jaw_b: Node3D
var tether: MeshInstance3D
var surface: MeshInstance3D
var surface_mat: StandardMaterial3D
var lamp_a: MeshInstance3D
var lamp_b: MeshInstance3D
var item_nodes := {}
var eel_nodes: Array = []
var jelly_nodes: Array = []
var stalker_nodes: Array = []
var decoy_nodes: Array = []
var vent_nodes: Array = []
var time_s := 0.0
var cargo_sig := ""
var free_cam := false
var free_xform := Transform3D.IDENTITY
var free_fov := 70.0
var show_bell_in_cockpit := false
var shake_vec := Vector3.ZERO
var bite_flash := 0.0
var cam_aim := Vector3(0, 0, 1)
var cam_pos := Vector3.ZERO
var light_on_override := -1
var boost_ambient := 0.0
var lamp_t := 0.0
var cam_shift_frac := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.06
	cam.far = 520.0
	cam.current = true
	add_child(cam)
	world_env = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.2, 0.3)
	env.ambient_light_energy = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.0, 0.01, 0.02)
	env.fog_density = 0.003
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-82, 25, 0)
	sun.light_color = Color(0.65, 0.95, 1.0)
	sun.shadow_enabled = false
	add_child(sun)


# ======================================================================= build
func _mat(col: Color, o: Dictionary = {}) -> ShaderMaterial:
	var key := str(col) + str(o)
	if mat_cache.has(key):
		return mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base_color", col)
	m.set_shader_parameter("roughness_v", float(o.get("rough", 0.85)))
	m.set_shader_parameter("metallic_v", float(o.get("metal", 0.0)))
	m.set_shader_parameter("glow_color", o.get("glow", Color(0, 0, 0)))
	m.set_shader_parameter("glow_amt", float(o.get("glow_amt", 0.0)))
	m.set_shader_parameter("glow_pulse", float(o.get("pulse", 0.0)))
	m.set_shader_parameter("reveal", float(o.get("reveal", 1.0)))
	m.set_shader_parameter("use_vertex_color", float(o.get("vcol", 0.0)))
	m.set_shader_parameter("flat_shade", float(o.get("flat", 1.0)))
	m.set_shader_parameter("min_light", float(o.get("min_light", 0.0)))
	mat_cache[key] = m
	mats.append(m)
	return m


func _mi(parent: Node, mesh: Mesh, m: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = pos
	n.rotation = rot
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


func _box(parent: Node, pos: Vector3, size: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, o: Dictionary = {}) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mi(parent, bm, _mat(col, o), pos, rot)


func _cyl(parent: Node, pos: Vector3, rt: float, rb: float, h: float, col: Color, rot: Vector3 = Vector3.ZERO, segs: int = 8, o: Dictionary = {}) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return _mi(parent, cm, _mat(col, o), pos, rot)


func _sph(parent: Node, pos: Vector3, r: float, col: Color, segs: int = 10, rings: int = 5, o: Dictionary = {}, hemi: bool = false) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * (1.0 if hemi else 2.0)
	sm.is_hemisphere = hemi
	sm.radial_segments = segs
	sm.rings = rings
	return _mi(parent, sm, _mat(col, o), pos)


func _torus(parent: Node, pos: Vector3, inner: float, outer: float, col: Color, rot: Vector3 = Vector3.ZERO, o: Dictionary = {}) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 10
	tm.ring_segments = 6
	return _mi(parent, tm, _mat(col, o), pos, rot)


func clear_dive() -> void:
	if root3 != null:
		root3.queue_free()
	root3 = null
	mats.clear()
	mat_cache.clear()
	item_nodes.clear()
	eel_nodes.clear()
	jelly_nodes.clear()
	stalker_nodes.clear()
	decoy_nodes.clear()
	vent_nodes.clear()
	cargo_sig = ""


func build(p_sim) -> void:
	clear_dive()
	sim = p_sim
	root3 = Node3D.new()
	add_child(root3)
	_build_terrain()
	for p in sim.world.pillars:
		_build_pillar(p)
	for w in sim.world.wrecks:
		_build_wreck(w)
	for v in sim.world.vents:
		_build_vent(v)
	_build_surface()
	for it in sim.items:
		_make_item_node(it)
	for e in sim.eels:
		eel_nodes.append(_make_eel(e))
	for j in sim.jellies:
		jelly_nodes.append(_make_jelly(j))
	for s in sim.stalkers:
		stalker_nodes.append(_make_stalker(s))
	_build_bell()
	spot = SpotLight3D.new()
	spot.light_color = Color(1.0, 0.93, 0.78)
	spot.light_energy = 7.5
	spot.spot_range = R.LIGHT_RANGE + 6.0
	spot.spot_angle = 34.0
	spot.spot_attenuation = 0.9
	spot.shadow_enabled = false
	root3.add_child(spot)
	snow = CPUParticles3D.new()
	snow.amount = 320
	snow.lifetime = 9.0
	snow.preprocess = 9.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(24, 14, 24)
	snow.direction = Vector3(0, -1, 0)
	snow.spread = 60.0
	snow.initial_velocity_min = 0.05
	snow.initial_velocity_max = 0.25
	snow.gravity = Vector3(0, -0.08, 0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.08, 0.08)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(0.75, 0.9, 0.95, 0.5)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.material = sm
	snow.mesh = qm
	root3.add_child(snow)
	update(0.0)


# ---------------------------------------------------------------- terrain
func _build_terrain() -> void:
	var w := R.GX + 1
	var hgt := R.GZ + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(w * hgt)
	cols.resize(w * hgt)
	var hs: PackedFloat32Array = sim.world.heights
	for iz in range(hgt):
		for ix in range(w):
			var h := hs[iz * w + ix]
			var x := R.X0 + float(ix) * R.CELL
			var z := R.Z0 + float(iz) * R.CELL
			verts[iz * w + ix] = Vector3(x, h, z)
			var hx := hs[iz * w + mini(ix + 1, w - 1)] - hs[iz * w + maxi(ix - 1, 0)]
			var hz := hs[mini(iz + 1, hgt - 1) * w + ix] - hs[maxi(iz - 1, 0) * w + ix]
			var slope := clampf(sqrt(hx * hx + hz * hz) / (2.0 * R.CELL) * 0.9, 0.0, 1.0)
			var sand := Color(0.50, 0.46, 0.36)
			var rock := Color(0.30, 0.34, 0.38)
			var c := sand.lerp(rock, smoothstep(0.12, 0.6, slope))
			var n := sin(x * 0.31) * sin(z * 0.27) * 0.5 + 0.5
			c = c * (0.72 + 0.34 * n)
			cols[iz * w + ix] = c
	for iz in range(hgt - 1):
		for ix in range(w - 1):
			var a := iz * w + ix
			var b := a + 1
			var c2 := a + w
			var d := c2 + 1
			# alternate the diagonal so the low-poly facets look natural
			if (ix + iz) % 2 == 0:
				idx.append_array([a, c2, b, b, c2, d])
			else:
				idx.append_array([a, c2, d, a, d, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(Color(1, 1, 1), {"vcol": 1.0, "rough": 0.95})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(R.X0, -200, R.Z0), Vector3(R.X1 - R.X0, 260, R.Z1 - R.Z0))
	root3.add_child(mi)


func _build_pillar(p: Dictionary) -> void:
	var base: float = p["base"]
	var top: float = p["top"]
	var r: float = p["r"]
	var h := top - base
	var n := Node3D.new()
	n.position = Vector3(p["x"], base + h * 0.5, p["z"])
	n.rotation.y = float(p["x"]) * 0.37
	root3.add_child(n)
	var rock := Color(0.26, 0.29, 0.33)
	_cyl(n, Vector3.ZERO, r * 0.62, r, h, rock, Vector3.ZERO, 7)
	_cyl(n, Vector3(0.4, h * 0.5 + 1.2, 0.2), 0.0, r * 0.6, 3.5, rock * 0.9, Vector3(0.06, 0, 0.08), 6)


func _build_vent(v: Dictionary) -> void:
	var n := Node3D.new()
	n.position = Vector3(v["x"], float(v["y"]) + 1.2, v["z"])
	root3.add_child(n)
	_cyl(n, Vector3.ZERO, 0.9, 2.4, 3.2, Color(0.22, 0.16, 0.12), Vector3.ZERO, 7)
	_cyl(n, Vector3(0, 1.7, 0), 0.8, 0.8, 0.25, Color(1.0, 0.45, 0.12), Vector3.ZERO, 7, {"glow": Color(1.0, 0.45, 0.1), "glow_amt": 2.2})
	for k in range(5):
		_sph(n, Vector3(sin(k * 1.9) * 0.5, 3.0 + k * 3.0, cos(k * 1.9) * 0.5), 0.5 + k * 0.18, Color(0.7, 0.4, 0.2), 6, 3, {"glow": Color(1.0, 0.4, 0.1), "glow_amt": 0.35, "pulse": 0.0})
	vent_nodes.append(n)


func _build_surface() -> void:
	surface_mat = StandardMaterial3D.new()
	surface_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface_mat.albedo_color = Color(0.4, 0.85, 0.95, 0.8)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	surface = MeshInstance3D.new()
	surface.mesh = pm
	surface.material_override = surface_mat
	surface.position = Vector3(0, 0.0, 200)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(surface)
	# the salvage barge's underside, seen from the start of every dive
	var bx: float = sim.world.center_x(0.0)
	var barge := Node3D.new()
	barge.position = Vector3(bx, 0, -22)
	root3.add_child(barge)
	_box(barge, Vector3(0, -1.0, 0), Vector3(15, 2.6, 40), Color(0.2, 0.22, 0.25), Vector3.ZERO, {"min_light": 0.12})
	_box(barge, Vector3(0, -2.4, 0), Vector3(7, 1.0, 34), Color(0.15, 0.17, 0.2), Vector3.ZERO, {"min_light": 0.1})
	for k in range(4):
		_sph(barge, Vector3(0, -2.5, -14 + k * 9), 0.45, Color(1.0, 0.85, 0.5), 6, 3, {"glow": Color(1.0, 0.8, 0.4), "glow_amt": 2.0})


# ---------------------------------------------------------------- wrecks
func _build_wreck(w: Dictionary) -> void:
	var n := Node3D.new()
	n.position = w["pos"]
	n.rotation.y = w["yaw"]
	root3.add_child(n)
	var rust := Color(0.34, 0.2, 0.13)
	var rust2 := Color(0.26, 0.16, 0.11)
	var steel := Color(0.28, 0.32, 0.36)
	match String(w["kind"]):
		"trawler":
			_box(n, Vector3(0, 2.4, 0), Vector3(6.4, 4.8, 19), rust)
			_box(n, Vector3(0, 2.4, 11.2), Vector3(4.6, 4.2, 4.6), rust, Vector3(0, PI / 4.0, 0))
			_box(n, Vector3(0, 6.0, -4.0), Vector3(4.4, 3.2, 4.8), steel)
			_cyl(n, Vector3(0, 9.5, 4.0), 0.18, 0.24, 8.0, steel, Vector3(0.15, 0, 0.0), 5)
			_box(n, Vector3(2.0, 5.4, 5.0), Vector3(1.4, 1.4, 2.0), rust2)
			_torus(n, Vector3(-3.4, 3.0, 1.0), 0.18, 0.6, Color(0.25, 0.2, 0.15), Vector3(PI / 2, 0, 0))
		"freighter":
			_box(n, Vector3(0, 5.0, 0), Vector3(13, 10, 44), rust)
			_box(n, Vector3(0, 5.0, 24.6), Vector3(9.4, 10, 9.4), rust, Vector3(0, PI / 4.0, 0))
			_box(n, Vector3(0, 12.6, -14.0), Vector3(9.6, 5.2, 10.4), steel)
			_box(n, Vector3(0, 16.0, -14.0), Vector3(7.8, 1.6, 8.6), steel * 0.8)
			_cyl(n, Vector3(0, 19.0, -17.0), 1.5, 1.8, 6.0, Color(0.4, 0.14, 0.1), Vector3.ZERO, 8)
			_cyl(n, Vector3(0, 17.5, 12.0), 0.2, 0.28, 12.0, steel, Vector3(0.12, 0, 0.0), 5)
			var cc := [Color(0.3, 0.12, 0.1), Color(0.12, 0.2, 0.28), Color(0.15, 0.26, 0.18), Color(0.34, 0.26, 0.1)]
			for k in range(6):
				var cz := -4.0 + float(k % 3) * 7.5
				var cxl := -2.8 + float(k / 3) * 5.6
				_box(n, Vector3(cxl, 11.6, cz), Vector3(5.0, 3.0, 6.8), cc[k % 4], Vector3(0, 0.03 * k, 0))
			# a fallen container beside the hull, and hatch plates for the recorders
			_box(n, Vector3(-9.2, 1.6, 6.0), Vector3(3.0, 3.0, 7.0), cc[1], Vector3(0.1, 0.4, 0.2))
			_box(n, Vector3(-9.0, 1.2, -12.0), Vector3(3.0, 3.0, 7.0), cc[0], Vector3(0.0, -0.5, 0.15))
		"caldera":
			_box(n, Vector3(0, 4.0, 0), Vector3(10.4, 8, 52), steel)
			_box(n, Vector3(0, 4.0, 29.6), Vector3(7.6, 8, 7.6), steel, Vector3(0, PI / 4.0, 0))
			_box(n, Vector3(0, 9.0, -19.0), Vector3(8, 4.4, 12), Color(0.34, 0.38, 0.4))
			_box(n, Vector3(0, 11.8, -19.0), Vector3(6.6, 1.2, 10), Color(0.2, 0.24, 0.27))
			_sph(n, Vector3(0, 0.2, 24.0), 3.2, Color(0.4, 0.44, 0.46), 9, 5, {"metal": 0.4})
			_cyl(n, Vector3(2.4, 8.0, -26.0), 0.22, 0.3, 11.0, steel, Vector3(0.0, 0, 0.5), 5)
			_cyl(n, Vector3(-2.4, 8.0, -26.0), 0.22, 0.3, 11.0, steel, Vector3(0.0, 0, -0.5), 5)
			_cyl(n, Vector3(0, 12.0, 8.0), 0.3, 0.4, 9.0, steel, Vector3(0.0, 0, 0.0), 5)
			_cyl(n, Vector3(0, 16.0, 8.0), 2.0, 0.3, 0.6, Color(0.5, 0.5, 0.45), Vector3.ZERO, 8)
			var lab := Label3D.new()
			lab.text = "CALDERA"
			lab.font_size = 96
			lab.pixel_size = 0.02
			lab.modulate = Color(0.95, 0.75, 0.3, 1.0)
			lab.shaded = true
			lab.double_sided = false
			lab.position = Vector3(5.3, 5.0, 4.0)
			lab.rotation = Vector3(0, PI / 2.0, 0)
			n.add_child(lab)
			_box(n, Vector3(5.2, 5.0, -19.0), Vector3(0.3, 2.2, 3.0), Color(0.42, 0.26, 0.14))


# ---------------------------------------------------------------- items
func _make_item_node(it: Dictionary) -> void:
	var n := Node3D.new()
	var id: int = it["id"]
	n.position = it["pos"]
	n.rotation.y = float(id) * 1.7
	root3.add_child(n)
	var ty: String = it["type"]
	match ty:
		"safe":
			_box(n, Vector3.ZERO, Vector3(1.6, 1.8, 1.4), Color(0.16, 0.24, 0.19), Vector3.ZERO, {"metal": 0.3})
			_cyl(n, Vector3(0, 0.1, 0.72), 0.34, 0.34, 0.14, Color(0.7, 0.5, 0.2), Vector3(PI / 2, 0, 0), 8, {"metal": 0.6, "rough": 0.4})
			_box(n, Vector3(0.55, 0.0, 0.72), Vector3(0.12, 0.8, 0.12), Color(0.7, 0.5, 0.2), Vector3.ZERO, {"metal": 0.6})
			var chain := Node3D.new()
			chain.name = "lock"
			n.add_child(chain)
			for k in range(7):
				var f := float(k) / 6.0
				_box(chain, Vector3(-0.8 - f * 2.4, 0.9 - f * 1.6, 0), Vector3(0.28, 0.18, 0.1), Color(0.3, 0.2, 0.14), Vector3(0, 0, f * 0.9) if k % 2 == 0 else Vector3(PI / 2, 0, f * 0.9))
			_cyl(chain, Vector3(-3.4, -1.0, 0), 0.5, 0.8, 1.1, Color(0.22, 0.15, 0.12), Vector3.ZERO, 6)
		"box":
			var hatch := _box(n, Vector3.ZERO, Vector3(1.9, 1.9, 1.9), Color(0.28, 0.17, 0.11))
			hatch.name = "hatchbox"
			_box(n, Vector3(0, 0, 0), Vector3(1.3, 0.9, 0.9), Color(0.95, 0.4, 0.08), Vector3.ZERO, {"glow": Color(1.0, 0.4, 0.1), "glow_amt": 0.18})
			_sph(n, Vector3(0, 0.62, 0), 0.14, Color(0.3, 0.6, 1.0), 6, 3, {"glow": Color(0.25, 0.6, 1.0), "glow_amt": 2.4, "pulse": 0.9})
			var lid := Node3D.new()
			lid.name = "lock"
			n.add_child(lid)
			_box(lid, Vector3(0.0, 0.0, 0.98), Vector3(1.95, 1.95, 0.12), Color(0.33, 0.2, 0.12))
			_box(lid, Vector3(0.0, 0.0, 1.06), Vector3(0.6, 0.12, 0.12), Color(0.5, 0.36, 0.2), Vector3.ZERO, {"metal": 0.5})
		"scrap":
			for k in range(4):
				_box(n, Vector3(sin(k * 2.0) * 0.5, 0.2 + 0.1 * k, cos(k * 2.0) * 0.4), Vector3(0.5 + 0.2 * k, 0.25, 0.3 + 0.1 * k), Color(0.3, 0.18, 0.12), Vector3(0.3 * k, 0.8 * k, 0.2))
			_cyl(n, Vector3(0.1, 0.5, 0.0), 0.14, 0.14, 1.3, Color(0.25, 0.2, 0.18), Vector3(0, 0, 1.1), 5)
		"copper":
			_torus(n, Vector3(0, 0.2, 0), 0.2, 0.6, Color(0.75, 0.38, 0.18), Vector3(0.4, 0, 0), {"metal": 0.7, "rough": 0.35})
			_cyl(n, Vector3(0.3, 0.15, 0.2), 0.12, 0.12, 0.8, Color(0.7, 0.35, 0.15), Vector3(0, 0, 1.4), 6, {"metal": 0.7})
		"helmet":
			_sph(n, Vector3.ZERO, 0.52, Color(0.72, 0.52, 0.2), 9, 5, {"metal": 0.7, "rough": 0.35})
			_cyl(n, Vector3(0, 0, 0.5), 0.2, 0.2, 0.15, Color(0.04, 0.1, 0.12), Vector3(PI / 2, 0, 0), 8, {"glow": Color(0.2, 0.5, 0.6), "glow_amt": 0.15})
			_torus(n, Vector3(0, -0.45, 0), 0.5, 0.65, Color(0.6, 0.42, 0.18), Vector3.ZERO, {"metal": 0.7})
		"crate":
			_box(n, Vector3.ZERO, Vector3(1.7, 1.1, 1.1), Color(0.34, 0.21, 0.1))
			_box(n, Vector3(-0.45, 0, 0), Vector3(0.12, 1.14, 1.14), Color(0.16, 0.12, 0.1), Vector3.ZERO, {"metal": 0.4})
			_box(n, Vector3(0.45, 0, 0), Vector3(0.12, 1.14, 1.14), Color(0.16, 0.12, 0.1), Vector3.ZERO, {"metal": 0.4})
		"log":
			var hatchl := _box(n, Vector3.ZERO, Vector3(1.9, 1.9, 1.9), Color(0.3, 0.3, 0.32))
			hatchl.name = "hatchbox"
			_cyl(n, Vector3.ZERO, 0.28, 0.28, 1.2, Color(0.62, 0.64, 0.66), Vector3(PI / 2, 0, 0.3), 8, {"metal": 0.8, "rough": 0.3, "glow": Color(1.0, 0.7, 0.2), "glow_amt": 0.5, "pulse": 0.35})
			var lidl := Node3D.new()
			lidl.name = "lock"
			n.add_child(lidl)
			_box(lidl, Vector3(0.0, 0.0, 0.98), Vector3(1.95, 1.95, 0.12), Color(0.34, 0.34, 0.37))
			_box(lidl, Vector3(0.0, 0.0, 1.06), Vector3(0.8, 0.5, 0.12), Color(0.9, 0.66, 0.2), Vector3.ZERO, {"glow": Color(1.0, 0.7, 0.2), "glow_amt": 0.4})
		"ti":
			_box(n, Vector3(0, 0.0, 0), Vector3(1.1, 0.4, 0.55), Color(0.78, 0.82, 0.86), Vector3(0, 0.2, 0), {"metal": 0.9, "rough": 0.25, "glow": Color(0.6, 0.8, 1.0), "glow_amt": 0.25})
			_box(n, Vector3(0.15, 0.4, 0.0), Vector3(1.1, 0.4, 0.55), Color(0.78, 0.82, 0.86), Vector3(0, -0.3, 0), {"metal": 0.9, "rough": 0.25, "glow": Color(0.6, 0.8, 1.0), "glow_amt": 0.25})
	item_nodes[id] = n


# ---------------------------------------------------------------- creatures
func _make_eel(e: Dictionary) -> Dictionary:
	var segs: Array = []
	var pts: Array = []
	var pale := Color(0.78, 0.8, 0.76)
	var n_seg := 10
	var holder := Node3D.new()
	root3.add_child(holder)
	var ep: Vector3 = e["pos"]
	var ed: Vector3 = e["dir"]
	for i in range(n_seg):
		var f := float(i) / float(n_seg - 1)
		var r := lerpf(1.1, 0.1, pow(f, 1.1))
		var pivot := Node3D.new()
		holder.add_child(pivot)
		_cyl(pivot, Vector3.ZERO, r * 0.9, r, 2.6, pale * (1.0 - 0.25 * f), Vector3(PI / 2, 0, 0), 8, {"rough": 0.5})
		if i % 2 == 1:
			_sph(pivot, Vector3(r * 0.85, 0.1, 0), 0.1, Color(0.6, 0.9, 1.0), 4, 2, {"glow": Color(0.5, 0.85, 1.0), "glow_amt": 2.0})
		segs.append(pivot)
		pts.append(ep - ed * 2.1 * float(i))
	# head: skull sphere, jaw and teeth on the first pivot
	var head: Node3D = segs[0]
	var skull := _sph(head, Vector3(0, 0.1, -0.6), 1.05, pale, 9, 5, {"rough": 0.5})
	skull.scale = Vector3(1.0, 0.8, 1.7)
	var jaw := Node3D.new()
	jaw.position = Vector3(0, -0.45, -0.2)
	head.add_child(jaw)
	_box(jaw, Vector3(0, -0.15, -1.1), Vector3(1.3, 0.3, 2.6), pale * 0.9)
	for k in range(6):
		var tz := -0.4 - float(k) * 0.42
		_cyl(jaw, Vector3(0.45, 0.2, tz), 0.0, 0.09, 0.5, Color(0.95, 0.95, 0.88), Vector3.ZERO, 4)
		_cyl(jaw, Vector3(-0.45, 0.2, tz), 0.0, 0.09, 0.5, Color(0.95, 0.95, 0.88), Vector3.ZERO, 4)
		_cyl(head, Vector3(0.45, -0.38, -0.7 - float(k) * 0.4), 0.09, 0.0, 0.5, Color(0.95, 0.95, 0.88), Vector3.ZERO, 4)
		_cyl(head, Vector3(-0.45, -0.38, -0.7 - float(k) * 0.4), 0.09, 0.0, 0.5, Color(0.95, 0.95, 0.88), Vector3.ZERO, 4)
	return {"holder": holder, "segs": segs, "pts": pts, "jaw": jaw, "open": 0.1}


func _make_jelly(j: Dictionary) -> Dictionary:
	var holder := Node3D.new()
	holder.position = j["pos"]
	root3.add_child(holder)
	var bells: Array = []
	var cnt: int = j["n"]
	var ph: float = j["ph"]
	for k in range(cnt):
		var b := Node3D.new()
		var a := ph + float(k) * 2.4
		b.position = Vector3(cos(a) * 2.4 * (0.4 + 0.2 * k), sin(a * 1.7) * 1.8, sin(a) * 2.4 * (0.4 + 0.2 * k))
		holder.add_child(b)
		var s := 0.7 + 0.12 * float(k % 3)
		_sph(b, Vector3.ZERO, s, Color(0.1, 0.3, 0.7), 8, 4, {"glow": Color(0.15, 0.5, 1.0), "glow_amt": 1.7, "rough": 0.4}, true)
		for t in range(5):
			var ta := float(t) * 1.256
			_cyl(b, Vector3(cos(ta) * s * 0.55, -s * 0.9, sin(ta) * s * 0.55), 0.03, 0.06, s * 1.8, Color(0.2, 0.5, 0.9), Vector3.ZERO, 4, {"glow": Color(0.2, 0.5, 1.0), "glow_amt": 1.3})
		bells.append(b)
	return {"holder": holder, "bells": bells}


func _make_stalker(s: Dictionary) -> Dictionary:
	var holder := Node3D.new()
	root3.add_child(holder)
	var body := Node3D.new()
	holder.add_child(body)
	var armor := Color(0.2, 0.18, 0.15)
	var armor2 := Color(0.28, 0.24, 0.18)
	_box(body, Vector3(0, 0, 0), Vector3(6.4, 3.0, 11.0), armor)
	for k in range(4):
		_box(body, Vector3(0, 1.7, -3.6 + float(k) * 2.4), Vector3(5.6 - float(k) * 0.3, 0.7, 2.2), armor2, Vector3(0.0, 0.0, 0.0))
	_box(body, Vector3(0, -0.2, -6.6), Vector3(4.2, 2.4, 3.8), armor2)
	var mand_l := _box(body, Vector3(1.5, -0.8, -9.2), Vector3(0.8, 0.8, 4.6), Color(0.46, 0.42, 0.34), Vector3(0, -0.25, 0))
	var mand_r := _box(body, Vector3(-1.5, -0.8, -9.2), Vector3(0.8, 0.8, 4.6), Color(0.46, 0.42, 0.34), Vector3(0, 0.25, 0))
	_sph(body, Vector3(1.0, 0.5, -8.4), 0.32, Color(1.0, 0.3, 0.1), 5, 3, {"glow": Color(1.0, 0.3, 0.08), "glow_amt": 3.0})
	_sph(body, Vector3(-1.0, 0.5, -8.4), 0.32, Color(1.0, 0.3, 0.1), 5, 3, {"glow": Color(1.0, 0.3, 0.08), "glow_amt": 3.0})
	_box(body, Vector3(0, -1.48, 0), Vector3(4.4, 0.1, 8.0), Color(1.0, 0.4, 0.1), Vector3.ZERO, {"glow": Color(1.0, 0.35, 0.08), "glow_amt": 1.6})
	var legs: Array = []
	for k in range(6):
		var side := 1.0 if k % 2 == 0 else -1.0
		var lz := -3.5 + float(k / 2) * 3.5
		var hip := Node3D.new()
		hip.position = Vector3(side * 3.0, -0.8, lz)
		body.add_child(hip)
		_cyl(hip, Vector3(side * 1.6, -0.4, 0), 0.34, 0.26, 3.4, armor2, Vector3(0, 0, side * 1.1), 5)
		_cyl(hip, Vector3(side * 3.2, -2.4, 0), 0.26, 0.12, 3.6, armor, Vector3(0, 0, side * 0.2), 5)
		legs.append(hip)
	body.scale = Vector3(1.25, 1.25, 1.25)
	return {"holder": holder, "body": body, "legs": legs, "mand_l": mand_l, "mand_r": mand_r, "phase": 0.0}


# ---------------------------------------------------------------- the bell
func _build_bell() -> void:
	bell = Node3D.new()
	root3.add_child(bell)
	var brass := Color(0.72, 0.5, 0.2)
	var dark := Color(0.5, 0.34, 0.14)
	var steel := Color(0.3, 0.34, 0.37)
	_sph(bell, Vector3.ZERO, R.BELL_R, brass, 14, 7, {"metal": 0.55, "rough": 0.42, "min_light": 0.03})
	_torus(bell, Vector3.ZERO, R.BELL_R - 0.06, R.BELL_R + 0.1, dark, Vector3.ZERO, {"metal": 0.5, "min_light": 0.03})
	_torus(bell, Vector3(0, 0.8, 0), 0.6, 1.5, dark, Vector3.ZERO, {"metal": 0.5})
	_cyl(bell, Vector3(0, 0, 1.55), 0.78, 0.84, 0.35, dark, Vector3(PI / 2, 0, 0), 12, {"metal": 0.6})
	_cyl(bell, Vector3(0, 0, 1.72), 0.62, 0.62, 0.1, Color(0.05, 0.1, 0.12), Vector3(PI / 2, 0, 0), 12, {"glow": Color(1.0, 0.7, 0.3), "glow_amt": 0.5})
	for sx in [-1.0, 1.0]:
		_cyl(bell, Vector3(sx * 1.75, -0.5, 0.0), 0.5, 0.5, 2.6, steel, Vector3(PI / 2, 0, 0), 8, {"metal": 0.5})
		_sph(bell, Vector3(sx * 1.75, -0.5, 1.3), 0.5, steel, 8, 4, {"metal": 0.5})
		_sph(bell, Vector3(sx * 1.75, -0.5, -1.3), 0.5, steel, 8, 4, {"metal": 0.5})
		_cyl(bell, Vector3(sx * 1.3, 0.1, 0.0), 0.12, 0.12, 1.0, dark, Vector3(0, 0, sx * 0.9), 5)
		# thrusters
		_cyl(bell, Vector3(sx * 1.1, -0.4, -1.7), 0.36, 0.42, 1.0, steel, Vector3(PI / 2, 0, 0), 8, {"metal": 0.5})
		_cyl(bell, Vector3(sx * 1.1, -0.4, -2.28), 0.5, 0.5, 0.08, Color(0.1, 0.12, 0.14), Vector3(PI / 2, 0, 0), 10)
		# skids
		_cyl(bell, Vector3(sx * 1.1, -1.9, 0.8), 0.1, 0.1, 1.1, steel, Vector3(0, 0, sx * 0.35), 5)
		_cyl(bell, Vector3(sx * 1.1, -1.9, -0.8), 0.1, 0.1, 1.1, steel, Vector3(0, 0, sx * 0.35), 5)
		_box(bell, Vector3(sx * 1.4, -2.4, 0.0), Vector3(0.2, 0.12, 3.0), steel)
	lamp_a = _sph(bell, Vector3(-0.7, 1.55, 1.0), 0.22, Color(1, 0.95, 0.8), 6, 3, {"glow": Color(1.0, 0.95, 0.8), "glow_amt": 3.0})
	lamp_b = _sph(bell, Vector3(0.7, 1.55, 1.0), 0.22, Color(1, 0.95, 0.8), 6, 3, {"glow": Color(1.0, 0.95, 0.8), "glow_amt": 3.0})
	_cyl(bell, Vector3(-0.7, 1.4, 0.9), 0.24, 0.12, 0.5, dark, Vector3(PI / 2.3, 0, 0), 6)
	_cyl(bell, Vector3(0.7, 1.4, 0.9), 0.24, 0.12, 0.5, dark, Vector3(PI / 2.3, 0, 0), 6)
	# claw arm hangs under the front of the bell
	claw_arm = Node3D.new()
	claw_arm.position = Vector3(0.0, -1.1, 1.4)
	bell.add_child(claw_arm)
	_box(claw_arm, Vector3(0, 0, 0.9), Vector3(0.28, 0.28, 1.9), steel, Vector3.ZERO, {"metal": 0.6})
	claw_fore = Node3D.new()
	claw_fore.position = Vector3(0, 0, 1.9)
	claw_arm.add_child(claw_fore)
	_box(claw_fore, Vector3(0, 0, 0.8), Vector3(0.22, 0.22, 1.7), dark, Vector3.ZERO, {"metal": 0.6})
	claw_jaw_a = Node3D.new()
	claw_jaw_a.position = Vector3(0, 0.05, 1.7)
	claw_fore.add_child(claw_jaw_a)
	_box(claw_jaw_a, Vector3(0, 0.0, 0.4), Vector3(0.12, 0.1, 0.9), steel)
	claw_jaw_b = Node3D.new()
	claw_jaw_b.position = Vector3(0, -0.05, 1.7)
	claw_fore.add_child(claw_jaw_b)
	_box(claw_jaw_b, Vector3(0, 0.0, 0.4), Vector3(0.12, 0.1, 0.9), steel)
	rack = Node3D.new()
	rack.position = Vector3(0, -2.5, 0)
	bell.add_child(rack)
	var tm := CylinderMesh.new()
	tm.top_radius = 0.04
	tm.bottom_radius = 0.04
	tm.height = 1.0
	tm.radial_segments = 4
	tether = _mi(root3, tm, _mat(Color(0.12, 0.12, 0.12), {"min_light": 0.0}))


func _rebuild_rack() -> void:
	for c in rack.get_children():
		c.queue_free()
	var k := 0
	for c in sim.cargo:
		var ty: String = c["type"]
		var holder := Node3D.new()
		holder.position = Vector3(-1.2 + float(k % 4) * 0.8, -0.2 - float(k / 4) * 0.7, -0.4 + float(k % 2) * 0.8)
		holder.scale = Vector3(0.42, 0.42, 0.42)
		rack.add_child(holder)
		match ty:
			"safe":
				_box(holder, Vector3.ZERO, Vector3(1.6, 1.8, 1.4), Color(0.16, 0.24, 0.19), Vector3.ZERO, {"metal": 0.3})
			"box":
				_box(holder, Vector3.ZERO, Vector3(1.3, 0.9, 0.9), Color(0.95, 0.4, 0.08), Vector3.ZERO, {"glow": Color(1.0, 0.4, 0.1), "glow_amt": 0.25})
			"scrap":
				_box(holder, Vector3.ZERO, Vector3(0.9, 0.4, 0.6), Color(0.3, 0.18, 0.12), Vector3(0.3, 0.8, 0.2))
			"copper":
				_torus(holder, Vector3.ZERO, 0.2, 0.6, Color(0.75, 0.38, 0.18), Vector3(0.4, 0, 0), {"metal": 0.7})
			"helmet":
				_sph(holder, Vector3.ZERO, 0.52, Color(0.72, 0.52, 0.2), 8, 4, {"metal": 0.7})
			"crate":
				_box(holder, Vector3.ZERO, Vector3(1.7, 1.1, 1.1), Color(0.34, 0.21, 0.1))
			"log":
				_cyl(holder, Vector3.ZERO, 0.28, 0.28, 1.2, Color(0.62, 0.64, 0.66), Vector3(PI / 2, 0, 0.3), 8, {"metal": 0.8, "glow": Color(1.0, 0.7, 0.2), "glow_amt": 0.8})
			"ti":
				_box(holder, Vector3.ZERO, Vector3(1.1, 0.4, 0.55), Color(0.78, 0.82, 0.86), Vector3.ZERO, {"metal": 0.9, "glow": Color(0.6, 0.8, 1.0), "glow_amt": 0.4})
		k += 1


# ======================================================================= update
func _face(dir: Vector3) -> Basis:
	var d := dir.normalized()
	var up := Vector3.UP
	if absf(d.dot(up)) > 0.97:
		up = Vector3.RIGHT
	return Basis.looking_at(d, up)


func update(dt: float) -> void:
	if sim == null or root3 == null:
		return
	time_s += dt
	lamp_t += dt
	var depth: float = sim.depth()
	# ---- bell
	var pitch: float = clampf(-sim.vel.y * 0.06, -0.25, 0.25)
	bell.position = sim.pos
	bell.basis = Basis(Vector3.UP, sim.heading) * Basis(Vector3.RIGHT, pitch)
	bell.visible = free_cam or show_bell_in_cockpit
	var lights_on: bool = sim.power_on(1)
	if light_on_override >= 0:
		lights_on = light_on_override == 1
	lamp_a.visible = lights_on
	lamp_b.visible = lights_on
	if tether != null:
		var top := Vector3(sim.world.center_x(0.0), 3.0, -10.0)
		var mid: Vector3 = (top + sim.pos + Vector3(0, 1.6, 0)) * 0.5
		var len: float = top.distance_to(sim.pos + Vector3(0, 1.6, 0))
		tether.position = mid
		tether.scale = Vector3(1, len, 1)
		tether.basis = _face((top - sim.pos).normalized()) * Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1, len, 1))
		tether.visible = free_cam
	# claw animation
	var ext := 0.0
	if sim.claw["active"]:
		ext = 1.0
	claw_arm.rotation.x = lerpf(claw_arm.rotation.x, -0.15 - 0.5 * ext * 0.0 + (0.0 if ext > 0.5 else 0.9), clampf(dt * 5.0, 0.0, 1.0))
	claw_fore.rotation.x = lerpf(claw_fore.rotation.x, 0.0 if ext > 0.5 else 0.2, clampf(dt * 5.0, 0.0, 1.0))
	var snap := 0.0
	if sim.claw["active"]:
		snap = 0.35 + 0.35 * sin(time_s * 9.0)
	else:
		snap = 0.5
	claw_jaw_a.rotation.y = lerpf(claw_jaw_a.rotation.y, snap, clampf(dt * 8.0, 0.0, 1.0))
	claw_jaw_b.rotation.y = -claw_jaw_a.rotation.y
	var sig := ""
	for c in sim.cargo:
		sig += String(c["type"]) + ","
	if sig != cargo_sig:
		cargo_sig = sig
		_rebuild_rack()
	# ---- camera
	var aim: Vector3 = sim.aim_dir()
	cam_aim = cam_aim.lerp(aim, clampf(dt * 10.0, 0.0, 1.0)) if dt > 0.0 else aim
	if free_cam:
		cam.global_transform = free_xform
		cam.fov = free_fov
	else:
		var sh: float = sim.shake
		shake_vec = Vector3(sin(time_s * 41.0), sin(time_s * 53.0 + 1.0), sin(time_s * 37.0 + 2.0)) * sh * 0.09
		cam_pos = sim.pos + Vector3(0, 0.15, 0) + shake_vec * 0.5
		var b := Basis.looking_at(cam_aim.normalized(), Vector3.UP)
		var dlt := atan(cam_shift_frac * tan(deg_to_rad(68.0 * 0.5)))
		b = b * Basis(Vector3.RIGHT, -dlt)
		b = b * Basis(Vector3.FORWARD, shake_vec.z * 0.5)
		cam.global_transform = Transform3D(b, cam_pos)
		cam.fov = 68.0
	# ---- floodlight
	spot.visible = lights_on
	var sp_dir: Vector3 = cam_aim if not free_cam else aim
	spot.global_transform = Transform3D(_face(sp_dir), sim.pos + sp_dir * 1.0 + Vector3(0, 0.6, 0))
	# ---- environment follows depth
	var sf := clampf(1.0 - depth / 75.0, 0.0, 1.0)
	var sf2 := pow(sf, 1.6)
	var deep := Color(0.0, 0.012, 0.026)
	var shallow := Color(0.05, 0.42, 0.55)
	var col := deep.lerp(shallow, sf2)
	env.background_color = col
	env.fog_light_color = col
	env.fog_density = lerpf(0.0014, 0.017, sf2)
	env.ambient_light_color = Color(0.03, 0.1, 0.16).lerp(Color(0.2, 0.5, 0.62), sf)
	env.ambient_light_energy = 0.08 + 0.9 * sf2 + boost_ambient
	sun.light_energy = 1.15 * sf2
	sun.visible = sf2 > 0.01
	surface_mat.albedo_color = Color(0.4, 0.85, 0.95, clampf(1.0 - depth / 55.0, 0.0, 1.0) * 0.85)
	surface.visible = depth < 60.0
	# ---- sonar uniforms
	var p0 := Vector4(-1.0, 100.0, 6.0, -1.0)
	var p1 := Vector4(-1.0, 100.0, 6.0, -1.0)
	var o0 := Vector3.ZERO
	var d0 := Vector3(0, 0, 1)
	var o1 := Vector3.ZERO
	var d1 := Vector3(0, 0, 1)
	var np: int = sim.pings.size()
	if np >= 1:
		var a: Dictionary = sim.pings[np - 1]
		o0 = a["pos"]
		d0 = a["dir"]
		p0 = Vector4(a["t"], a["range"], a["dur"], a["cos"])
	if np >= 2:
		var b2: Dictionary = sim.pings[np - 2]
		o1 = b2["pos"]
		d1 = b2["dir"]
		p1 = Vector4(b2["t"], b2["range"], b2["dur"], b2["cos"])
	for m in mats:
		m.set_shader_parameter("time_s", time_s)
		m.set_shader_parameter("p0_o", o0)
		m.set_shader_parameter("p0_d", d0)
		m.set_shader_parameter("p0_k", p0)
		m.set_shader_parameter("p1_o", o1)
		m.set_shader_parameter("p1_d", d1)
		m.set_shader_parameter("p1_k", p1)
	# ---- items
	for it in sim.items:
		var id: int = it["id"]
		if not item_nodes.has(id):
			_make_item_node(it)
		var n: Node3D = item_nodes[id]
		n.visible = not it["taken"]
		n.position = it["pos"]
		var lk: Node = n.get_node_or_null("lock")
		if lk != null:
			lk.visible = it["lock"] != "none"
			if it["lock"] == "none":
				var hb: Node = n.get_node_or_null("hatchbox")
				if hb != null:
					hb.visible = false
	# ---- creatures
	for i in range(sim.eels.size()):
		_anim_eel(sim.eels[i], eel_nodes[i], dt)
	for i in range(sim.jellies.size()):
		_anim_jelly(sim.jellies[i], jelly_nodes[i])
	for i in range(sim.stalkers.size()):
		_anim_stalker(sim.stalkers[i], stalker_nodes[i], dt)
	_sync_decoys()
	# ---- marine snow
	snow.global_position = cam.global_position


func _anim_eel(e: Dictionary, nd: Dictionary, dt: float) -> void:
	var pts: Array = nd["pts"]
	var segs: Array = nd["segs"]
	var head: Vector3 = e["pos"]
	var dir: Vector3 = e["dir"]
	pts[0] = head
	var L := 2.1
	for i in range(1, pts.size()):
		var prev: Vector3 = pts[i - 1]
		var cur: Vector3 = pts[i]
		var v := cur - prev
		if v.length() < 0.01:
			v = -dir * L
		cur = prev + v.normalized() * L
		pts[i] = cur
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.normalized()
	var sp: float = e["speed"]
	for i in range(segs.size()):
		var f := float(i) / float(segs.size() - 1)
		var wob := sin(time_s * (2.0 + sp * 0.35) - float(i) * 0.8) * (0.25 + 0.6 * f) * (0.4 + 0.1 * sp)
		var p: Vector3 = pts[i] + side * wob
		var ahead: Vector3 = pts[maxi(i - 1, 0)] + side * sin(time_s * (2.0 + sp * 0.35) - float(maxi(i - 1, 0)) * 0.8) * (0.25 + 0.6 * f)
		var d: Vector3 = (ahead - p) if i > 0 else dir
		if d.length() < 0.01:
			d = dir
		var seg: Node3D = segs[i]
		seg.transform = Transform3D(_face(d), p)
	var st: String = e["state"]
	var tgt := 0.12
	if st == "hunt":
		tgt = 0.55 + 0.1 * sin(time_s * 14.0)
	elif st == "retreat":
		tgt = 0.85 if float(e["state_t"]) < 1.2 else 0.12
	elif st == "linger":
		tgt = 0.3 + 0.2 * sin(time_s * 10.0)
	nd["open"] = lerpf(float(nd["open"]), tgt, clampf(dt * 9.0, 0.0, 1.0))
	var jawn: Node3D = nd["jaw"]
	jawn.rotation.x = float(nd["open"])


func _anim_jelly(j: Dictionary, nd: Dictionary) -> void:
	var holder: Node3D = nd["holder"]
	var p: Vector3 = j["pos"]
	holder.position = p + Vector3(0, sin(time_s * 0.6 + float(j["ph"])) * 0.6, 0)
	var bells: Array = nd["bells"]
	var flash := 1.0 if float(j["cd"]) > R.EMP_COOLDOWN - 1.0 else 0.0
	for i in range(bells.size()):
		var b: Node3D = bells[i]
		var pulse := 1.0 + 0.12 * sin(time_s * 2.2 + float(i) * 1.3)
		b.scale = Vector3(pulse, 1.0 / pulse, pulse) * (1.0 + flash * 0.5)
		b.position.y += sin(time_s * 0.9 + float(i)) * 0.004


func _anim_stalker(s: Dictionary, nd: Dictionary, dt: float) -> void:
	var holder: Node3D = nd["holder"]
	var p: Vector3 = s["pos"]
	var d: Vector3 = s["dir"]
	holder.transform = Transform3D(_face(d), p + Vector3(0, 0.6, 0))
	var sp: float = s["speed"]
	nd["phase"] = float(nd["phase"]) + dt * sp * 1.6
	var legs: Array = nd["legs"]
	for i in range(legs.size()):
		var lg: Node3D = legs[i]
		lg.rotation.y = sin(float(nd["phase"]) + float(i) * 1.9) * 0.35
	var st: String = s["state"]
	var open := 0.15
	if st == "chase":
		open = 0.45 + 0.1 * sin(time_s * 8.0)
	elif st == "retreat" and float(s["state_t"]) < 1.5:
		open = 0.6
	var ml: Node3D = nd["mand_l"]
	var mr: Node3D = nd["mand_r"]
	ml.rotation.y = -0.25 - open
	mr.rotation.y = 0.25 + open


func _sync_decoys() -> void:
	while decoy_nodes.size() < sim.decoys.size():
		var n := Node3D.new()
		root3.add_child(n)
		_cyl(n, Vector3.ZERO, 0.22, 0.22, 0.8, Color(0.5, 0.2, 0.1), Vector3.ZERO, 6)
		_sph(n, Vector3(0, 0.5, 0), 0.16, Color(1, 0.2, 0.1), 5, 3, {"glow": Color(1.0, 0.2, 0.1), "glow_amt": 3.0, "pulse": 1.7})
		decoy_nodes.append(n)
	for i in range(decoy_nodes.size()):
		var nd: Node3D = decoy_nodes[i]
		if i < sim.decoys.size():
			nd.visible = true
			nd.position = sim.decoys[i]["pos"]
		else:
			nd.visible = false
