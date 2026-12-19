extends Node3D

const Puffs := preload("res://scripts/puffs.gd")
## Builds and animates the 3D scene from the sim. Everything is generated in code: low-poly meshes, no imported art.

const R = preload("res://scripts/rules.gd")

var sim
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var cam_yaw := 0.0
var cam_pitch := 0.62
var cam_dist := 10.5
var free_cam := false
var free_xform := Transform3D.IDENTITY
var free_fov := 62.0
var menu_mode := false
var menu_t := 0.0
var time := 0.0
var walk_t := 0.0

var mats := {}
var soft_tex: Texture2D
var follower: Node3D
var snow: CPUParticles3D
var storm_snow: CPUParticles3D
var rig: Node3D
var rig_parts := {}
var player: Node3D
var pl := {}
var core_nodes := {}
var echo_nodes := {}
var fp_nodes: Array = []
var flare_nodes: Array = []
var ring_nodes: Array = []
var mimic_node: Node3D
var relay_parts := {}
var drill_fx: Puffs
var cam_pos := Vector3.ZERO


# =================================================================== helpers
func mat(col: Color, emis: float = 0.0, unshaded: bool = false, alpha: float = 1.0, double: bool = false) -> StandardMaterial3D:
	var k := "%s|%.2f|%s|%.2f|%s" % [col.to_html(true), emis, str(unshaded), alpha, str(double)]
	if mats.has(k):
		return mats[k]
	var m := make_mat(col, emis, unshaded, alpha, double)
	mats[k] = m
	return m


func make_mat(col: Color, emis: float = 0.0, unshaded: bool = false, alpha: float = 1.0, double: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = 0.9
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emis
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func add_mi(parent: Node, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func box(parent: Node, size: Vector3, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return add_mi(parent, bm, m, pos, rot)


func cyl(parent: Node, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, seg: int = 8, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	return add_mi(parent, cm, m, pos, rot)


func sph(parent: Node, r: float, pos: Vector3, m: Material, seg: int = 10) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(seg / 2, 3)
	return add_mi(parent, sm, m, pos)


## A faceted crystal: a prism that tapers to a point. Flat shaded.
func crystal_mesh(sides: int, r: float, h: float, tip: float, taper: float = 0.85) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var r0: Array = []
	var r1: Array = []
	for i in range(sides):
		var a := TAU * float(i) / float(sides)
		r0.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		r1.append(Vector3(cos(a) * r * taper, h, sin(a) * r * taper))
	var apex := Vector3(0.0, h + tip, 0.0)
	for i in range(sides):
		var j := (i + 1) % sides
		for v in [r0[i], r1[j], r0[j], r0[i], r1[i], r1[j], r1[i], apex, r1[j]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func glow(parent: Node, col: Color, size: float, pos: Vector3) -> MeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = soft_tex
	m.albedo_color = col
	m.no_depth_test = false
	m.disable_receive_shadows = true
	return add_mi(parent, qm, m, pos)


func omni(parent: Node, col: Color, energy: float, rng: float, pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.4
	l.position = pos
	parent.add_child(l)
	return l


func puff_particles(parent: Node, col: Color, amount: int, life: float, size: float, vel: float, pos: Vector3) -> Puffs:
	var p: Puffs = Puffs.new()
	p.amount = amount
	p.lifetime = life
	p.vel_min = vel * 0.6
	p.vel_max = vel
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	p.position = pos
	parent.add_child(p)
	p.setup(soft_tex, col)
	return p


# =================================================================== build
func build(s) -> void:
	sim = s
	for c in get_children():
		c.queue_free()
	mats.clear()
	core_nodes.clear()
	echo_nodes.clear()
	fp_nodes.clear()
	flare_nodes.clear()
	ring_nodes.clear()
	mimic_node = null
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	soft_tex = gt
	_build_env()
	_build_terrain()
	_build_crevasses()
	_build_decor()
	_build_rig()
	_build_relay()
	_build_player()
	_build_cores()
	_build_weather()
	cam = Camera3D.new()
	cam.far = 420.0
	cam.near = 0.15
	cam.fov = 62.0
	add_child(cam)
	cam.current = true
	cam_pos = sim.pos + Vector3(0, 7, 9)
	update(0.0)


func _build_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.02, 0.04, 0.10)
	sm.sky_horizon_color = Color(0.13, 0.19, 0.30)
	sm.ground_horizon_color = Color(0.13, 0.19, 0.30)
	sm.ground_bottom_color = Color(0.05, 0.08, 0.14)
	sm.sky_curve = 0.25
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.32, 0.55)
	env.ambient_light_energy = 0.40
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.09, 0.17)
	env.fog_density = 0.02
	env.fog_sky_affect = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.55, 0.70, 1.0)
	sun.light_energy = 0.62
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(28.0), 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)


func _terrain_color(x: float, z: float, y: float) -> Color:
	var d := Vector2(x, z).length()
	var n: float = sim.world.fine.get_noise_2d(x * 1.7, z * 1.7)
	var c := Color(0.50, 0.60, 0.76)
	c = c.lerp(Color(0.60, 0.78, 0.95), clampf((-y - 0.6) * 0.5, 0.0, 0.7))
	c = c.lerp(Color(0.52, 0.64, 0.80), clampf((d - (R.FIELD - 12.0)) / 14.0, 0.0, 1.0))
	var k := 0.93 + n * 0.09
	return Color(c.r * k, c.g * k, c.b * minf(1.0, k + 0.03))


func _build_terrain() -> void:
	var w = sim.world
	var step := 3.0
	var half := 156.0
	var cells := 13                       # 13 x 13 chunks, each chunk is its own mesh so nearby lights light it properly
	var per := int((half * 2.0) / step) / cells
	var m := make_mat(Color(1, 1, 1), 0.0, false, 1.0, true)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)
	for cz in range(cells):
		for cx in range(cells):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(-1)
			for iz in range(per):
				for ix in range(per):
					var x0 := -half + float(cx * per + ix) * step
					var z0 := -half + float(cz * per + iz) * step
					var x1 := x0 + step
					var z1 := z0 + step
					var p00 := Vector3(x0, w.height(x0, z0), z0)
					var p10 := Vector3(x1, w.height(x1, z0), z0)
					var p11 := Vector3(x1, w.height(x1, z1), z1)
					var p01 := Vector3(x0, w.height(x0, z1), z1)
					var flip := ((cx * per + ix) + (cz * per + iz)) % 2 == 0
					var tris: Array = [p00, p11, p10, p00, p01, p11] if flip else [p00, p01, p10, p10, p01, p11]
					for k in range(2):
						var a: Vector3 = tris[k * 3]
						var b: Vector3 = tris[k * 3 + 1]
						var c: Vector3 = tris[k * 3 + 2]
						var cen := (a + b + c) / 3.0
						st.set_color(_terrain_color(cen.x, cen.z, cen.y))
						st.add_vertex(a)
						st.set_color(_terrain_color(cen.x, cen.z, cen.y))
						st.add_vertex(b)
						st.set_color(_terrain_color(cen.x, cen.z, cen.y))
						st.add_vertex(c)
			st.generate_normals()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = m
			root.add_child(mi)


func _build_crevasses() -> void:
	var dark := make_mat(Color(0.015, 0.03, 0.08), 0.0, true, 1.0, true)
	var rim := make_mat(Color(0.45, 0.85, 1.0), 1.4, true, 0.55, true)
	for c in sim.world.crevasses:
		var cp: Vector3 = c["pos"]
		var r: float = c["r"]
		var pts: PackedFloat32Array = c["pts"]
		var n := pts.size()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var center := Vector3(cp.x, sim.world.height(cp.x, cp.z) + 0.07, cp.z)
		for i in range(n):
			var j := (i + 1) % n
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(j) / float(n)
			var r0 := r * 0.95 * pts[i]
			var r1 := r * 0.95 * pts[j]
			var v0 := Vector3(cp.x + cos(a0) * r0, 0.0, cp.z + sin(a0) * r0)
			var v1 := Vector3(cp.x + cos(a1) * r1, 0.0, cp.z + sin(a1) * r1)
			v0.y = sim.world.height(v0.x, v0.z) + 0.07
			v1.y = sim.world.height(v1.x, v1.z) + 0.07
			for v in [center, v0, v1]:
				st.add_vertex(v)
			# a bright lip around the edge
			var o0 := Vector3(cp.x + cos(a0) * (r0 + 0.7), 0.0, cp.z + sin(a0) * (r0 + 0.7))
			var o1 := Vector3(cp.x + cos(a1) * (r1 + 0.7), 0.0, cp.z + sin(a1) * (r1 + 0.7))
			o0.y = sim.world.height(o0.x, o0.z) + 0.09
			o1.y = sim.world.height(o1.x, o1.z) + 0.09
			for v in [v0, o0, o1, v0, o1, v1]:
				st2.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = dark
		add_child(mi)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = st2.commit()
		mi2.material_override = rim
		add_child(mi2)


func _build_decor() -> void:
	var ice := mat(Color(0.62, 0.80, 0.95), 0.25)
	var ice_dark := mat(Color(0.34, 0.50, 0.72), 0.1)
	var canvas := mat(Color(0.78, 0.45, 0.16))
	var wood := mat(Color(0.30, 0.22, 0.16))
	var metal := mat(Color(0.30, 0.34, 0.40))
	for d in sim.world.decor:
		var kind: String = d["kind"]
		var p: Vector3 = d["pos"]
		var sc: float = d["scale"]
		var rot: float = d["rot"]
		var n := Node3D.new()
		n.position = p
		n.rotation.y = rot
		n.scale = Vector3.ONE * sc
		add_child(n)
		match kind:
			"spire":
				var m := ice if int(p.x * 7.0) % 2 == 0 else ice_dark
				add_mi(n, crystal_mesh(5, 3.4, 9.0 + sc * 5.0, 6.0, 0.55), m, Vector3(0, -2.0, 0), Vector3(0.05, 0, 0.04))
			"block":
				var h := 1.4 + sc
				add_mi(n, crystal_mesh(5, 1.7, h, 0.5, 0.8), ice if sc > 1.4 else ice_dark, Vector3(0, -0.4, 0), Vector3(0.1, 0, 0.08))
			"tent":
				add_mi(n, crystal_mesh(4, 1.9, 1.6, 0.9, 0.5), canvas, Vector3(0, 0, 0), Vector3(0, PI / 4.0, 0))
				box(n, Vector3(0.8, 1.1, 0.06), Vector3(0, 0.55, 1.35), mat(Color(0.05, 0.05, 0.08)))
			"crate":
				box(n, Vector3(1.0, 0.8, 0.8), Vector3(0, 0.4, 0), wood)
				box(n, Vector3(0.7, 0.6, 0.7), Vector3(0.25, 1.1, 0.1), wood, Vector3(0, 0.4, 0))
			"pole":
				cyl(n, 0.05, 0.07, 3.6, Vector3(0, 1.8, 0), metal, 6)
				box(n, Vector3(0.7, 0.4, 0.04), Vector3(0.38, 3.2, 0), mat(Color(0.8, 0.15, 0.1)))
			"sled":
				box(n, Vector3(2.8, 0.18, 1.0), Vector3(0, 0.25, 0), wood, Vector3(0, 0, 0.12))
				box(n, Vector3(2.8, 0.1, 0.1), Vector3(0, 0.1, 0.55), metal)
				box(n, Vector3(2.8, 0.1, 0.1), Vector3(0, 0.1, -0.55), metal)


func _build_rig() -> void:
	rig = Node3D.new()
	rig.position = sim.world.rig_pos
	add_child(rig)
	var body := mat(Color(0.82, 0.36, 0.12))
	var trim := mat(Color(0.12, 0.14, 0.19))
	var steel := mat(Color(0.22, 0.25, 0.31))
	var tread := mat(Color(0.06, 0.07, 0.09))
	for sz in [-1.95, 1.95]:
		box(rig, Vector3(7.4, 1.1, 0.95), Vector3(0, 0.62, sz), tread)
		for sx in [-3.7, 3.7]:
			cyl(rig, 0.55, 0.55, 0.95, Vector3(sx, 0.62, sz), tread, 10, Vector3(PI / 2.0, 0, 0))
	box(rig, Vector3(7.0, 1.5, 3.2), Vector3(0, 1.7, 0), body)
	box(rig, Vector3(7.1, 0.25, 3.3), Vector3(0, 0.98, 0), trim)
	box(rig, Vector3(2.9, 1.6, 3.0), Vector3(1.7, 3.25, 0), mat(Color(0.88, 0.42, 0.16)))
	var win := make_mat(Color(1.0, 0.72, 0.32), 1.0, false)
	rig_parts["win"] = win
	box(rig, Vector3(0.06, 1.0, 2.5), Vector3(3.17, 3.35, 0), win)
	box(rig, Vector3(1.7, 0.8, 0.06), Vector3(1.6, 3.4, 1.53), win)
	box(rig, Vector3(1.7, 0.8, 0.06), Vector3(1.6, 3.4, -1.53), win)
	box(rig, Vector3(2.9, 1.6, 3.0), Vector3(-2.3, 3.2, 0), steel)
	box(rig, Vector3(3.0, 0.2, 3.1), Vector3(-2.3, 4.05, 0), trim)
	var hatch := make_mat(Color(1.0, 0.45, 0.1), 2.0, false)
	rig_parts["hatch"] = hatch
	box(rig, Vector3(1.4, 1.2, 0.1), Vector3(-2.2, 1.9, 1.62), trim)
	box(rig, Vector3(1.1, 0.9, 0.12), Vector3(-2.2, 1.9, 1.66), hatch)
	cyl(rig, 0.3, 0.34, 2.0, Vector3(-3.2, 5.0, 0.7), trim, 8)
	box(rig, Vector3(2.4, 0.1, 2.4), Vector3(1.7, 4.15, 0), trim)
	box(rig, Vector3(0.7, 0.5, 0.9), Vector3(1.2, 4.45, 0.4), steel)
	box(rig, Vector3(0.9, 0.4, 0.6), Vector3(2.2, 4.4, -0.5), steel)
	cyl(rig, 0.04, 0.05, 3.2, Vector3(0.7, 5.7, -1.0), steel, 5)
	box(rig, Vector3(0.7, 0.05, 0.5), Vector3(0.7, 7.2, -1.0), steel, Vector3(0, 0, 0.3))
	for sz in [-1.0, 1.0]:
		var hl := make_mat(Color(1.0, 0.95, 0.75), 2.5, true)
		box(rig, Vector3(0.18, 0.28, 0.5), Vector3(3.5, 1.9, sz), hl)
		var sp := SpotLight3D.new()
		sp.light_color = Color(1.0, 0.92, 0.75)
		sp.light_energy = 2.2
		sp.spot_range = 34.0
		sp.spot_angle = 30.0
		sp.position = Vector3(3.6, 1.9, sz)
		sp.rotation = Vector3(-0.12, -PI / 2.0, 0)
		rig.add_child(sp)
	# dashboard lights on the cab roof: fuel, furnace heat, resonance
	for i in range(3):
		var dm := make_mat(Color(0.2, 1.0, 0.4), 2.0, false)
		rig_parts["dash%d" % i] = dm
		box(rig, Vector3(0.28, 0.16, 0.5), Vector3(2.9, 4.3, -0.85 + 0.85 * float(i)), dm)
	# the shroud, thrown over the stack
	var shr := box(rig, Vector3(3.2, 2.4, 3.3), Vector3(-2.3, 3.1, 0), mat(Color(0.07, 0.09, 0.12), 0.0, false, 0.93))
	shr.visible = false
	rig_parts["shroud"] = shr
	# frost that grows over the hull when a Frost-Walker touches it
	var fr := Node3D.new()
	fr.visible = false
	rig.add_child(fr)
	for i in range(14):
		var a := float(i) * 1.7
		var cm := crystal_mesh(5, 0.35, 1.2 + 0.1 * float(i % 4), 0.5, 0.6)
		add_mi(fr, cm, mat(Color(0.75, 0.93, 1.0), 0.9, false, 0.85), Vector3(cos(a) * 3.0 - 0.4, 1.3 + 0.2 * float(i % 3), sin(a) * 1.6), Vector3(sin(a) * 0.5, a, cos(a) * 0.6))
	rig_parts["frost"] = fr
	rig_parts["light"] = omni(rig, Color(1.0, 0.55, 0.2), 1.5, 16.0, Vector3(-2.2, 2.4, 3.0))
	rig_parts["cab_light"] = omni(rig, Color(1.0, 0.75, 0.4), 0.6, 8.0, Vector3(2.4, 3.6, 2.2))
	rig_parts["steam"] = puff_particles(rig, Color(0.9, 0.93, 1.0), 40, 4.0, 3.2, 1.6, Vector3(-3.2, 6.2, 0.7))
	rig_parts["hatch_steam"] = puff_particles(rig, Color(1.0, 0.8, 0.6), 28, 2.4, 2.2, 1.2, Vector3(-2.2, 2.6, 2.1))
	# a flat ring on the snow that shows how far the furnace warms
	var warm := make_mat(Color(1.0, 0.6, 0.25), 1.0, true, 0.22, true)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.985
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	var wr := add_mi(rig, tm, warm, Vector3(0, 0.12, 0))
	wr.scale = Vector3(8, 6, 8)
	rig_parts["warm_ring"] = wr


func _build_relay() -> void:
	var p: Vector3 = sim.world.relay_pos
	var n := Node3D.new()
	n.position = p
	add_child(n)
	var steel := mat(Color(0.34, 0.38, 0.45))
	var dark := mat(Color(0.10, 0.12, 0.16))
	for i in range(3):
		var a := TAU * float(i) / 3.0
		cyl(n, 0.07, 0.12, 9.0, Vector3(cos(a) * 0.7, 4.4, sin(a) * 0.7), steel, 5, Vector3(-sin(a) * 0.1, 0, cos(a) * 0.1))
	for h in [2.0, 4.2, 6.4]:
		box(n, Vector3(1.2, 0.08, 1.2), Vector3(0, h, 0), steel, Vector3(0, 0.5, 0))
	sph(n, 0.9, Vector3(0, 9.3, 0), mat(Color(0.7, 0.75, 0.82)), 8).scale = Vector3(1.0, 0.35, 1.0)
	var beacon := make_mat(Color(1.0, 0.25, 0.2), 3.0, true)
	relay_parts["beacon"] = beacon
	sph(n, 0.22, Vector3(0, 10.0, 0), beacon, 6)
	box(n, Vector3(1.5, 1.3, 0.9), Vector3(1.6, 0.65, 0), dark)
	var scr := make_mat(Color(0.4, 1.0, 0.8), 1.6, true)
	relay_parts["screen"] = scr
	box(n, Vector3(1.1, 0.7, 0.05), Vector3(1.6, 0.8, 0.48), scr)
	relay_parts["light"] = omni(n, Color(0.5, 1.0, 0.9), 0.8, 9.0, Vector3(1.6, 1.8, 1.2))
	var col := make_mat(Color(0.6, 0.95, 1.0), 2.0, true, 0.0, true)
	relay_parts["col_mat"] = col
	var column := cyl(n, 0.5, 1.2, 140.0, Vector3(0, 72.0, 0), col, 10)
	column.visible = false
	relay_parts["column"] = column
	relay_parts["node"] = n


func _build_player() -> void:
	player = Node3D.new()
	add_child(player)
	pl.clear()
	var parka := mat(Color(0.14, 0.26, 0.42))
	var stripe := mat(Color(0.95, 0.42, 0.10))
	var dark := mat(Color(0.08, 0.10, 0.14))
	box(player, Vector3(0.66, 0.86, 0.42), Vector3(0, 1.08, 0), parka)
	box(player, Vector3(0.68, 0.12, 0.44), Vector3(0, 1.28, 0), stripe)
	box(player, Vector3(0.5, 0.7, 0.26), Vector3(0, 1.12, -0.34), mat(Color(0.28, 0.24, 0.2)))
	sph(player, 0.24, Vector3(0, 1.78, 0), parka, 8)
	box(player, Vector3(0.36, 0.13, 0.1), Vector3(0, 1.8, 0.2), make_mat(Color(0.5, 1.0, 0.95), 2.0, true))
	box(player, Vector3(0.12, 0.09, 0.09), Vector3(0, 2.0, 0.2), make_mat(Color(1.0, 0.95, 0.8), 3.0, true))
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.17, 0.78, 0)
		player.add_child(leg)
		box(leg, Vector3(0.26, 0.78, 0.3), Vector3(0, -0.39, 0), dark)
		pl["leg_l" if side < 0.0 else "leg_r"] = leg
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.44, 1.42, 0.0)
		player.add_child(arm)
		box(arm, Vector3(0.18, 0.66, 0.2), Vector3(0, -0.3, 0), parka)
		pl["arm_l" if side < 0.0 else "arm_r"] = arm
	var arm_r: Node3D = pl["arm_r"]
	var drill := Node3D.new()
	drill.position = Vector3(0, -0.62, 0.1)
	arm_r.add_child(drill)
	cyl(drill, 0.07, 0.07, 0.8, Vector3(0, 0, 0.4), mat(Color(0.5, 0.52, 0.58)), 6, Vector3(PI / 2.0, 0, 0))
	var tip := make_mat(Color(1.0, 0.5, 0.1), 3.0, true)
	pl["tip"] = tip
	sph(drill, 0.11, Vector3(0, 0, 0.85), tip, 6)
	pl["drill_light"] = omni(drill, Color(1.0, 0.55, 0.2), 0.0, 6.0, Vector3(0, 0, 0.9))
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.95, 0.82)
	lamp.light_energy = 3.0
	lamp.spot_range = 22.0
	lamp.spot_angle = 34.0
	lamp.position = Vector3(0, 2.0, 0.25)
	lamp.rotation = Vector3(-0.2, PI, 0)
	player.add_child(lamp)
	pl["lamp"] = lamp
	drill_fx = puff_particles(self, Color(0.85, 0.95, 1.0), 36, 1.2, 0.5, 3.5, Vector3.ZERO)
	drill_fx.emitting = false
	drill_fx.gravity = Vector3(0, -3.0, 0)
	drill_fx.spread = 70.0


func _build_cores() -> void:
	for c in sim.cores:
		var root := Node3D.new()
		root.position = c.pos
		add_child(root)
		var sc := 1.0 if c.kind == "small" else (1.35 if c.kind == "medium" else 1.65)
		var col := Color(0.55, 0.92, 1.0)
		if c.kind == "medium":
			col = Color(0.38, 0.68, 1.0)
		elif c.kind == "volatile":
			col = Color(0.86, 0.55, 1.0)
		var cm := make_mat(col, 1.6, false, 0.82)
		var crystals := Node3D.new()
		root.add_child(crystals)
		var rng := RandomNumberGenerator.new()
		rng.seed = c.id * 77 + 5
		for i in range(5):
			var a := TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
			var rr := 0.0 if i == 0 else 0.4 * sc
			var h := (0.9 if i == 0 else rng.randf_range(0.4, 0.8)) * sc
			var mesh := crystal_mesh(6, 0.17 * sc, h, 0.35 * sc, 0.7)
			add_mi(crystals, mesh, cm, Vector3(cos(a) * rr, -0.3, sin(a) * rr), Vector3(rng.randf_range(-0.3, 0.3), a, rng.randf_range(-0.3, 0.3)))
		var mound := sph(root, 0.7 * sc, Vector3(0, -0.2, 0), mat(Color(0.82, 0.88, 0.96)), 7)
		mound.scale = Vector3(1.0, 0.35, 1.0)
		var gl := glow(root, Color(col.r, col.g, col.b, 0.35), 3.2 * sc, Vector3(0, 0.8, 0))
		var lt := omni(root, col, 0.7, 7.5 * sc, Vector3(0, 1.0, 0))
		var beam_m := make_mat(col, 2.0, true, 0.0, true)
		var beam := cyl(root, 0.05, 0.12, 16.0, Vector3(0, 8.0, 0), beam_m, 6)
		beam.visible = false
		core_nodes[c.id] = {"root": root, "mound": mound, "glow": gl, "light": lt, "beam": beam, "beam_m": beam_m, "col": col, "sc": sc}


func _build_weather() -> void:
	follower = Node3D.new()
	add_child(follower)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.13, 0.13)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.92, 0.96, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = soft_tex
	qm.material = m
	snow = CPUParticles3D.new()
	snow.amount = 900
	snow.lifetime = 3.6
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(24.0, 6.0, 24.0)
	snow.direction = Vector3(-0.4, -1.0, 0.1)
	snow.spread = 6.0
	snow.initial_velocity_min = 4.0
	snow.initial_velocity_max = 6.5
	snow.gravity = Vector3.ZERO
	snow.mesh = qm
	snow.position = Vector3(0, 4.0, 0)
	follower.add_child(snow)
	storm_snow = CPUParticles3D.new()
	storm_snow.amount = 1400
	storm_snow.lifetime = 2.2
	storm_snow.local_coords = false
	storm_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	storm_snow.emission_box_extents = Vector3(26.0, 6.0, 26.0)
	storm_snow.direction = Vector3(-1.0, -0.12, 0.25)
	storm_snow.spread = 8.0
	storm_snow.initial_velocity_min = 14.0
	storm_snow.initial_velocity_max = 22.0
	storm_snow.gravity = Vector3.ZERO
	storm_snow.mesh = qm
	storm_snow.position = Vector3(8, 3.0, 0)
	storm_snow.emitting = false
	follower.add_child(storm_snow)


# =================================================================== events
func handle(e: Dictionary) -> void:
	match String(e["t"]):
		"thump":
			var tm := TorusMesh.new()
			tm.inner_radius = 0.97
			tm.outer_radius = 1.0
			tm.rings = 56
			tm.ring_segments = 4
			var m := make_mat(Color(0.5, 0.95, 1.0), 2.0, true, 0.7, true)
			var ring := MeshInstance3D.new()
			ring.mesh = tm
			ring.material_override = m
			var p: Vector3 = e["pos"]
			ring.position = Vector3(p.x, p.y + 0.35, p.z)
			add_child(ring)
			ring_nodes.append({"node": ring, "mat": m, "t": 0.0, "rad": float(e["rad"])})
		"flare":
			_add_flare(e["pos"])
		"core_out":
			pass


func _add_flare(p: Vector3) -> void:
	var n := Node3D.new()
	n.position = p
	add_child(n)
	cyl(n, 0.04, 0.04, 0.5, Vector3(0, 0.25, 0), mat(Color(0.8, 0.1, 0.08)), 5)
	var core := sph(n, 0.16, Vector3(0, 0.7, 0), make_mat(Color(1.0, 0.85, 0.6), 4.0, true), 6)
	var gl := glow(n, Color(1.0, 0.55, 0.25, 0.9), 7.0, Vector3(0, 0.9, 0))
	var lt := omni(n, Color(1.0, 0.62, 0.3), 5.0, 26.0, Vector3(0, 1.4, 0))
	var sparks := puff_particles(n, Color(1.0, 0.7, 0.35), 24, 1.1, 0.35, 2.6, Vector3(0, 0.9, 0))
	flare_nodes.append({"node": n, "light": lt, "glow": gl, "core": core, "sparks": sparks, "pos": p})


# =================================================================== per-frame
func update(dt: float) -> void:
	if sim == null:
		return
	time += dt
	_upd_player(dt)
	_upd_rig(dt)
	_upd_cores(dt)
	_upd_echoes(dt)
	_upd_footprints()
	_upd_flares()
	_upd_mimic()
	_upd_relay(dt)
	_upd_rings(dt)
	_upd_weather(dt)
	_upd_camera(dt)


func _upd_player(dt: float) -> void:
	player.position = sim.pos
	player.rotation.y = sim.facing
	var spd: float = Vector2(sim.vel.x, sim.vel.z).length()
	walk_t += dt * (spd * 2.2 + 0.0)
	var sw := sin(walk_t) * 0.75 * clampf(spd / 3.5, 0.0, 1.0)
	(pl["leg_l"] as Node3D).rotation.x = sw
	(pl["leg_r"] as Node3D).rotation.x = -sw
	var drilling: bool = sim.drilling
	(pl["arm_l"] as Node3D).rotation.x = -sw * 0.8
	var arm_r: Node3D = pl["arm_r"]
	arm_r.rotation.x = lerpf(arm_r.rotation.x, -1.3 if drilling else sw * 0.8, minf(1.0, 12.0 * dt))
	var tip: StandardMaterial3D = pl["tip"]
	tip.emission_energy_multiplier = 7.0 + sin(time * 40.0) * 3.0 if drilling else 1.0
	(pl["drill_light"] as OmniLight3D).light_energy = 2.5 + sin(time * 33.0) if drilling else 0.0
	player.position.y += absf(sin(walk_t)) * 0.05 * clampf(spd / 3.5, 0.0, 1.0)
	if sim.stagger_t > 0.0:
		player.rotation.z = sin(time * 30.0) * 0.12
	else:
		player.rotation.z = 0.0
	drill_fx.emitting = drilling
	if drilling:
		var c = sim.core_by_id(sim.drill_id)
		if c != null:
			drill_fx.position = c.pos + Vector3(0, 0.6, 0)
	(pl["lamp"] as SpotLight3D).light_energy = 3.0 if sim.storm < 0.5 else 3.8


func _upd_rig(dt: float) -> void:
	var eh: float = sim.eff_heat()
	var hk := clampf(eh / 100.0, 0.0, 1.0)
	var frozen: bool = sim.engine_frozen > 0.0
	var hatch: StandardMaterial3D = rig_parts["hatch"]
	var flick := 1.0 + sin(time * 17.0) * 0.12 + sin(time * 41.0) * 0.08
	hatch.emission_energy_multiplier = (0.3 + 3.0 * hk) * flick
	hatch.albedo_color = Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.95, 0.7), 0.5 if sim.thaw_job != null else 0.0)
	var light: OmniLight3D = rig_parts["light"]
	light.light_energy = (0.3 + 3.2 * hk) * flick
	light.light_color = Color(1.0, 0.55, 0.2) if not frozen else Color(0.5, 0.8, 1.0)
	var cab: OmniLight3D = rig_parts["cab_light"]
	cab.light_energy = 0.15 + 0.7 * hk if not frozen else 0.05
	var win: StandardMaterial3D = rig_parts["win"]
	win.emission_energy_multiplier = (0.25 + 1.2 * hk) if not frozen else 0.02
	(rig_parts["shroud"] as MeshInstance3D).visible = sim.shroud
	(rig_parts["frost"] as Node3D).visible = frozen
	var steam: Puffs = rig_parts["steam"]
	steam.emitting = eh > 8.0 and not frozen
	steam.scale_amount_max = 2.0 + 2.4 * hk
	var hs: Puffs = rig_parts["hatch_steam"]
	hs.emitting = sim.thaw_job != null
	# dashboard lamps: fuel (green to red), heat (amber), resonance (cyan to red)
	var fuel_k := clampf(sim.fuel / 120.0, 0.0, 1.0)
	var d0: StandardMaterial3D = rig_parts["dash0"]
	d0.albedo_color = Color(1.0, 0.15, 0.1).lerp(Color(0.25, 1.0, 0.45), fuel_k)
	d0.emission = d0.albedo_color
	d0.emission_energy_multiplier = 0.4 + 2.2 * fuel_k if sim.fuel > 1.0 else 0.2 + 1.5 * absf(sin(time * 6.0))
	var d1: StandardMaterial3D = rig_parts["dash1"]
	d1.albedo_color = Color(1.0, 0.65, 0.2)
	d1.emission = d1.albedo_color
	d1.emission_energy_multiplier = 0.15 + 2.6 * hk
	var rk: float = clampf(sim.res / 100.0, 0.0, 1.0)
	var d2: StandardMaterial3D = rig_parts["dash2"]
	d2.albedo_color = Color(0.4, 0.95, 1.0).lerp(Color(1.0, 0.15, 0.3), clampf(rk * 1.4 - 0.2, 0.0, 1.0))
	d2.emission = d2.albedo_color
	d2.emission_energy_multiplier = 0.4 + 2.4 * rk + (1.0 + sin(time * 14.0)) * 0.8 * rk
	var wr: MeshInstance3D = rig_parts["warm_ring"]
	var zr: float = sim.warm_radius()
	wr.scale = Vector3(zr, 6.0, zr)
	var wm: StandardMaterial3D = wr.material_override
	wm.albedo_color.a = 0.0 if (sim.rig_dist() > zr + 30.0 and not sim.near_rig()) else 0.18 * (0.4 + hk)


func _upd_cores(dt: float) -> void:
	for c in sim.cores:
		var nd: Dictionary = core_nodes[c.id]
		var root: Node3D = nd["root"]
		var gl: MeshInstance3D = nd["glow"]
		var lt: OmniLight3D = nd["light"]
		var beam: MeshInstance3D = nd["beam"]
		var col: Color = nd["col"]
		(nd["mound"] as MeshInstance3D).visible = c.state == "buried"
		var near: float = Vector2(c.pos.x - sim.pos.x, c.pos.z - sim.pos.z).length()
		match c.state:
			"buried":
				root.visible = true
				root.position = c.pos
				root.rotation = Vector3.ZERO
				var rv: float = clampf(c.reveal_t / 3.0, 0.0, 1.0)
				var pulse := 0.5 + 0.5 * sin(time * 3.0 + float(c.id))
				var base := 0.22 + 0.25 * clampf(1.0 - near / 22.0, 0.0, 1.0)
				(gl.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, base + rv * (0.45 + 0.25 * pulse))
				lt.light_energy = 0.5 + rv * 2.4
				beam.visible = c.reveal_t > 0.0
				if beam.visible:
					var bm: StandardMaterial3D = nd["beam_m"]
					bm.albedo_color = Color(col.r, col.g, col.b, clampf(c.reveal_t / 4.0, 0.0, 1.0) * 0.38 * (0.7 + 0.3 * pulse))
				if sim.drilling and sim.drill_id == c.id:
					root.position = c.pos + Vector3(sin(time * 55.0) * 0.04, 0, cos(time * 47.0) * 0.04)
					lt.light_energy += 1.8
			"carried":
				root.visible = true
				beam.visible = false
				var back := Vector3(sin(sim.facing), 0.0, cos(sim.facing)) * -0.42
				root.position = sim.pos + Vector3(0, 1.1, 0) + back
				root.rotation = Vector3(0.2, sim.facing, 0.12)
				(gl.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.45)
				lt.light_energy = 1.0
			_:
				root.visible = false
				beam.visible = false


func _upd_echoes(dt: float) -> void:
	var seen := {}
	for e in sim.echoes:
		seen[e.id] = true
		if not echo_nodes.has(e.id):
			echo_nodes[e.id] = _make_echo(e)
		var nd: Dictionary = echo_nodes[e.id]
		var root: Node3D = nd["root"]
		root.position = e.pos
		root.rotation.y = atan2(e.dir.x, e.dir.z)
		var m: StandardMaterial3D = nd["mat"]
		var lt: OmniLight3D = nd["light"]
		if e.kind == "static":
			var stun: bool = e.state == "stunned"
			var jit := sin(time * 61.0 + float(e.id)) * 0.5 + sin(time * 23.0 + float(e.id) * 3.0) * 0.5
			var a := 0.68 + 0.14 * jit
			if stun:
				a = 0.2 + 0.6 * absf(sin(time * 28.0))
			m.albedo_color = Color(0.7, 0.97, 1.0, a) if not stun else Color(1.0, 1.0, 1.0, a)
			root.scale = Vector3(1.0, 1.0 + 0.06 * jit, 1.0) * (0.85 if stun else 1.0)
			root.position.y += 0.05 + 0.08 * sin(time * 2.0 + float(e.id))
			lt.light_energy = 0.9 if not stun else 2.0
			var slices: Array = nd["slices"]
			for i in range(slices.size()):
				var sl: MeshInstance3D = slices[i]
				sl.position.x = sin(time * (31.0 + float(i) * 9.0) + float(e.id) * 5.0 + float(i)) * 0.32
				sl.visible = int(time * 11.0 + float(i) * 3.0) % 3 != 0
		else:
			var fade := 1.0
			if e.state == "fade":
				fade = clampf(e.fade_t / 2.0, 0.0, 1.0)
			root.scale = Vector3.ONE * (0.9 + 0.1 * fade)
			lt.light_energy = 1.8 * fade
			m.albedo_color = Color(0.03, 0.06, 0.1, 0.55 + 0.4 * fade)
			(nd["eye_mat"] as StandardMaterial3D).emission_energy_multiplier = 5.0 * fade
			root.position.y += absf(sin(time * 1.6)) * 0.08
	for id in echo_nodes.keys():
		if not seen.has(id):
			(echo_nodes[id]["root"] as Node3D).queue_free()
			echo_nodes.erase(id)


func _make_echo(e) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	if e.kind == "static":
		var m := make_mat(Color(0.7, 0.97, 1.0), 2.2, true, 0.5, true)
		var robe := add_mi(root, crystal_mesh(6, 0.6, 1.5, 0.5, 0.5), m, Vector3(0, 0.0, 0))
		sph(root, 0.27, Vector3(0, 2.0, 0), m, 8)
		for side in [-1.0, 1.0]:
			box(root, Vector3(0.12, 0.95, 0.12), Vector3(side * 0.5, 1.45, 0.25), m, Vector3(-0.5, 0, side * 0.25))
		var radio := make_mat(Color(1.0, 0.6, 0.3), 3.0, true)
		box(root, Vector3(0.18, 0.3, 0.1), Vector3(0.55, 1.1, 0.7), radio)
		box(root, Vector3(0.1, 0.07, 0.05), Vector3(-0.1, 2.02, 0.24), make_mat(Color(0.02, 0.03, 0.05), 0.0, true))
		box(root, Vector3(0.1, 0.07, 0.05), Vector3(0.1, 2.02, 0.24), make_mat(Color(0.02, 0.03, 0.05), 0.0, true))
		var slices: Array = []
		for i in range(3):
			slices.append(box(root, Vector3(1.0, 0.05, 0.5), Vector3(0, 0.6 + 0.6 * float(i), 0), m))
		var lt := omni(root, Color(0.5, 0.9, 1.0), 0.9, 7.0, Vector3(0, 1.4, 0.3))
		return {"root": root, "mat": m, "light": lt, "slices": slices}
	var dm := make_mat(Color(0.03, 0.06, 0.1), 0.0, false, 0.9, true)
	add_mi(root, crystal_mesh(8, 0.55, 2.4, 0.9, 0.45), dm, Vector3(0, 0, 0))
	sph(root, 0.3, Vector3(0, 3.35, 0), dm, 8)
	for side in [-1.0, 1.0]:
		box(root, Vector3(0.1, 1.9, 0.1), Vector3(side * 0.62, 1.7, 0.2), dm, Vector3(-0.15, 0, side * 0.12))
		box(root, Vector3(0.07, 0.07, 0.07), Vector3(side * 0.11, 3.38, 0.27), make_mat(Color(0.5, 0.95, 1.0), 6.0, true))
	var eye := make_mat(Color(0.55, 0.95, 1.0), 5.0, true)
	box(root, Vector3(0.34, 0.06, 0.05), Vector3(0, 3.38, 0.28), eye)
	var aura := make_mat(Color(0.5, 0.85, 1.0), 1.0, true, 0.16, true)
	var disc := cyl(root, 2.6, 2.6, 0.04, Vector3(0, 0.08, 0), aura, 18)
	disc.scale = Vector3(1, 1, 1)
	var lt2 := omni(root, Color(0.5, 0.85, 1.0), 1.8, 11.0, Vector3(0, 1.6, 0))
	puff_particles(root, Color(0.75, 0.92, 1.0), 26, 2.2, 1.4, 0.8, Vector3(0, 0.2, 0))
	return {"root": root, "mat": dm, "light": lt2, "eye_mat": eye, "slices": []}


func _upd_footprints() -> void:
	var want: int = sim.footprints.size()
	while fp_nodes.size() < want:
		var qm := QuadMesh.new()
		qm.size = Vector2(0.55, 1.05)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = make_mat(Color(0.5, 0.95, 1.0), 2.0, true, 0.7, true)
		mi.rotation.x = -PI / 2.0
		add_child(mi)
		fp_nodes.append(mi)
	for i in range(fp_nodes.size()):
		var n: MeshInstance3D = fp_nodes[i]
		if i < want:
			var f: Dictionary = sim.footprints[i]
			var p: Vector3 = f["pos"]
			var age: float = f["age"]
			n.visible = true
			n.position = Vector3(p.x + (0.35 if i % 2 == 0 else -0.35), p.y + 0.09, p.z)
			var mm: StandardMaterial3D = n.material_override
			mm.albedo_color.a = clampf((18.0 - age) / 8.0, 0.0, 0.8) * (0.7 + 0.3 * sin(time * 6.0 + float(i)))
		else:
			n.visible = false


func _upd_flares() -> void:
	var i := flare_nodes.size() - 1
	while i >= 0:
		var fn: Dictionary = flare_nodes[i]
		var node: Node3D = fn["node"]
		var live := false
		var life := 0.0
		for f in sim.flare_list:
			if (f["pos"] as Vector3).is_equal_approx(fn["pos"]):
				live = true
				life = float(f["t"])
		if not live:
			node.queue_free()
			flare_nodes.remove_at(i)
		else:
			var k := clampf((R.FLARE_TTL - life) / 3.0, 0.0, 1.0) * clampf(life / 0.3, 0.2, 1.0)
			var fl := 1.0 + sin(time * 40.0 + life) * 0.15
			(fn["light"] as OmniLight3D).light_energy = 5.5 * k * fl
			((fn["glow"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.55, 0.25, 0.9 * k)
			(fn["core"] as MeshInstance3D).visible = k > 0.1
		i -= 1


func _upd_mimic() -> void:
	var on: bool = sim.mimic["on"]
	if on and mimic_node == null:
		mimic_node = Node3D.new()
		add_child(mimic_node)
		sph(mimic_node, 0.17, Vector3(0, 0.9, 0), make_mat(Color(1.0, 0.8, 0.5), 4.0, true), 6)
		mimic_node.set_meta("glow", glow(mimic_node, Color(1.0, 0.5, 0.15, 0.9), 6.5, Vector3(0, 1.0, 0)))
		mimic_node.set_meta("light", omni(mimic_node, Color(1.0, 0.55, 0.18), 4.0, 24.0, Vector3(0, 1.6, 0)))
		cyl(mimic_node, 0.04, 0.04, 0.6, Vector3(0, 0.3, 0), mat(Color(0.8, 0.1, 0.08)), 5)
	if on and mimic_node != null:
		mimic_node.position = sim.mimic["pos"]
		var f := 0.75 + 0.25 * sin(time * 9.0) + 0.1 * sin(time * 37.0)
		(mimic_node.get_meta("light") as OmniLight3D).light_energy = 4.0 * f
		((mimic_node.get_meta("glow") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.5, 0.15, 0.85 * f)
	elif not on and mimic_node != null:
		mimic_node.queue_free()
		mimic_node = null


func _upd_relay(dt: float) -> void:
	var b: StandardMaterial3D = relay_parts["beacon"]
	var on: bool = sim.relay_on
	if on:
		b.albedo_color = Color(0.4, 1.0, 0.8)
		b.emission = Color(0.4, 1.0, 0.8)
		b.emission_energy_multiplier = 4.0
		(relay_parts["column"] as MeshInstance3D).visible = true
		var cm: StandardMaterial3D = relay_parts["col_mat"]
		cm.albedo_color = Color(0.55, 1.0, 0.95, 0.18 + 0.06 * sin(time * 3.0))
		(relay_parts["light"] as OmniLight3D).light_energy = 3.0 + sin(time * 5.0)
	else:
		var blink := 0.2 + 3.0 * maxf(0.0, sin(time * 3.2))
		b.emission_energy_multiplier = blink
		(relay_parts["column"] as MeshInstance3D).visible = false
		(relay_parts["light"] as OmniLight3D).light_energy = 0.5 + 0.4 * sin(time * 2.0)


func _upd_rings(dt: float) -> void:
	var i := ring_nodes.size() - 1
	while i >= 0:
		var r: Dictionary = ring_nodes[i]
		r["t"] = float(r["t"]) + dt
		var k: float = float(r["t"]) / 1.4
		if k >= 1.0:
			(r["node"] as Node3D).queue_free()
			ring_nodes.remove_at(i)
		else:
			var rad: float = float(r["rad"]) * (1.0 - pow(1.0 - k, 2.0))
			(r["node"] as Node3D).scale = Vector3(rad, 8.0, rad)
			((r["mat"]) as StandardMaterial3D).albedo_color.a = 0.7 * (1.0 - k)
		i -= 1


func _upd_weather(dt: float) -> void:
	var st: float = sim.storm
	var rk: float = clampf(sim.res / 100.0, 0.0, 1.0)
	env.fog_density = lerpf(0.02, 0.055, st) * (1.0 + 0.45 * rk)
	env.fog_light_color = Color(0.05, 0.09, 0.17).lerp(Color(0.40, 0.48, 0.58), st).lerp(Color(0.16, 0.22, 0.38), rk * 0.35)
	env.ambient_light_energy = lerpf(0.40, 0.75, st)
	sun.light_energy = lerpf(0.62, 0.3, st)
	storm_snow.emitting = st > 0.15
	follower.position = (cam.global_position if cam != null else sim.pos) + Vector3(0, 0, 0)


func _upd_camera(dt: float) -> void:
	if free_cam:
		cam.global_transform = free_xform
		cam.fov = free_fov
		return
	cam.fov = 62.0
	if menu_mode:
		menu_t += dt
		var a := menu_t * 0.07 + 2.2
		var rp: Vector3 = sim.world.rig_pos
		var from := rp + Vector3(cos(a) * 15.0, 4.6 + sin(menu_t * 0.2) * 0.6, sin(a) * 15.0)
		cam.global_position = from
		cam.look_at(rp + Vector3(0, 2.6, 0), Vector3.UP)
		return
	var tgt: Vector3 = sim.pos + Vector3(0, 1.5, 0)
	var dir := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	var want := tgt + dir * cam_dist
	want.y = maxf(want.y, sim.world.height(want.x, want.z) + 1.2)
	cam_pos = cam_pos.lerp(want, 1.0 - exp(-10.0 * dt)) if dt > 0.0 else want
	var sh: float = sim.shake
	var off := Vector3(sin(time * 71.0), sin(time * 59.0), sin(time * 83.0)) * sh * 0.22
	cam.global_position = cam_pos + off
	cam.look_at(tgt + Vector3(0, 0.2, 0), Vector3.UP)


## Free-camera helper for the film director.
func look(from: Vector3, at: Vector3, fov: float = 62.0) -> void:
	free_cam = true
	free_xform = Transform3D(Basis.looking_at((at - from).normalized(), Vector3.UP), from)
	free_fov = fov
