class_name WorldView
extends Node3D
## Builds a sector's 3D scene from its ASCII map and animates it from Sim state.
## Every mesh and texture is generated here; the project has no model or image assets.

const C := Rules.CELL
const WORLD_SHADER := preload("res://shaders/world.gdshader")
const REVEAL_SHADER := preload("res://shaders/reveal.gdshader")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const FOG_SHADER := preload("res://shaders/fog.gdshader")

const GREEN := Color(0.3, 1.0, 0.55)
const AMBER := Color(1.0, 0.62, 0.2)
const CYAN := Color(0.3, 0.9, 1.0)
const RED := Color(1.0, 0.2, 0.12)

var sim: Sim
var outdoor := false
var env: Environment
var clock := 0.0
var rng := RandomNumberGenerator.new()
var mats := {}
var textures := {}
var item_nodes: Array = []
var static_nodes: Array = []
var repeater_nodes: Array = []
var door_nodes: Array = []
var decoy_nodes: Array = []
var lights: Array = []
var fog_cells: Array = []
var fog_mat: ShaderMaterial
var surge_water: MeshInstance3D
var junction_nodes: Array = []
var tx_leds: Array = []
var fuse_leds: Array = []
var hint_label: Label3D
var breaker_nodes: Array = []
var spire_beacon: OmniLight3D
var spire_lamp: MeshInstance3D
var console_leds: Array = []
var lightning: DirectionalLight3D
var lightning_t := 4.0
var rain: CPUParticles3D
var thunder_pending := false
var force_reveal := -1.0       # film mode: show every anomaly at this strength

func build(s: Sim) -> void:
	sim = s
	outdoor = bool(s.lvl.outdoor)
	rng.seed = int(s.lvl.id) * 977
	_make_materials()
	_make_environment()
	_build_geometry()
	_build_lights()
	_build_props()
	_build_objects()
	_build_actors()
	_build_fog()
	if outdoor:
		_build_rooftop()

# ------------------------------------------------------------------ materials
func _tex(kind: String) -> ImageTexture:
	if textures.has(kind):
		return textures[kind]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind)
	var fn := FastNoiseLite.new()
	fn.seed = hash(kind) % 1000
	fn.frequency = 0.07
	for y in n:
		for x in n:
			var v := 0.5 + fn.get_noise_2d(x, y) * 0.55 + r.randf_range(-0.09, 0.09)
			var c := Color(v, v, v)
			match kind:
				"concrete":
					c = Color(v * 0.62, v * 0.66, v * 0.6)
					if y > 46:
						c = c.lerp(Color(0.13, 0.19, 0.12), (y - 46) / 22.0)
					if x % 32 == 0 or y % 32 == 0:
						c = c.darkened(0.35)
				"tile":
					c = Color(v * 0.5, v * 0.55, v * 0.48)
					if x % 16 == 0 or y % 16 == 0:
						c = c.darkened(0.5)
					elif (x / 16 + y / 16) % 2 == 0:
						c = c.darkened(0.22)
				"ceiling":
					c = Color(v * 0.34, v * 0.35, v * 0.32)
					if x % 32 < 2 or y % 32 < 2:
						c = c.darkened(0.55)
				"metal":
					c = Color(v * 0.5, v * 0.52, v * 0.5)
					if r.randf() < 0.04:
						c = Color(0.38, 0.18, 0.07)
					if y % 21 == 0:
						c = c.darkened(0.3)
				"rust":
					c = Color(v * 0.62, v * 0.32, v * 0.16)
				"gravel":
					var g := r.randf_range(0.16, 0.5)
					c = Color(g, g * 1.02, g * 1.06)
				"wood":
					var grain := 0.5 + 0.5 * sin(y * 0.55 + fn.get_noise_2d(x, y) * 7.0)
					c = Color(0.34, 0.19, 0.09) * (0.6 + 0.6 * grain)
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	textures[kind] = t
	return t

func _surf(kind: String, tint := Color.WHITE, glow := 0.0, uv_scale := 0.4) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kind, tint, glow, uv_scale]
	if mats.has(key):
		return mats[key]
	var m := ShaderMaterial.new()
	m.shader = WORLD_SHADER
	m.set_shader_parameter("tex", _tex(kind))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("uv_scale", uv_scale)
	mats[key] = m
	return m

func _emit_mat(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.6)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _holo(col: Color, jitter := 0.006) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = REVEAL_SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("jitter", jitter)
	return m

func _make_materials() -> void:
	mats.clear()

func _make_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.018, 0.02) if outdoor else Color(0.004, 0.006, 0.005)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.4, 0.42) if outdoor else Color(0.3, 0.36, 0.3)
	env.ambient_light_energy = 1.7 if outdoor else 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.055, 0.06) if outdoor else Color(0.012, 0.022, 0.016)
	env.fog_density = 0.013 if outdoor else 0.03
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.4
	we.environment = env
	add_child(we)

# ------------------------------------------------------------------ geometry
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, cols: Array) -> void:
	# a-b-c-d counter-clockwise seen from the side n points to; split 2x2 for vertex snapping.
	for i in 2:
		for j in 2:
			var u0 := i * 0.5; var u1 := u0 + 0.5
			var v0 := j * 0.5; var v1 := v0 + 0.5
			var pts := [_bil(a, b, c, d, u0, v0), _bil(a, b, c, d, u1, v0), _bil(a, b, c, d, u1, v1), _bil(a, b, c, d, u0, v1)]
			var cc := [_bilc(cols, u0, v0), _bilc(cols, u1, v0), _bilc(cols, u1, v1), _bilc(cols, u0, v1)]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_normal(n)
				st.set_color(cc[k])
				st.add_vertex(pts[k])

func _bil(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float, v: float) -> Vector3:
	return a.lerp(b, u).lerp(d.lerp(c, u), v)

func _bilc(cols: Array, u: float, v: float) -> Color:
	return (cols[0] as Color).lerp(cols[1], u).lerp((cols[3] as Color).lerp(cols[2], u), v)

func _wall_height(c: Vector2i) -> float:
	if not outdoor:
		return Rules.WALL_H
	if c.x <= 0 or c.y <= 0 or c.x >= sim.W - 1 or c.y >= sim.H - 1:
		return 1.15
	return 2.5

func _build_geometry() -> void:
	var chunk := 3
	for cy in range(0, sim.H, chunk):
		for cx in range(0, sim.W, chunk):
			var floor_st := SurfaceTool.new(); floor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var wall_st := SurfaceTool.new(); wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var ceil_st := SurfaceTool.new(); ceil_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var nf := 0; var nw := 0
			for y in range(cy, mini(cy + chunk, sim.H)):
				for x in range(cx, mini(cx + chunk, sim.W)):
					var cell := Vector2i(x, y)
					var ch := sim.tile(cell)
					var x0 := x * C; var x1 := x0 + C; var z0 := y * C; var z1 := z0 + C
					if ch == "#":
						if outdoor:
							var hh := _wall_height(cell)
							var w := Color(0.55, 0.58, 0.6)
							_quad(floor_st, Vector3(x0, hh, z0), Vector3(x1, hh, z0), Vector3(x1, hh, z1), Vector3(x0, hh, z1), Vector3.UP, [w, w, w, w])
							nf += 1
						continue
					var f := Color(0.85, 0.85, 0.85)
					var cols: Array = []
					for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var occ := 0
						for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
							if sim.tile(cell + corner + o) == "#":
								occ += 1
						cols.append(f.darkened(0.22 * occ))
					var fy := -0.12 if ch == "~" else 0.0
					_quad(floor_st, Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1), Vector3.UP, cols)
					nf += 1
					if not outdoor:
						var cc: Array = [cols[0].darkened(0.3), cols[3].darkened(0.3), cols[2].darkened(0.3), cols[1].darkened(0.3)]
						_quad(ceil_st, Vector3(x0, Rules.WALL_H, z0), Vector3(x0, Rules.WALL_H, z1), Vector3(x1, Rules.WALL_H, z1), Vector3(x1, Rules.WALL_H, z0), Vector3.DOWN, cc)
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if sim.tile(cell + d) != "#":
							continue
						var h := _wall_height(cell + d)
						var lo := Color(0.42, 0.48, 0.4)
						var hi := Color(0.9, 0.9, 0.88)
						var wc := [lo, lo, hi, hi]
						var b0 := -0.12
						match d:
							Vector2i(1, 0):
								_quad(wall_st, Vector3(x1, b0, z0), Vector3(x1, b0, z1), Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3.LEFT, wc)
							Vector2i(-1, 0):
								_quad(wall_st, Vector3(x0, b0, z1), Vector3(x0, b0, z0), Vector3(x0, h, z0), Vector3(x0, h, z1), Vector3.RIGHT, wc)
							Vector2i(0, 1):
								_quad(wall_st, Vector3(x1, b0, z1), Vector3(x0, b0, z1), Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3.FORWARD, wc)
							Vector2i(0, -1):
								_quad(wall_st, Vector3(x0, b0, z0), Vector3(x1, b0, z0), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3.BACK, wc)
						nw += 1
					if ch == "~":
						var wp := MeshInstance3D.new()
						var pm := PlaneMesh.new()
						pm.size = Vector2(C, C)
						pm.subdivide_width = 3; pm.subdivide_depth = 3
						wp.mesh = pm
						wp.position = Vector3(x0 + C * 0.5, 0.33, z0 + C * 0.5)
						var wm := ShaderMaterial.new()
						wm.shader = WATER_SHADER
						if outdoor:
							wm.set_shader_parameter("glint_color", Color(0.45, 0.8, 0.75))
						wp.material_override = wm
						add_child(wp)
						for j in sim.junctions:
							if sim.cell_center(cell).distance_to(j.pos) < j.radius:
								junction_nodes.append({"mat": wm, "j": j})
			if nf > 0:
				_add_surface(floor_st, _surf("gravel" if outdoor else "tile", Color.WHITE, 0.0, 0.33))
			if nw > 0:
				_add_surface(wall_st, _surf("concrete", Color.WHITE, 0.0, 0.33))
			if nf > 0 and not outdoor:
				_add_surface(ceil_st, _surf("ceiling", Color.WHITE, 0.0, 0.33))
	if not outdoor:
		surge_water = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(sim.W * C, sim.H * C)
		pm.subdivide_width = 40; pm.subdivide_depth = 40
		surge_water.mesh = pm
		var wm := ShaderMaterial.new()
		wm.shader = WATER_SHADER
		wm.set_shader_parameter("opacity", 0.7)
		surge_water.material_override = wm
		surge_water.position = Vector3(sim.W * C * 0.5, -0.3, sim.H * C * 0.5)
		surge_water.visible = false
		add_child(surge_water)

func _add_surface(st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

# ------------------------------------------------------------------ helpers
func box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func cyl(parent: Node3D, radius: float, height: float, at: Vector3, mat: Material, rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius; m.bottom_radius = radius; m.height = height
	m.radial_segments = sides; m.rings = 1
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func omni(at: Vector3, col: Color, energy: float, rng_m: float, flicker := 0.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.2
	add_child(l)
	lights.append({"node": l, "base": energy, "flicker": flicker, "seed": rng.randf() * 100.0})
	return l

## A Node3D pushed against a wall of `cell` (if it has one), with local +Z facing into the room.
func mount(cell: Vector2i, inset := 1.22) -> Node3D:
	var n := Node3D.new()
	var centre := sim.cell_center(cell)
	n.position = Vector3(centre.x, 0, centre.y)
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		if sim.tile(cell + d) == "#":
			n.position += Vector3(d.x, 0, d.y) * inset
			n.rotation.y = atan2(-d.x, -d.y)
			break
	add_child(n)
	return n

func label(parent: Node3D, text: String, at: Vector3, col: Color, size := 64, px := 0.004) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	parent.add_child(l)
	return l

# ------------------------------------------------------------------ lights and props
func _build_lights() -> void:
	if outdoor:
		lightning = DirectionalLight3D.new()
		lightning.rotation = Vector3(-0.9, 0.7, 0)
		lightning.light_color = Color(0.6, 0.75, 0.9)
		lightning.light_energy = 0.55
		add_child(lightning)
		for p in [[4, 4], [16, 4], [4, 14], [16, 14], [10, 16], [10, 2]]:
			var c := sim.cell_center(Vector2i(p[0], p[1]))
			omni(Vector3(c.x, 2.6, c.y), AMBER, 3.6, 15.0, 0.25)
		return
	var taken: Array = []
	for y in sim.H:
		for x in sim.W:
			var cell := Vector2i(x, y)
			if sim.tile(cell) == "#" or sim.tile(cell) == "D":
				continue
			var far := true
			for t in taken:
				if (Vector2(t) - Vector2(cell)).length() < 4.3:
					far = false
					break
			if not far:
				continue
			taken.append(cell)
			var centre := sim.cell_center(cell)
			var col := AMBER if rng.randf() < 0.68 else GREEN
			var fl := 0.75 if rng.randf() < 0.35 else 0.12
			omni(Vector3(centre.x, Rules.WALL_H - 0.55, centre.y), col, 4.3, 11.5, fl)
			var fixture := box(self, Vector3(1.1, 0.07, 0.22), Vector3(centre.x, Rules.WALL_H - 0.06, centre.y), _emit_mat(col, 2.6))
			lights[-1]["fixture"] = fixture.material_override

func _build_props() -> void:
	var reserved := {}
	for it in sim.items:
		reserved[sim.cell_of(it.pos)] = true
	for o in sim.breakers:
		reserved[o.cell] = true
	for o in sim.doors:
		reserved[o.cell] = true
	for o in [sim.transmitter, sim.console, sim.fusebox]:
		if not o.is_empty():
			reserved[o.cell] = true
	reserved[sim.elevator] = true
	if not sim.fusebox.is_empty():
		reserved[sim.cell_of(sim.fusebox.hint_pos)] = true
	for r in sim.repeaters:
		reserved[sim.cell_of(r.pos)] = true
	var metal := _surf("metal", Color.WHITE, 0.0, 0.8)
	var rust := _surf("rust", Color.WHITE, 0.0, 0.8)
	var wood := _surf("wood", Color.WHITE, 0.0, 0.8)
	for y in sim.H:
		for x in sim.W:
			var cell := Vector2i(x, y)
			if sim.tile(cell) == "#" or sim.tile(cell) == "D" or reserved.has(cell):
				continue
			var walls: Array = []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if sim.tile(cell + d) == "#":
					walls.append(d)
			var centre := sim.cell_center(cell)
			if not outdoor and walls.size() == 2 and walls[0] + walls[1] == Vector2i.ZERO and rng.randf() < 0.75:
				var along: bool = walls[0].x != 0
				cyl(self, 0.09, C, Vector3(centre.x + (1.2 if along else 0.0), Rules.WALL_H - 0.3, centre.y + (0.0 if along else 1.2)), rust, Vector3(PI / 2, 0, 0) if along else Vector3(0, 0, PI / 2), 6)
			if walls.is_empty() or rng.randf() > 0.42:
				continue
			var d: Vector2i = walls[rng.randi() % walls.size()]
			var n := Node3D.new()
			n.position = Vector3(centre.x + d.x * 1.2, -0.12 if sim.is_water(cell) else 0.0, centre.y + d.y * 1.2)
			n.rotation.y = atan2(-d.x, -d.y)
			add_child(n)
			var roll := rng.randf()
			if outdoor:
				box(n, Vector3(1.6, 0.95, 0.6), Vector3(0, 0.48, 0), metal)
				cyl(n, 0.22, 0.12, Vector3(0.35, 1.0, 0), _surf("ceiling"), Vector3.ZERO, 8)
			elif int(sim.lvl.id) == 2 and roll < 0.7:
				box(n, Vector3(2.2, 2.6, 0.5), Vector3(0, 1.3, 0), metal)
				for row in 4:
					for col in 5:
						if rng.randf() < 0.75:
							cyl(n, 0.17, 0.07, Vector3(-0.84 + col * 0.42, 0.55 + row * 0.6, 0.3), _surf("ceiling", Color(1.6, 1.3, 0.8), 0.0, 2.0), Vector3(PI / 2, 0, 0), 8)
			elif roll < 0.35:
				box(n, Vector3(1.7, 0.08, 0.75), Vector3(0, 0.78, 0), wood)
				box(n, Vector3(0.08, 0.78, 0.7), Vector3(-0.8, 0.39, 0), wood)
				box(n, Vector3(0.08, 0.78, 0.7), Vector3(0.8, 0.39, 0), wood)
				box(n, Vector3(0.55, 0.42, 0.4), Vector3(0.3, 1.03, -0.05), metal)
				var glow := box(n, Vector3(0.42, 0.3, 0.02), Vector3(0.3, 1.04, 0.16), _emit_mat(GREEN if rng.randf() < 0.6 else AMBER, 1.3))
				glow.name = "screen"
			elif roll < 0.6:
				box(n, Vector3(0.55, 1.45, 0.6), Vector3(-0.5, 0.72, 0), metal)
				box(n, Vector3(0.55, 1.45, 0.6), Vector3(0.1, 0.72, 0), metal)
				box(n, Vector3(0.6, 0.45, 0.55), Vector3(0.75, 0.22, 0), wood, Vector3(0, 0.3, 0))
			elif roll < 0.82:
				box(n, Vector3(0.9, 0.8, 0.8), Vector3(-0.3, 0.4, 0), wood, Vector3(0, 0.2, 0))
				box(n, Vector3(0.7, 0.6, 0.65), Vector3(-0.3, 1.1, 0), wood, Vector3(0, -0.3, 0))
				cyl(n, 0.3, 0.9, Vector3(0.65, 0.45, 0), rust, Vector3.ZERO, 7)
			else:
				box(n, Vector3(1.9, 2.2, 0.55), Vector3(0, 1.1, 0), metal)
				for k in 6:
					box(n, Vector3(0.1, 0.06, 0.03), Vector3(-0.7 + k * 0.28, 1.8, 0.29), _emit_mat([GREEN, AMBER, RED][rng.randi() % 3], 2.2))
				cyl(n, 0.24, 0.05, Vector3(-0.45, 1.25, 0.3), _surf("ceiling", Color(1.8, 1.6, 1.0)), Vector3(PI / 2, 0, 0), 10)
				cyl(n, 0.24, 0.05, Vector3(0.45, 1.25, 0.3), _surf("ceiling", Color(1.8, 1.6, 1.0)), Vector3(PI / 2, 0, 0), 10)

# ------------------------------------------------------------------ interactables
func _build_objects() -> void:
	var metal := _surf("metal", Color.WHITE, 0.0, 0.8)
	var e := mount(sim.elevator, 1.38)
	box(e, Vector3(2.3, 2.7, 0.18), Vector3(0, 1.35, 0), _surf("metal", Color(1.25, 1.1, 0.8), 0.0, 0.6))
	box(e, Vector3(0.04, 2.55, 0.2), Vector3(0, 1.3, 0.01), _surf("ceiling", Color(0.2, 0.2, 0.2)))
	box(e, Vector3(1.9, 0.12, 0.2), Vector3(0, 2.83, 0.02), _emit_mat(AMBER, 3.0))
	label(e, "SAFE BOOTH", Vector3(0, 3.1, 0.12), AMBER, 64, 0.0042)
	var ec := sim.cell_center(sim.elevator)
	omni(Vector3(ec.x, 2.5, ec.y), AMBER, 2.6, 8.0)

	for d in sim.doors:
		var n := Node3D.new()
		n.position = Vector3(d.pos.x, 0, d.pos.y)
		var vertical: bool = sim.tile(d.cell + Vector2i(1, 0)) == "#"
		n.rotation.y = 0.0 if vertical else PI / 2
		add_child(n)
		var slab := Node3D.new()
		n.add_child(slab)
		box(slab, Vector3(C, Rules.WALL_H, 0.3), Vector3(0, Rules.WALL_H * 0.5, 0), _surf("metal", Color(0.8, 0.85, 0.8), 0.0, 0.5))
		var lamp := _emit_mat(RED, 2.6)
		var labs: Array = []
		for side in [1.0, -1.0]:
			box(slab, Vector3(2.2, 0.1, 0.06), Vector3(0, 2.45, 0.18 * side), lamp)
			var l := label(slab, "MAG-LOCK\n%.1f" % d.freq, Vector3(0, 1.75, 0.17 * side), AMBER, 72, 0.0046)
			if side < 0:
				l.rotation.y = PI
			labs.append(l)
		door_nodes.append({"d": d, "slab": slab, "lamp": lamp, "open": 0.0})

	for b in sim.breakers:
		var n := mount(b.cell)
		box(n, Vector3(0.7, 1.0, 0.26), Vector3(0, 1.5, 0.05), _surf("rust", Color(1.5, 0.5, 0.4), 0.0, 1.0))
		var lever := box(n, Vector3(0.1, 0.5, 0.1), Vector3(0.2, 1.6, 0.24), _emit_mat(RED, 2.0))
		label(n, "BREAKER", Vector3(0, 2.2, 0.2), RED, 48, 0.004)
		breaker_nodes.append({"b": b, "lever": lever})

	for j in sim.junctions:
		var c := sim.cell_of(j.pos)
		var n := Node3D.new()
		n.position = Vector3(j.pos.x, 0, j.pos.y)
		add_child(n)
		box(n, Vector3(0.5, 1.5, 0.5), Vector3(0, 0.75, 0), metal)
		box(n, Vector3(0.52, 0.12, 0.52), Vector3(0, 1.3, 0), _emit_mat(CYAN, 1.6))
		label(n, "LIVE", Vector3(0, 1.75, 0), CYAN, 48, 0.004).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		var l := omni(Vector3(j.pos.x, 1.4, j.pos.y), CYAN, 0.0, j.radius + 3.0)
		junction_nodes.append({"light": l, "j": j})

	if not sim.transmitter.is_empty():
		var n := mount(sim.transmitter.cell)
		box(n, Vector3(2.0, 2.7, 0.7), Vector3(0, 1.35, 0), metal)
		for k in 5:
			var m := _emit_mat(RED, 2.4)
			box(n, Vector3(0.22, 0.12, 0.04), Vector3(-0.72 + k * 0.36, 2.35, 0.37), m)
			tx_leds.append(m)
		for k in 3:
			cyl(n, 0.2, 0.06, Vector3(-0.6 + k * 0.6, 1.35, 0.37), _surf("ceiling", Color(1.8, 1.6, 1.0)), Vector3(PI / 2, 0, 0), 10)
		label(n, "SUB-STATION\nTRANSMITTER", Vector3(0, 1.9, 0.37), AMBER, 48, 0.0036)
		label(n, "%.1f MHz" % sim.transmitter.freq, Vector3(0, 0.82, 0.37), GREEN, 64, 0.004)
		var tc: Vector2 = sim.transmitter.pos
		omni(Vector3(tc.x, 2.2, tc.y), AMBER, 2.0, 7.5, 0.4)

	if not sim.fusebox.is_empty():
		var n := mount(sim.fusebox.cell)
		box(n, Vector3(1.3, 1.25, 0.25), Vector3(0, 1.55, 0.05), _surf("metal", Color(1.1, 1.15, 1.1), 0.0, 1.0))
		for k in 4:
			var m := _emit_mat(AMBER, 0.25)
			box(n, Vector3(0.18, 0.42, 0.1), Vector3(-0.42 + k * 0.28, 1.5, 0.22), m)
			label(n, str(k + 1), Vector3(-0.42 + k * 0.28, 1.12, 0.2), AMBER, 48, 0.0035)
			fuse_leds.append(m)
		label(n, "FUSE REROUTE", Vector3(0, 2.4, 0.2), AMBER, 48, 0.004)
		var h := mount(sim.cell_of(sim.fusebox.hint_pos), 1.46)
		var digits: Array = []
		for v in sim.fusebox.order:
			digits.append(str(v))
		hint_label = label(h, "  ".join(digits), Vector3(0, 1.75, 0.02), Color(0.35, 1.0, 0.6, 0.0), 180, 0.005)

	if not sim.console.is_empty():
		var n := Node3D.new()
		n.position = Vector3(sim.console.pos.x, 0, sim.console.pos.y - 1.05)
		add_child(n)
		box(n, Vector3(1.9, 1.15, 0.7), Vector3(0, 0.58, 0), metal)
		box(n, Vector3(1.9, 0.75, 0.3), Vector3(0, 1.5, -0.2), metal, Vector3(-0.3, 0, 0))
		for k in 3:
			var m := _emit_mat(RED, 2.4)
			box(n, Vector3(0.34, 0.16, 0.06), Vector3(-0.55 + k * 0.55, 1.68, -0.08), m, Vector3(-0.3, 0, 0))
			label(n, "%.1f" % sim.console.carriers[k], Vector3(-0.55 + k * 0.55, 1.4, 0.02), GREEN, 48, 0.0032)
			console_leds.append(m)
		label(n, "EVACUATION BEACON", Vector3(0, 0.82, 0.37), AMBER, 48, 0.0036)

func _item_mesh(kind: String, mat: Material) -> Node3D:
	var n := Node3D.new()
	match kind:
		"keycard":
			box(n, Vector3(0.36, 0.23, 0.02), Vector3.ZERO, mat)
			box(n, Vector3(0.09, 0.07, 0.035), Vector3(-0.09, 0.03, 0), mat)
		"copper":
			var mi := MeshInstance3D.new()
			var t := TorusMesh.new()
			t.inner_radius = 0.09; t.outer_radius = 0.22; t.rings = 10; t.ring_segments = 6
			mi.mesh = t
			mi.material_override = mat
			mi.rotation.x = PI / 2
			n.add_child(mi)
			cyl(n, 0.09, 0.2, Vector3.ZERO, mat, Vector3(PI / 2, 0, 0), 6)
		"battery":
			cyl(n, 0.075, 0.3, Vector3(-0.09, 0, 0), mat, Vector3.ZERO, 8)
			cyl(n, 0.075, 0.3, Vector3(0.09, 0, 0), mat, Vector3.ZERO, 8)
			cyl(n, 0.03, 0.06, Vector3(-0.09, 0.18, 0), mat, Vector3.ZERO, 6)
			cyl(n, 0.03, 0.06, Vector3(0.09, 0.18, 0), mat, Vector3.ZERO, 6)
		"tape":
			box(n, Vector3(0.44, 0.28, 0.07), Vector3.ZERO, mat)
			cyl(n, 0.07, 0.1, Vector3(-0.11, 0.02, 0), mat, Vector3(PI / 2, 0, 0), 8)
			cyl(n, 0.07, 0.1, Vector3(0.11, 0.02, 0), mat, Vector3(PI / 2, 0, 0), 8)
		"log":
			cyl(n, 0.26, 0.045, Vector3.ZERO, mat, Vector3(PI / 2, 0, 0), 14)
			cyl(n, 0.08, 0.11, Vector3.ZERO, mat, Vector3(PI / 2, 0, 0), 8)
	return n

func _build_actors() -> void:
	for it in sim.items:
		var physical: bool = it.freq <= 0.0
		var col: Color = {"keycard": CYAN, "copper": Color(1.0, 0.72, 0.3), "battery": AMBER, "tape": GREEN, "log": Color(0.7, 1.0, 0.45)}[it.kind]
		var mat: Material = _emit_mat(col, 1.5) if physical else _holo(col, 0.01)
		var n := _item_mesh(it.kind, mat)
		n.position = Vector3(it.pos.x, 0.9, it.pos.y)
		add_child(n)
		var lamp: OmniLight3D = null
		lamp = OmniLight3D.new()
		lamp.light_color = col
		lamp.omni_range = 3.2
		lamp.light_energy = 0.0
		n.add_child(lamp)
		item_nodes.append({"it": it, "node": n, "mat": mat, "lamp": lamp, "physical": physical, "phase": rng.randf() * TAU})
	for s in sim.statics:
		var mat := _holo(GREEN, 0.05)
		var n := Node3D.new()
		add_child(n)
		var bones: Array = []
		for i in 26:
			var b := box(n, Vector3(0.065, 1.0, 0.065), Vector3.ZERO, mat)
			bones.append(b)
		static_nodes.append({"s": s, "node": n, "mat": mat, "bones": bones, "phase": rng.randf() * TAU, "walk": 0.0})
	for r in sim.repeaters:
		var booth := mount(sim.cell_of(r.pos), 1.1)
		var shell := _surf("rust", Color(1.3, 0.55, 0.45), 0.0, 0.8)
		box(booth, Vector3(1.0, 2.35, 0.12), Vector3(0, 1.17, -0.3), shell)
		box(booth, Vector3(0.1, 2.35, 0.75), Vector3(-0.5, 1.17, 0.02), shell)
		box(booth, Vector3(0.1, 2.35, 0.75), Vector3(0.5, 1.17, 0.02), shell)
		box(booth, Vector3(1.1, 0.12, 0.85), Vector3(0, 2.38, 0.02), shell)
		box(booth, Vector3(0.38, 0.55, 0.16), Vector3(0, 1.45, -0.17), _surf("metal", Color(0.5, 0.5, 0.5)))
		var handset := box(booth, Vector3(0.09, 0.34, 0.1), Vector3(-0.27, 1.48, -0.13), _emit_mat(AMBER, 0.7))
		label(booth, "PHONE", Vector3(0, 2.15, -0.22), AMBER, 48, 0.004)
		var rc: Vector2 = r.pos
		var glow := omni(Vector3(rc.x, 1.9, rc.y), AMBER, 1.6, 6.0, 0.5)
		var mat := _holo(Color(0.85, 0.3, 1.0), 0.07)
		var ghost := Node3D.new()
		ghost.position = Vector3(rc.x, 0, rc.y)
		add_child(ghost)
		var rings: Array = []
		for i in 9:
			var mi := MeshInstance3D.new()
			var t := TorusMesh.new()
			var rad: float = [0.24, 0.3, 0.38, 0.48, 0.42, 0.33, 0.2, 0.3, 0.24][i]
			t.inner_radius = rad - 0.035; t.outer_radius = rad; t.rings = 12; t.ring_segments = 4
			mi.mesh = t
			mi.material_override = mat
			mi.position.y = 0.3 + i * 0.31
			ghost.add_child(mi)
			rings.append(mi)
		repeater_nodes.append({"r": r, "ghost": ghost, "mat": mat, "rings": rings, "handset": handset, "glow": glow})

func _build_fog() -> void:
	fog_mat = ShaderMaterial.new()
	fog_mat.shader = FOG_SHADER
	for y in sim.H:
		for x in sim.W:
			var cell := Vector2i(x, y)
			var d: int = sim.elev_dist[y * sim.W + x]
			if d < 0:
				continue
			var mi := MeshInstance3D.new()
			var m := BoxMesh.new()
			m.size = Vector3(C * 0.98, Rules.WALL_H * 0.98, C * 0.98)
			mi.mesh = m
			mi.material_override = fog_mat
			var p := sim.cell_center(cell)
			mi.position = Vector3(p.x, Rules.WALL_H * 0.5, p.y)
			mi.visible = false
			add_child(mi)
			fog_cells.append({"node": mi, "dist": d * C})

func _build_rooftop() -> void:
	var metal := _surf("metal", Color.WHITE, 0.0, 0.8)
	var cx := 10.5 * C
	var cz := 8.5 * C
	var tower := Node3D.new()
	tower.position = Vector3(cx, 2.5, cz)
	add_child(tower)
	var levels := 9
	for i in levels:
		var y0 := i * 2.6
		var w0 := lerpf(3.8, 0.5, float(i) / levels)
		var w1 := lerpf(3.8, 0.5, float(i + 1) / levels)
		for k in 4:
			var sx: float = [-1, 1, 1, -1][k]
			var sz: float = [-1, -1, 1, 1][k]
			var sx2: float = [1, 1, -1, -1][k]
			var sz2: float = [-1, 1, 1, -1][k]
			_strut(tower, Vector3(sx * w0, y0, sz * w0), Vector3(sx * w1, y0 + 2.6, sz * w1), 0.12, metal)
			_strut(tower, Vector3(sx * w0, y0, sz * w0), Vector3(sx2 * w1, y0 + 2.6, sz2 * w1), 0.07, metal)
			_strut(tower, Vector3(sx * w1, y0 + 2.6, sz * w1), Vector3(sx2 * w1, y0 + 2.6, sz2 * w1), 0.07, metal)
	_strut(tower, Vector3(0, levels * 2.6, 0), Vector3(0, levels * 2.6 + 5.0, 0), 0.1, metal)
	spire_lamp = box(tower, Vector3(0.45, 0.45, 0.45), Vector3(0, levels * 2.6 + 5.2, 0), _emit_mat(RED, 4.0))
	spire_beacon = OmniLight3D.new()
	spire_beacon.position = Vector3(cx, 2.5 + levels * 2.6 + 5.2, cz)
	spire_beacon.light_color = RED
	spire_beacon.omni_range = 40.0
	add_child(spire_beacon)
	# Flood water to the horizon, and the drowned city standing in it.
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(500, 500)
	pm.subdivide_width = 60; pm.subdivide_depth = 60
	sea.mesh = pm
	var wm := ShaderMaterial.new()
	wm.shader = WATER_SHADER
	wm.set_shader_parameter("opacity", 1.0)
	wm.set_shader_parameter("glint_color", Color(0.4, 0.7, 0.7))
	sea.material_override = wm
	sea.position = Vector3(cx, -9.0, cz)
	add_child(sea)
	box(self, Vector3(sim.W * C, 9.0, sim.H * C), Vector3(sim.W * C * 0.5, -4.65, sim.H * C * 0.5), _surf("concrete", Color(0.7, 0.7, 0.7), 0.0, 0.2))
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 46:
		var a := r.randf() * TAU
		var dist := r.randf_range(75, 190)
		var h := r.randf_range(8, 46)
		var w := r.randf_range(8, 20)
		var b := box(self, Vector3(w, h, w), Vector3(cx + cos(a) * dist, -9 + h * 0.5, cz + sin(a) * dist), _surf("ceiling", Color(0.5, 0.6, 0.65), 0.0, 0.08), Vector3(r.randf_range(-0.06, 0.06), r.randf() * TAU, r.randf_range(-0.06, 0.06)))
		if r.randf() < 0.5:
			box(b, Vector3(0.6, 0.6, 0.6), Vector3(0, h * 0.5 + 0.6, 0), _emit_mat(RED if r.randf() < 0.5 else AMBER, 3.0))
	rain = CPUParticles3D.new()
	rain.amount = 700
	rain.lifetime = 1.0
	rain.preprocess = 1.0
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(17, 0.5, 17)
	rain.direction = Vector3(0.12, -1, 0.05)
	rain.spread = 2.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 16.0
	rain.initial_velocity_max = 21.0
	rain.particle_flag_align_y = true
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.6, 0.012)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.6, 0.8, 0.85, 0.32)
	drop.material = dm
	rain.mesh = drop
	rain.position = Vector3(cx, 12, cz)
	add_child(rain)

func _strut(parent: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> void:
	var mi := box(parent, Vector3(thick, 1, thick), (a + b) * 0.5, mat)
	_aim(mi, a, b)

func _aim(mi: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.0001:
		return
	var y := d / len
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y * len, z), (a + b) * 0.5)

# ------------------------------------------------------------------ per frame
func update(delta: float, cam_pos: Vector3) -> void:
	clock += delta
	for L in lights:
		var e: float = L.base
		if L.flicker > 0.0:
			var t: float = clock * 7.0 + L.seed
			var f := 0.5 + 0.5 * sin(t) * sin(t * 0.37 + 1.7)
			var drop := 1.0 if sin(t * 0.21) * sin(t * 0.053 + L.seed) > 0.55 else 0.0
			e *= 1.0 - L.flicker * (0.35 * f + 0.65 * drop)
		if sim.surge:
			e *= 0.35 + 0.65 * absf(sin(clock * 2.2 + L.seed))
		(L.node as OmniLight3D).light_energy = e
		if L.has("fixture"):
			(L.fixture as StandardMaterial3D).emission_energy_multiplier = 2.6 * e / L.base
	for n in item_nodes:
		var it: Dictionary = n.it
		var node: Node3D = n.node
		node.visible = not it.taken and it.reveal > 0.01
		if not node.visible:
			continue
		node.position.y = 0.95 + sin(clock * 1.7 + n.phase) * 0.09
		node.rotation.y = clock * 0.9 + n.phase
		if not n.physical:
			(n.mat as ShaderMaterial).set_shader_parameter("reveal", it.reveal)
		(n.lamp as OmniLight3D).light_energy = 1.1 * it.reveal * (0.6 if n.physical else 1.0)
	for n in static_nodes:
		_animate_static(n, delta)
	for n in repeater_nodes:
		var r: Dictionary = n.r
		var vis: float = r.reveal if r.state == "lure" else 0.0
		if force_reveal >= 0.0:
			vis = force_reveal
		(n.ghost as Node3D).visible = vis > 0.01
		(n.mat as ShaderMaterial).set_shader_parameter("reveal", vis)
		(n.mat as ShaderMaterial).set_shader_parameter("heat", r.expose)
		for i in n.rings.size():
			var ring: Node3D = n.rings[i]
			ring.rotation = Vector3(sin(clock * 1.3 + i) * 0.35, clock * (0.6 + i * 0.07), cos(clock * 1.1 + i * 0.7) * 0.35)
		var ringing: bool = r.state == "lure" and r.ring > 4.6
		(n.handset as Node3D).position.x = -0.27 + (sin(clock * 55.0) * 0.015 if ringing else 0.0)
	for n in door_nodes:
		var d: Dictionary = n.d
		n.open = move_toward(n.open, 1.0 if d.open else 0.0, delta * 0.8)
		(n.slab as Node3D).position.y = n.open * (Rules.WALL_H - 0.15)
		(n.lamp as StandardMaterial3D).emission = GREEN if d.open else RED.lerp(AMBER, d.progress)
	for n in breaker_nodes:
		(n.lever as Node3D).rotation.x = 1.2 if n.b.used else 0.0
	for n in junction_nodes:
		var on: bool = n.j.on
		if n.has("mat"):
			(n.mat as ShaderMaterial).set_shader_parameter("zap", 0.9 if on else 0.0)
		elif n.has("light"):
			(n.light as OmniLight3D).light_energy = (2.0 + 2.5 * absf(sin(clock * 31.0))) if on else 0.25
			for L in lights:
				if L.node == n.light:
					L.base = (n.light as OmniLight3D).light_energy
	if not sim.transmitter.is_empty():
		for k in tx_leds.size():
			var lit: bool = sim.transmitter.done or sim.transmitter.progress * 5.0 > k
			tx_leds[k].emission = GREEN if lit else RED
	if not sim.fusebox.is_empty():
		for k in 4:
			var on: bool = sim.fusebox.done or sim.fusebox.entered.has(k + 1)
			fuse_leds[k].emission = GREEN if on else AMBER
			fuse_leds[k].emission_energy_multiplier = 2.6 if on else 0.25
		hint_label.modulate.a = sim.fusebox.hint_reveal
	if not sim.console.is_empty():
		for k in 3:
			var lit: bool = sim.console.done or k < sim.console.idx
			var blink: bool = k == sim.console.idx and fmod(clock, 0.8) < 0.4
			console_leds[k].emission = GREEN if lit else (AMBER if blink else RED)
	_update_decoys()
	if surge_water:
		surge_water.visible = sim.surge
		surge_water.position.y = lerpf(-0.1, 0.3, clampf(sim.surge_t / Rules.FLOOD_RISE_TIME, 0.0, 1.0))
	for f in fog_cells:
		var depth: float = f.dist - sim.fog_front
		var node: MeshInstance3D = f.node
		node.visible = sim.surge and depth > 0.0 and depth < C * 3.2 and node.position.distance_to(cam_pos) < 34.0
	if outdoor:
		_update_weather(delta, cam_pos)

func _update_weather(delta: float, cam_pos: Vector3) -> void:
	lightning_t -= delta
	var flash := 0.0
	if lightning_t < 0.55:
		var p := 0.55 - lightning_t
		flash = maxf(0.0, sin(p * 26.0)) * (1.0 - p / 0.55)
	if lightning_t <= 0.0:
		lightning_t = 6.0 + rng.randf() * 7.0
		thunder_pending = true
	lightning.light_energy = 0.55 + flash * 3.5
	env.ambient_light_energy = 1.7 + flash * 2.2
	rain.position = Vector3(cam_pos.x, cam_pos.y + 9.0, cam_pos.z)
	var sent: bool = sim.console.get("done", false)
	var on: bool = fmod(clock, 2.0) < 1.0 or sent
	spire_beacon.light_energy = 5.0 if on else 0.3
	(spire_lamp.material_override as StandardMaterial3D).emission = (GREEN if sim.console.get("done", false) else RED)
	(spire_lamp.material_override as StandardMaterial3D).emission_energy_multiplier = 4.0 if on else 0.4
	spire_beacon.light_color = GREEN if sim.console.get("done", false) else RED

func _update_decoys() -> void:
	while decoy_nodes.size() < sim.live_decoys.size():
		var n := Node3D.new()
		var mat := _emit_mat(AMBER, 2.4)
		cyl(n, 0.16, 0.06, Vector3.ZERO, mat, Vector3(PI / 2, 0, 0), 12)
		var l := OmniLight3D.new()
		l.light_color = AMBER
		l.omni_range = 4.5
		l.position.y = 0.3
		n.add_child(l)
		add_child(n)
		decoy_nodes.append(n)
	for i in decoy_nodes.size():
		var n: Node3D = decoy_nodes[i]
		n.visible = i < sim.live_decoys.size()
		if not n.visible:
			continue
		var d: Dictionary = sim.live_decoys[i]
		var k := clampf(d.t / 0.6, 0.0, 1.0)
		var p: Vector2 = d.from.lerp(d.pos, k)
		var floor_y := 0.42 if sim.is_water(sim.cell_of(d.pos)) else 0.12
		n.position = Vector3(p.x, lerpf(1.4, floor_y, k) + sin(k * PI) * 1.0, p.y)
		n.rotation.y = d.t * 5.0
		(n.get_child(1) as OmniLight3D).light_energy = 1.0 + absf(sin(d.t * 6.0)) * 1.6

func _animate_static(n: Dictionary, delta: float) -> void:
	var s: Dictionary = n.s
	var node: Node3D = n.node
	var vis: float = s.reveal
	if s.state == "stunned" and sim.pos.distance_to(s.pos) < Rules.EMP_RANGE:
		vis = maxf(vis, 0.45 * (0.6 + 0.4 * sin(clock * 24.0)))
	if force_reveal >= 0.0:
		vis = force_reveal
	node.visible = vis > 0.01
	n.walk += delta * (2.0 + s.speed * 2.4)
	node.position = Vector3(s.pos.x, 0, s.pos.y)
	var face: float = s.face
	if s.state == "hunt":
		var to: Vector2 = sim.pos - s.pos
		face = atan2(-to.x, -to.y)
	node.rotation.y = face
	var mat: ShaderMaterial = n.mat
	mat.set_shader_parameter("reveal", vis)
	mat.set_shader_parameter("heat", 1.0 if s.state == "hunt" else s.lock)
	mat.set_shader_parameter("jitter", 0.035 + 0.11 * s.lock)
	if not node.visible:
		return
	var w: float = n.walk
	var amp: float = clampf(s.speed / 3.0, 0.08, 1.0)
	var lean: float = 0.35 if s.state == "hunt" else 0.08
	var sw := sin(w) * 0.55 * amp
	var hip := Vector3(0, 1.08, 0)
	var chest := hip + Vector3(0, 0.62, -lean * 0.6)
	var neck := chest + Vector3(0, 0.22, -lean * 0.25)
	var shL := chest + Vector3(-0.3, 0.1, 0)
	var shR := chest + Vector3(0.3, 0.1, 0)
	var reach: float = 1.25 if s.state == "hunt" else 0.0
	var elL := shL + Vector3(-0.08, -0.45, 0).rotated(Vector3.RIGHT, -sw + reach)
	var elR := shR + Vector3(0.08, -0.45, 0).rotated(Vector3.RIGHT, sw + reach)
	var haL := elL + Vector3(0, -0.52, 0).rotated(Vector3.RIGHT, -sw * 1.2 + reach * 1.15 + 0.15)
	var haR := elR + Vector3(0, -0.52, 0).rotated(Vector3.RIGHT, sw * 1.2 + reach * 1.15 + 0.15)
	var hpL := hip + Vector3(-0.16, 0, 0)
	var hpR := hip + Vector3(0.16, 0, 0)
	var knL := hpL + Vector3(0, -0.54, 0).rotated(Vector3.RIGHT, sw)
	var knR := hpR + Vector3(0, -0.54, 0).rotated(Vector3.RIGHT, -sw)
	var ftL := knL + Vector3(0, -0.54, 0).rotated(Vector3.RIGHT, sw * 0.4)
	var ftR := knR + Vector3(0, -0.54, 0).rotated(Vector3.RIGHT, -sw * 0.4)
	# The head is the outline of a CRT television.
	var h0 := neck + Vector3(0, 0.04, -lean * 0.15)
	var hw := 0.24; var hh := 0.38; var hd := 0.2
	var c: Array = []
	for k in 8:
		c.append(h0 + Vector3(hw if k & 1 else -hw, hh if k & 2 else 0.0, hd if k & 4 else -hd))
	var segs := [[hip, chest], [chest, neck], [shL, shR], [hpL, hpR], [shL, elL], [elL, haL], [shR, elR], [elR, haR], [hpL, knL], [knL, ftL], [hpR, knR], [knR, ftR], [shL, hpR], [shR, hpL],
		[c[0], c[1]], [c[2], c[3]], [c[4], c[5]], [c[6], c[7]], [c[0], c[2]], [c[1], c[3]], [c[4], c[6]], [c[5], c[7]], [c[0], c[4]], [c[1], c[5]], [c[2], c[6]], [c[3], c[7]]]
	for i in segs.size():
		_aim(n.bones[i], segs[i][0], segs[i][1])
