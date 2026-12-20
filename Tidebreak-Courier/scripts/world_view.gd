extends Node3D
## Everything you see outside the skiff: sea, sky, islands, ports, hazards, weather, camera.

const MeshKit = preload("res://scripts/meshkit.gd")
const Rules = preload("res://scripts/rules.gd")
const WATER_SHADER = preload("res://scripts/water.gdshader")

const MOODS := {
	"calm": {"sky_top": Color(0.34, 0.60, 0.86), "horizon": Color(0.80, 0.91, 0.93), "fog": Color(0.80, 0.91, 0.93), "fog_d": 0.0026,
		"sun": Color(1.0, 0.96, 0.86), "sun_e": 1.15, "sun_dir": Vector3(-0.45, 0.70, 0.35), "amb": Color(0.62, 0.72, 0.80), "amb_e": 0.75,
		"deep": Color(0.03, 0.30, 0.38), "shallow": Color(0.13, 0.62, 0.64), "dusk": 0.0},
	"squall": {"sky_top": Color(0.28, 0.40, 0.55), "horizon": Color(0.60, 0.68, 0.72), "fog": Color(0.60, 0.68, 0.72), "fog_d": 0.0034,
		"sun": Color(0.95, 0.92, 0.85), "sun_e": 0.85, "sun_dir": Vector3(-0.40, 0.58, 0.30), "amb": Color(0.52, 0.60, 0.68), "amb_e": 0.75,
		"deep": Color(0.03, 0.22, 0.30), "shallow": Color(0.10, 0.48, 0.52), "dusk": 0.0},
	"gale": {"sky_top": Color(0.18, 0.26, 0.34), "horizon": Color(0.42, 0.50, 0.54), "fog": Color(0.42, 0.50, 0.54), "fog_d": 0.0042,
		"sun": Color(0.85, 0.85, 0.82), "sun_e": 0.6, "sun_dir": Vector3(-0.30, 0.50, 0.30), "amb": Color(0.40, 0.48, 0.55), "amb_e": 0.75,
		"deep": Color(0.02, 0.17, 0.23), "shallow": Color(0.08, 0.38, 0.42), "dusk": 0.0},
	"dusk": {"sky_top": Color(0.30, 0.34, 0.60), "horizon": Color(0.98, 0.70, 0.46), "fog": Color(0.96, 0.72, 0.52), "fog_d": 0.0030,
		"sun": Color(1.0, 0.66, 0.36), "sun_e": 1.2, "sun_dir": Vector3(-0.70, 0.22, 0.30), "amb": Color(0.70, 0.55, 0.60), "amb_e": 0.8,
		"deep": Color(0.04, 0.22, 0.34), "shallow": Color(0.18, 0.50, 0.58), "dusk": 0.8},
}

var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var near_mi: MeshInstance3D
var far_mi: MeshInstance3D
var near_mat: ShaderMaterial
var far_mat: ShaderMaterial
var puffs: Node3D = null

var world: Dictionary = {}
var anim_t: float = 0.0
var wind_dir_v: Vector2 = Vector2(1.0, 0.0)
var wind_spd: float = 6.0
var wave_amp: float = 0.3
var squall_cache: Array = []
var focus_pos: Vector2 = Vector2.ZERO
var mood_name: String = "calm"
var mood_override: String = ""
var mood_cur: Dictionary = {}
var flash: float = 0.0
var flash_t: float = 6.0

var islands_root: Node3D
var wreck_nodes: Array = []
var float_nodes: Array = []
var crab_nodes: Array = []
var log_nodes: Array = []
var squall_nodes: Array = []
var fog_nodes: Array = []
var gulls: Array = []
var beacon_orbs: Dictionary = {}
var beacon_lights: Dictionary = {}
var highspire_beam: Node3D = null
var flare_beam: MeshInstance3D = null
var flare_light: OmniLight3D = null
var fog_amt: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# camera state
var cam_mode: String = "chase"     # chase | orbit | free
var cam_pos: Vector3 = Vector3(0.0, 8.0, 20.0)
var cam_yaw: float = 0.0
var cam_orbit_t: float = 0.0
var cam_shake: float = 0.0
var cam_free_pos: Vector3 = Vector3.ZERO
var cam_free_look: Vector3 = Vector3.ZERO
var cam_free_fov: float = 62.0
var cam_dist_scale: float = 1.0
var cam_look_ahead: float = 0.0
var orbit_shift: float = 4.0

func _ready() -> void:
	rng.seed = 4242
	_setup_environment()
	_setup_water()
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.12
	cam.far = 2600.0
	add_child(cam)
	cam.make_current()
	islands_root = Node3D.new()
	islands_root.name = "Islands"
	add_child(islands_root)
	_apply_mood(MOODS["calm"], 1.0)

# ------------------------------------------------------------------ environment

func _setup_environment() -> void:
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.18
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0026
	env.fog_sky_affect = 0.0
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.5
	add_child(sun)

func _setup_water() -> void:
	near_mat = ShaderMaterial.new()
	near_mat.shader = WATER_SHADER
	far_mat = ShaderMaterial.new()
	far_mat.shader = WATER_SHADER
	far_mat.set_shader_parameter("flat_water", 1.0)
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(300.0, 300.0)
	pm.subdivide_width = 99
	pm.subdivide_depth = 99
	near_mi = MeshInstance3D.new()
	near_mi.mesh = pm
	near_mi.material_override = near_mat
	near_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_mi.extra_cull_margin = 60.0
	add_child(near_mi)
	var fm: PlaneMesh = PlaneMesh.new()
	fm.size = Vector2(6000.0, 6000.0)
	fm.subdivide_width = 1
	fm.subdivide_depth = 1
	far_mi = MeshInstance3D.new()
	far_mi.mesh = fm
	far_mi.material_override = far_mat
	far_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_mi.extra_cull_margin = 4000.0
	far_mi.position.y = -0.06
	add_child(far_mi)

func _both(param: String, v) -> void:
	near_mat.set_shader_parameter(param, v)
	far_mat.set_shader_parameter(param, v)

func _apply_mood(m: Dictionary, k: float) -> void:
	if mood_cur.is_empty():
		mood_cur = m.duplicate()
	else:
		for key in m.keys():
			var a = mood_cur[key]
			var b = m[key]
			if a is Color:
				mood_cur[key] = (a as Color).lerp(b, k)
			elif a is Vector3:
				mood_cur[key] = (a as Vector3).lerp(b, k)
			else:
				mood_cur[key] = lerpf(float(a), float(b), k)
	var c: Dictionary = mood_cur
	var fog_c: Color = c["fog"]
	sky_mat.sky_top_color = c["sky_top"]
	sky_mat.sky_horizon_color = c["horizon"]
	sky_mat.ground_horizon_color = c["horizon"]
	sky_mat.ground_bottom_color = (c["horizon"] as Color).darkened(0.1)
	env.ambient_light_color = c["amb"]
	env.ambient_light_energy = float(c["amb_e"])
	env.fog_light_color = fog_c
	var fd: float = float(c["fog_d"]) + fog_amt * 0.03
	env.fog_density = fd
	var sd: Vector3 = (c["sun_dir"] as Vector3).normalized()
	sun.light_color = c["sun"]
	sun.light_energy = float(c["sun_e"]) * (1.0 + flash * 2.5)
	sun.look_at_from_position(Vector3.ZERO, -sd, Vector3.UP)
	_both("fog_color", Vector3(fog_c.r, fog_c.g, fog_c.b))
	_both("fog_density", fd)
	_both("deep_color", Vector3((c["deep"] as Color).r, (c["deep"] as Color).g, (c["deep"] as Color).b))
	_both("shallow_color", Vector3((c["shallow"] as Color).r, (c["shallow"] as Color).g, (c["shallow"] as Color).b))
	_both("sun_dir", sd)
	_both("dusk", float(c["dusk"]))

# ------------------------------------------------------------------ CPU wave (mirrors water.gdshader)

func _squall_k_at(x: float, z: float) -> float:
	var best: float = 0.0
	for s in squall_cache:
		var d: float = Vector2(x, z).distance_to(Vector2(s.x, s.y))
		var k: float = (1.0 - smoothstep(s.z * 0.45, s.z, d)) * s.w
		best = maxf(best, k)
	return best

func wave_height(x: float, z: float) -> float:
	var d1: Vector2 = wind_dir_v
	var d2: Vector2 = Vector2(d1.x * 0.76 - d1.y * 0.65, d1.x * 0.65 + d1.y * 0.76)
	var d3: Vector2 = Vector2(d1.x * 0.62 + d1.y * 0.78, -d1.x * 0.78 + d1.y * 0.62)
	var d4: Vector2 = Vector2(-d1.y, d1.x)
	var p: Vector2 = Vector2(x, z)
	var sk: float = _squall_k_at(x, z)
	var t: float = anim_t
	var fade: float = 1.0 - smoothstep(70.0, 150.0, p.distance_to(focus_pos))
	var h: float = sin(p.dot(d1) * 0.16 - t * 1.30) + 0.55 * sin(p.dot(d2) * 0.27 - t * 1.75) + 0.30 * sin(p.dot(d3) * 0.41 - t * 2.30) + sk * 0.9 * sin(p.dot(d4) * 0.22 + t * 2.0)
	return h * wave_amp * fade * (1.0 + sk * 1.1)

# ------------------------------------------------------------------ static world

func build(w: Dictionary) -> void:
	world = w
	for ch in islands_root.get_children():
		ch.queue_free()
	wreck_nodes.clear()
	float_nodes.clear()
	crab_nodes.clear()
	log_nodes.clear()
	squall_nodes.clear()
	fog_nodes.clear()
	gulls.clear()
	beacon_orbs.clear()
	beacon_lights.clear()
	var isl_u: PackedVector4Array = PackedVector4Array()
	for isl in w["islands"]:
		_build_island(isl, w)
		var p: Vector2 = isl["pos"]
		isl_u.append(Vector4(p.x, p.y, float(isl["r"]) * 0.97, float(isl["shallow_r"])))
	for wr in w["wrecks"]:
		var p2: Vector2 = wr["pos"]
		isl_u.append(Vector4(p2.x, p2.y, 5.0, float(wr["reef_r"])))
	while isl_u.size() < 24:
		isl_u.append(Vector4(0.0, 0.0, 0.0, 0.0))
	var n_isl: int = w["islands"].size() + w["wrecks"].size()
	_both("isl", isl_u)
	_both("isl_n", mini(n_isl, 24))
	var wh_u: PackedVector4Array = PackedVector4Array()
	for wp in w["whirlpools"]:
		var q: Vector2 = wp["pos"]
		wh_u.append(Vector4(q.x, q.y, float(wp["r"]), 0.0))
	while wh_u.size() < 4:
		wh_u.append(Vector4(0.0, 0.0, 1.0, 0.0))
	_both("whirl", wh_u)
	_both("whirl_n", w["whirlpools"].size())
	for st in w["stacks"]:
		_build_stack(st)
	for wr2 in w["wrecks"]:
		_build_wreck(wr2)
	for fl in w["floats"]:
		_build_float(fl)
	_build_weather_nodes()
	_build_gulls()
	_build_flare_beam()

func _hash_col(base: Color, seed_v: int, amt: float = 0.05) -> Color:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_v
	var s: float = r.randf_range(-amt, amt)
	return MeshKit.tint(base, s)

func _build_island(isl: Dictionary, w: Dictionary) -> void:
	var p: Vector2 = isl["pos"]
	var r: float = isl["r"]
	var sd: int = int(isl["seed"])
	var root: Node3D = Node3D.new()
	root.position = Vector3(p.x, 0.0, p.y)
	islands_root.add_child(root)
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var rr: RandomNumberGenerator = RandomNumberGenerator.new()
	rr.seed = sd
	var is_port: bool = String(isl["kind"]) == "port"
	var hh: float = r * (0.34 if is_port else 0.62) + 3.0
	b.rock(Vector3(0.0, -2.2, 0.0), r * 1.04, hh + 2.0, 10, sd, MeshKit.PAL["rock_dark"], MeshKit.PAL["rock"], 1.0)
	if is_port:
		# sandy skirt, grassy shelf, rocky knoll
		b.frustum(Vector3(0.0, -1.0, 0.0), r * 1.06, r * 0.93, 1.55, 14, MeshKit.PAL["sand"], MeshKit.tint(MeshKit.PAL["sand"], 0.04), 0.1)
		b.frustum(Vector3(0.0, 0.5, 0.0), r * 0.93, r * 0.66, hh * 0.55, 14, MeshKit.PAL["moss"], MeshKit.tint(MeshKit.PAL["moss"], 0.10), 0.2)
		b.rock(Vector3(r * 0.18, hh * 0.5, -r * 0.10), r * 0.42, hh * 0.85, 8, sd + 5, MeshKit.PAL["rock_dark"], MeshKit.PAL["rock"], 0.9)
	else:
		b.frustum(Vector3(0.0, -1.0, 0.0), r * 1.03, r * 0.92, 1.5, 10, MeshKit.PAL["sand"], MeshKit.tint(MeshKit.PAL["sand"], 0.03), 0.3)
		if r > 14.0:
			b.blob(Vector3(0.0, hh * 0.72, 0.0), r * 0.48, sd + 9, MeshKit.PAL["moss"], 0.55, 8, 0.18)
	var mi: MeshInstance3D = MeshKit.instance(b)
	mi.name = "Body"
	root.add_child(mi)
	# palms
	var pb: MeshKit.Builder = MeshKit.Builder.new()
	var n_palm: int = 4 if is_port else (2 if r > 14.0 else 1)
	var pier_a: float = float(w["ports"][isl["port"]]["pier_dir"]) if is_port else 0.0
	for i in range(n_palm):
		var a: float = rr.randf_range(0.0, TAU)
		if is_port and absf(angle_difference(pier_a, a)) < 0.8:
			continue
		var frac: float = rr.randf_range(0.32, 0.62) if is_port else rr.randf_range(0.28, 0.50)
		var base_y: float = hh * 0.55 + 0.5 if is_port else _rock_y(frac, hh) - 0.2
		_palm(pb, Vector3(cos(a) * r * frac, base_y, sin(a) * r * frac), rr.randf_range(4.5, 7.0), rr.randi())
	root.add_child(MeshKit.instance(pb))
	if is_port:
		_build_port(root, String(isl["port"]), isl, w, hh)

func _rock_y(frac: float, hh: float) -> float:
	var rf: Array = [1.0, 0.82, 0.55, 0.28, 0.0]
	var yf: Array = [-0.12, 0.30, 0.68, 0.92, 1.0]
	for i in range(rf.size() - 1):
		if frac <= float(rf[i]) and frac >= float(rf[i + 1]):
			var k: float = (float(rf[i]) - frac) / (float(rf[i]) - float(rf[i + 1]))
			return (lerpf(float(yf[i]), float(yf[i + 1]), k)) * (hh + 2.0) - 2.2
	return hh

func _palm(b: MeshKit.Builder, base: Vector3, h: float, seed_v: int) -> void:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = seed_v
	var lean: Vector3 = Vector3(r.randf_range(-0.9, 0.9), 0.0, r.randf_range(-0.9, 0.9))
	var top: Vector3 = base + Vector3(0.0, h, 0.0) + lean
	b.tube(base, top, 0.26, 0.14, 5, Color(0.52, 0.38, 0.24))
	for i in range(6):
		var a: float = TAU * float(i) / 6.0 + r.randf_range(-0.2, 0.2)
		var dirv: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var tip: Vector3 = top + dirv * 3.2 + Vector3(0.0, -1.5, 0.0)
		var mid: Vector3 = top + dirv * 1.7 + Vector3(0.0, 0.55, 0.0)
		var side: Vector3 = Vector3(-dirv.z, 0.0, dirv.x) * 0.75
		var gc: Color = Color(0.22, 0.52, 0.30).lerp(Color(0.32, 0.64, 0.34), r.randf())
		b.tri(top, mid + side, tip, gc, Vector3.UP)
		b.tri(top, tip, mid - side, MeshKit.tint(gc, -0.04), Vector3.UP)

func _build_port(root: Node3D, pid: String, isl: Dictionary, w: Dictionary, hh: float) -> void:
	var pt: Dictionary = w["ports"][pid]
	var c: Vector2 = pt["island"]
	var dir: Vector2 = pt["dir"]
	var perp: Vector2 = pt["perp"]
	var r: float = pt["r"]
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var lb: MeshKit.Builder = MeshKit.Builder.new()
	var local_dir: Vector3 = Vector3(dir.x, 0.0, dir.y)
	var local_perp: Vector3 = Vector3(perp.x, 0.0, perp.y)
	var deck_y: float = 1.35
	# pier deck: planks along the centerline from the shore to the tip
	var d0: float = r * 0.78
	var d1: float = (pt["tip"] as Vector2).distance_to(c)
	var plank_n: int = int((d1 - d0) / 1.6)
	for i in range(plank_n):
		var d: float = d0 + 1.6 * float(i) + 0.8
		var ctr: Vector3 = local_dir * d + Vector3(0.0, deck_y, 0.0)
		var col: Color = MeshKit.PAL["wood_light"] if i % 2 == 0 else MeshKit.tint(MeshKit.PAL["wood_light"], -0.06)
		_oriented_box(b, ctr, local_dir, local_perp, Vector3(1.5, 0.22, 4.4), col)
	# T-head toward the berth side
	var tip_l: Vector3 = local_dir * d1 + Vector3(0.0, deck_y, 0.0)
	for i in range(5):
		var off: float = -1.6 + 1.6 * float(i)
		var col2: Color = MeshKit.PAL["wood_light"] if i % 2 == 0 else MeshKit.tint(MeshKit.PAL["wood_light"], -0.06)
		_oriented_box(b, tip_l + local_perp * off, local_dir, local_perp, Vector3(2.6, 0.22, 1.3), col2)
	# posts
	for pp in pt["posts"]:
		var q: Vector2 = (pp as Vector2) - c
		for sgn in [-1.0, 1.0]:
			var pos: Vector3 = Vector3(q.x, 0.0, q.y) + local_perp * 2.0 * float(sgn)
			b.tube(pos + Vector3(0.0, -2.0, 0.0), pos + Vector3(0.0, deck_y + 0.9, 0.0), 0.2, 0.17, 5, MeshKit.PAL["wood_dark"])
	for sgn2 in [-1.0, 1.0]:
		var hp: Vector3 = tip_l + local_perp * 4.6 + local_dir * 1.1 * float(sgn2)
		b.tube(hp + Vector3(0.0, -2.0, 0.0), hp + Vector3(0.0, deck_y + 1.0, 0.0), 0.22, 0.18, 5, MeshKit.PAL["wood_dark"])
	# fender tyres along the T-head
	for i in range(3):
		var fp: Vector3 = tip_l + local_perp * 4.9 + local_dir * (-1.0 + 1.0 * float(i)) + Vector3(0.0, -0.1, 0.0)
		b.blob(fp, 0.28, 90 + i, Color(0.16, 0.16, 0.18), 0.8, 6, 0.05)
	# beacon post at the end of the T-head
	var bpos: Vector3 = tip_l + local_perp * 4.6 + local_dir * 1.1
	b.tube(bpos + Vector3(0.0, 0.0, 0.0), bpos + Vector3(0.0, 4.4, 0.0), 0.16, 0.12, 5, MeshKit.PAL["iron"])
	b.box(bpos + Vector3(0.0, 4.55, 0.0), Vector3(0.7, 0.12, 0.7), MeshKit.PAL["iron"])
	b.box(bpos + Vector3(0.0, 4.95, 0.0), Vector3(0.12, 0.65, 0.12), MeshKit.PAL["iron"])
	var orb_local: Vector3 = bpos + Vector3(0.0, 4.9, 0.0)
	# houses
	var hrng: RandomNumberGenerator = RandomNumberGenerator.new()
	hrng.seed = int(isl["seed"]) + 77
	var n_house: int = 3 if pid != "highspire" else 1
	var placed: int = 0
	var attempts: int = 0
	var top_y: float = hh * 0.55 + 0.6
	while placed < n_house and attempts < 40:
		attempts += 1
		var a: float = hrng.randf_range(0.0, TAU)
		if absf(angle_difference(float(pt["pier_dir"]), a)) < 0.9:
			continue
		var rad: float = r * hrng.randf_range(0.18, 0.5)
		var hp2: Vector3 = Vector3(cos(a) * rad, top_y, sin(a) * rad)
		_house(b, hp2, a, hrng, pid)
		placed += 1
	if pid == "gulls_crest":
		# floating-harbor flavour: barrels and a net rack on the pier
		for i in range(3):
			var bp: Vector3 = local_dir * (d0 + 4.0 + 4.0 * float(i)) + local_perp * 1.6 + Vector3(0.0, deck_y + 0.45, 0.0)
			b.frustum(bp + Vector3(0.0, -0.3, 0.0), 0.4, 0.4, 0.9, 7, Color(0.55, 0.36, 0.2), Color(0.45, 0.3, 0.18))
	if pid == "highspire":
		_lighthouse(b, lb, Vector3(-r * 0.12, top_y, r * 0.06), root)
	root.add_child(MeshKit.instance(b))
	if lb.verts.size() > 0:
		root.add_child(MeshKit.instance(lb, MeshKit.mat_unlit()))
	# beacon orb + light
	var orb: MeshInstance3D = MeshInstance3D.new()
	var ob: MeshKit.Builder = MeshKit.Builder.new()
	ob.blob(Vector3.ZERO, 0.38, 5, Color(1.0, 0.86, 0.5), 1.0, 7, 0.04)
	orb.mesh = ob.build()
	orb.material_override = MeshKit.mat_unlit()
	orb.position = orb_local
	root.add_child(orb)
	var ol: OmniLight3D = OmniLight3D.new()
	ol.position = orb_local
	ol.omni_range = 16.0
	ol.light_energy = 0.8
	ol.light_color = Color(1.0, 0.8, 0.5)
	root.add_child(ol)
	beacon_orbs[pid] = orb
	beacon_lights[pid] = ol
	orb.set_meta("home", orb_local)

func _oriented_box(b: MeshKit.Builder, center: Vector3, fwd: Vector3, side: Vector3, size: Vector3, col: Color) -> void:
	# size.x along fwd, size.z along side
	var hx: Vector3 = fwd * size.x * 0.5
	var hz: Vector3 = side * size.z * 0.5
	var hy: Vector3 = Vector3(0.0, size.y * 0.5, 0.0)
	var corners: Array = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				corners.append(center + hx * float(sx) + hy * float(sy) + hz * float(sz))
	# index = sx*4 + sy*2 + sz  (with -1 -> 0)
	var c = func(sx: int, sy: int, sz: int) -> Vector3: return corners[sx * 4 + sy * 2 + sz]
	b.quad(c.call(0, 1, 0), c.call(1, 1, 0), c.call(1, 1, 1), c.call(0, 1, 1), col, Vector3.UP)
	b.quad(c.call(0, 0, 0), c.call(1, 0, 0), c.call(1, 0, 1), c.call(0, 0, 1), MeshKit.tint(col, -0.1), Vector3.DOWN)
	b.quad(c.call(1, 0, 0), c.call(1, 1, 0), c.call(1, 1, 1), c.call(1, 0, 1), MeshKit.tint(col, -0.05), fwd)
	b.quad(c.call(0, 0, 0), c.call(0, 1, 0), c.call(0, 1, 1), c.call(0, 0, 1), MeshKit.tint(col, -0.05), -fwd)
	b.quad(c.call(0, 0, 1), c.call(1, 0, 1), c.call(1, 1, 1), c.call(0, 1, 1), MeshKit.tint(col, -0.08), side)
	b.quad(c.call(0, 0, 0), c.call(1, 0, 0), c.call(1, 1, 0), c.call(0, 1, 0), MeshKit.tint(col, -0.08), -side)

func _house(b: MeshKit.Builder, pos: Vector3, ang: float, r: RandomNumberGenerator, pid: String) -> void:
	var w: float = r.randf_range(3.6, 5.2)
	var d: float = r.randf_range(3.2, 4.4)
	var h: float = r.randf_range(2.6, 3.4)
	var fwd: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
	var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)
	var wall: Color = MeshKit.PAL["plaster"] if r.randf() < 0.6 else Color(0.78, 0.86, 0.88)
	_oriented_box(b, pos + Vector3(0.0, h * 0.5, 0.0), fwd, side, Vector3(w, h, d), wall)
	var roof_c: Color = MeshKit.PAL["terracotta"] if pid != "kettle_cove" else Color(0.72, 0.42, 0.24)
	var ridge: Vector3 = pos + Vector3(0.0, h + 1.5, 0.0)
	var e0: Vector3 = ridge + fwd * (w * 0.5 + 0.35)
	var e1: Vector3 = ridge - fwd * (w * 0.5 + 0.35)
	var s0: Vector3 = pos + Vector3(0.0, h, 0.0) + side * (d * 0.5 + 0.35)
	var s1: Vector3 = pos + Vector3(0.0, h, 0.0) - side * (d * 0.5 + 0.35)
	# four sloped roof panels
	b.quad(s0 + fwd * (w * 0.5 + 0.35), s0 - fwd * (w * 0.5 + 0.35), e1, e0, roof_c, Vector3.UP + side)
	b.quad(s1 - fwd * (w * 0.5 + 0.35), s1 + fwd * (w * 0.5 + 0.35), e0, e1, MeshKit.tint(roof_c, -0.07), Vector3.UP - side)
	b.tri(s0 + fwd * (w * 0.5 + 0.35), e0, s1 + fwd * (w * 0.5 + 0.35), MeshKit.tint(roof_c, -0.03), fwd + Vector3.UP)
	b.tri(s1 - fwd * (w * 0.5 + 0.35), e1, s0 - fwd * (w * 0.5 + 0.35), MeshKit.tint(roof_c, -0.03), -fwd + Vector3.UP)
	# door + window blocks
	b.box(pos + fwd * (w * 0.5 + 0.02) + Vector3(0.0, 0.9, 0.0), Vector3(0.1, 1.6, 0.9), MeshKit.PAL["wood_dark"])
	b.box(pos + side * (d * 0.5 + 0.02) + Vector3(0.0, 1.7, 0.0) + fwd * 0.6, Vector3(0.9, 0.8, 0.1), Color(0.95, 0.78, 0.4))
	# chimney
	b.box(ridge + fwd * 0.4 + Vector3(0.0, 0.2, 0.3), Vector3(0.5, 1.0, 0.5), MeshKit.PAL["rock_dark"])

func _lighthouse(b: MeshKit.Builder, lb: MeshKit.Builder, base: Vector3, root: Node3D) -> void:
	var seg_h: float = 5.0
	for i in range(5):
		var r0: float = 3.1 - 0.34 * float(i)
		var r1: float = 3.1 - 0.34 * float(i + 1)
		var col: Color = MeshKit.PAL["white"] if i % 2 == 0 else MeshKit.PAL["red"]
		b.frustum(base + Vector3(0.0, seg_h * float(i), 0.0), r0, r1, seg_h, 10, col, MeshKit.tint(col, 0.03))
	var top: Vector3 = base + Vector3(0.0, seg_h * 5.0, 0.0)
	b.frustum(top, 2.5, 2.3, 0.7, 10, MeshKit.PAL["iron"])
	b.frustum(top + Vector3(0.0, 0.7, 0.0), 1.55, 1.55, 3.0, 10, Color(0.75, 0.88, 0.92))
	b.frustum(top + Vector3(0.0, 3.7, 0.0), 2.2, 0.0, 2.0, 10, MeshKit.PAL["red"])
	lb.blob(top + Vector3(0.0, 2.2, 0.0), 1.0, 12, Color(1.0, 0.92, 0.6), 1.0, 8, 0.03)
	var beam: Node3D = Node3D.new()
	beam.position = top + Vector3(0.0, 2.2, 0.0)
	root.add_child(beam)
	var bm: MeshKit.Builder = MeshKit.Builder.new()
	var len: float = 220.0
	bm.tri(Vector3.ZERO, Vector3(len, 4.0, -14.0), Vector3(len, 4.0, 14.0), Color(1.0, 0.92, 0.65, 0.28), Vector3.UP)
	bm.tri(Vector3.ZERO, Vector3(len, -4.0, 14.0), Vector3(len, -4.0, -14.0), Color(1.0, 0.92, 0.65, 0.28), Vector3.UP)
	var bmi: MeshInstance3D = MeshKit.instance(bm, MeshKit.mat_glow())
	beam.add_child(bmi)
	var bm2: MeshKit.Builder = MeshKit.Builder.new()
	bm2.tri(Vector3.ZERO, Vector3(-len, 4.0, 14.0), Vector3(-len, 4.0, -14.0), Color(1.0, 0.92, 0.65, 0.28), Vector3.UP)
	bm2.tri(Vector3.ZERO, Vector3(-len, -4.0, -14.0), Vector3(-len, -4.0, 14.0), Color(1.0, 0.92, 0.65, 0.28), Vector3.UP)
	beam.add_child(MeshKit.instance(bm2, MeshKit.mat_glow()))
	beam.visible = false
	highspire_beam = beam

func _build_stack(st: Dictionary) -> void:
	var p: Vector2 = st["pos"]
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var r: float = st["r"]
	var h: float = st["h"]
	var sd: int = int(st["seed"])
	b.rock(Vector3(0.0, -3.0, 0.0), r * 1.2, h + 3.0, 7, sd, MeshKit.PAL["rock_dark"], MeshKit.tint(MeshKit.PAL["rock"], 0.04), 1.0)
	b.frustum(Vector3(0.0, h * 0.78, 0.0), r * 0.45, r * 0.3, 1.2, 6, MeshKit.PAL["moss"], MeshKit.tint(MeshKit.PAL["moss"], 0.08), 0.4)
	var mi: MeshInstance3D = MeshKit.instance(b)
	mi.position = Vector3(p.x, 0.0, p.y)
	islands_root.add_child(mi)

func _build_wreck(wr: Dictionary) -> void:
	var p: Vector2 = wr["pos"]
	var root: Node3D = Node3D.new()
	root.position = Vector3(p.x, 0.0, p.y)
	root.rotation.y = float(int(wr["seed"]) % 628) / 100.0
	islands_root.add_child(root)
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var dark: Color = Color(0.30, 0.22, 0.17)
	var mid: Color = Color(0.40, 0.30, 0.22)
	# half-sunk hull ribs and planks
	for i in range(7):
		var x: float = -4.2 + 1.4 * float(i)
		var ph: float = 2.6 - absf(x) * 0.28
		b.tube(Vector3(x, -1.0, -2.0), Vector3(x + 0.2, ph, -2.6), 0.14, 0.10, 4, dark)
		b.tube(Vector3(x, -1.0, 2.0), Vector3(x - 0.2, ph * 0.8, 2.6), 0.14, 0.10, 4, dark)
	for i in range(5):
		var y: float = -0.2 + 0.55 * float(i)
		b.box(Vector3(0.0, y, -2.35), Vector3(7.5 - 0.9 * float(i), 0.18, 0.12), mid)
	b.box(Vector3(0.0, -0.1, 0.0), Vector3(7.0, 0.5, 4.2), Color(0.22, 0.17, 0.14))
	# broken mast and a tilted yard
	b.tube(Vector3(-0.5, 0.0, 0.0), Vector3(1.4, 6.5, 0.8), 0.22, 0.14, 5, dark)
	b.tube(Vector3(1.0, 5.2, 0.6), Vector3(4.2, 4.0, -1.4), 0.08, 0.06, 4, dark)
	b.tri(Vector3(1.0, 4.9, 0.6), Vector3(3.2, 4.3, -0.8), Vector3(1.5, 2.4, 0.5), Color(0.82, 0.78, 0.66), Vector3.UP)
	b.blob(Vector3(-3.8, 0.5, 1.5), 1.1, int(wr["seed"]), Color(0.40, 0.46, 0.34), 0.6, 6, 0.2)
	root.add_child(MeshKit.instance(b))
	# salvage chest: brass strongbox with a lamp
	var cb: MeshKit.Builder = MeshKit.Builder.new()
	cb.box(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.7, 0.7), MeshKit.PAL["wood_dark"])
	cb.box(Vector3(0.0, 0.0, 0.0), Vector3(1.04, 0.14, 0.74), MeshKit.PAL["brass"])
	cb.box(Vector3(0.0, 0.18, 0.37), Vector3(0.18, 0.2, 0.06), MeshKit.PAL["brass"])
	var chest: MeshInstance3D = MeshKit.instance(cb)
	chest.position = Vector3(0.0, 1.0, 0.0)
	root.add_child(chest)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.0, 2.2, 0.0)
	lamp.light_color = Color(1.0, 0.8, 0.45)
	lamp.omni_range = 12.0
	lamp.light_energy = 0.9
	root.add_child(lamp)
	var halo: MeshInstance3D = MeshInstance3D.new()
	var hb: MeshKit.Builder = MeshKit.Builder.new()
	hb.blob(Vector3.ZERO, 0.28, 3, Color(1.0, 0.82, 0.4), 1.0, 6, 0.05)
	halo.mesh = hb.build()
	halo.material_override = MeshKit.mat_unlit()
	halo.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(halo)
	wreck_nodes.append({"root": root, "chest": chest, "lamp": lamp, "halo": halo})
	# crabs
	for cr in wr["crabs"]:
		var cn: Node3D = _make_crab()
		islands_root.add_child(cn)
		var cp: Vector2 = cr["pos"]
		cn.position = Vector3(cp.x, 0.4, cp.y)
		crab_nodes.append({"node": cn, "ref": cr})

func _make_crab() -> Node3D:
	var n: Node3D = Node3D.new()
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var shell: Color = Color(0.78, 0.30, 0.22)
	b.blob(Vector3(0.0, 0.0, 0.0), 1.15, 21, shell, 0.55, 8, 0.1)
	for sgn in [-1.0, 1.0]:
		# claw arms
		b.tube(Vector3(0.9, 0.1, 0.5 * float(sgn)), Vector3(2.0, 0.3, 1.1 * float(sgn)), 0.2, 0.16, 5, shell)
		b.blob(Vector3(2.35, 0.3, 1.2 * float(sgn)), 0.55, 33, MeshKit.tint(shell, 0.05), 0.6, 6, 0.1)
		b.tri(Vector3(2.7, 0.35, 1.0 * float(sgn)), Vector3(3.3, 0.55, 1.3 * float(sgn)), Vector3(2.7, 0.25, 1.5 * float(sgn)), Color(0.95, 0.9, 0.8), Vector3.UP)
		for i in range(3):
			var z: float = (0.4 + 0.35 * float(i)) * float(sgn)
			b.tube(Vector3(-0.3 + 0.5 * float(i) - 0.5, 0.0, z), Vector3(-0.5 + 0.5 * float(i) - 0.5, -0.5, z * 2.2), 0.09, 0.06, 4, MeshKit.tint(shell, -0.1))
	b.blob(Vector3(1.2, 0.55, 0.35), 0.16, 5, Color(0.05, 0.05, 0.05), 1.0, 5, 0.0)
	b.blob(Vector3(1.2, 0.55, -0.35), 0.16, 6, Color(0.05, 0.05, 0.05), 1.0, 5, 0.0)
	n.add_child(MeshKit.instance(b))
	return n

func _build_float(fl: Dictionary) -> void:
	var p: Vector2 = fl["pos"]
	var root: Node3D = Node3D.new()
	root.position = Vector3(p.x, 0.0, p.y)
	islands_root.add_child(root)
	var b: MeshKit.Builder = MeshKit.Builder.new()
	b.box(Vector3(0.0, 0.1, 0.0), Vector3(1.6, 0.5, 1.2), MeshKit.PAL["wood"])
	b.box(Vector3(0.0, 0.1, 0.0), Vector3(1.7, 0.12, 1.3), MeshKit.PAL["wood_dark"])
	b.blob(Vector3(-0.9, 0.2, 0.0), 0.55, 8, Color(0.92, 0.45, 0.16), 0.8, 7, 0.08)
	b.tube(Vector3(-0.9, 0.5, 0.0), Vector3(-0.9, 2.3, 0.0), 0.04, 0.03, 4, MeshKit.PAL["wood_dark"])
	b.tri(Vector3(-0.9, 2.3, 0.0), Vector3(0.3, 2.0, 0.0), Vector3(-0.9, 1.65, 0.0), MeshKit.PAL["red"], Vector3.BACK)
	b.tri(Vector3(-0.9, 2.3, 0.0), Vector3(-0.9, 1.65, 0.0), Vector3(0.3, 2.0, 0.0), MeshKit.PAL["red"], Vector3.FORWARD)
	root.add_child(MeshKit.instance(b))
	float_nodes.append({"root": root, "ref": fl})

func _build_weather_nodes() -> void:
	for i in range(4):
		var root: Node3D = Node3D.new()
		var cb: MeshKit.Builder = MeshKit.Builder.new()
		var r: RandomNumberGenerator = RandomNumberGenerator.new()
		r.seed = 500 + i
		for k in range(18):
			var a: float = r.randf_range(0.0, TAU)
			var rad: float = sqrt(r.randf_range(0.0, 1.0)) * 66.0
			var yy: float = r.randf_range(0.0, 1.0)
			cb.blob(Vector3(cos(a) * rad, yy * 20.0, sin(a) * rad), r.randf_range(15.0, 27.0), 600 + k + i * 20, Color(0.13, 0.17, 0.24).lerp(Color(0.40, 0.44, 0.50), yy * 0.6 + r.randf_range(0.0, 0.2)), 0.5, 7, 0.2)
		var cmi: MeshInstance3D = MeshKit.instance(cb)
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cmi)
		# rain curtain: thin streak quads in a MultiMesh
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var qb: MeshKit.Builder = MeshKit.Builder.new()
		qb.quad(Vector3(-0.03, 0.0, 0.0), Vector3(0.03, 0.0, 0.0), Vector3(0.03, 1.0, 0.0), Vector3(-0.03, 1.0, 0.0), Color(0.85, 0.92, 0.96, 0.55), Vector3.BACK)
		mm.mesh = qb.build()
		mm.instance_count = 170
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var rm: StandardMaterial3D = StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.vertex_color_use_as_albedo = true
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		rm.billboard_keep_scale = true
		mmi.material_override = rm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 200.0
		root.add_child(mmi)
		root.visible = false
		add_child(root)
		squall_nodes.append({"root": root, "cloud": cmi, "rain": mm, "rseed": r.randi()})
	# fog banks
	for i in range(3):
		var froot: Node3D = Node3D.new()
		var fb: MeshKit.Builder = MeshKit.Builder.new()
		var fr: RandomNumberGenerator = RandomNumberGenerator.new()
		fr.seed = 900 + i
		for k in range(22):
			var a2: float = fr.randf_range(0.0, TAU)
			var rad2: float = sqrt(fr.randf_range(0.0, 1.0)) * 50.0
			fb.blob(Vector3(cos(a2) * rad2, fr.randf_range(1.0, 7.0), sin(a2) * rad2), fr.randf_range(11.0, 18.0), 1000 + k + i * 30, Color(0.92, 0.94, 0.95, 0.40), 0.45, 7, 0.16)
		var fmi: MeshInstance3D = MeshKit.instance(fb, MeshKit.mat_alpha())
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		froot.add_child(fmi)
		froot.visible = false
		add_child(froot)
		fog_nodes.append(froot)

func _build_gulls() -> void:
	for i in range(7):
		var g: Node3D = Node3D.new()
		var wl: Node3D = Node3D.new()
		var wr: Node3D = Node3D.new()
		var gb: MeshKit.Builder = MeshKit.Builder.new()
		gb.tri(Vector3(0.0, 0.0, 0.0), Vector3(-0.3, 0.0, 1.5), Vector3(0.5, 0.0, 0.3), Color(0.97, 0.97, 0.97), Vector3.UP)
		wl.add_child(MeshKit.instance(gb, MeshKit.mat_unlit()))
		var gb2: MeshKit.Builder = MeshKit.Builder.new()
		gb2.tri(Vector3(0.0, 0.0, 0.0), Vector3(0.5, 0.0, -0.3), Vector3(-0.3, 0.0, -1.5), Color(0.97, 0.97, 0.97), Vector3.UP)
		wr.add_child(MeshKit.instance(gb2, MeshKit.mat_unlit()))
		var body: MeshKit.Builder = MeshKit.Builder.new()
		body.blob(Vector3.ZERO, 0.22, 77 + i, Color(0.97, 0.97, 0.97), 0.7, 5, 0.05)
		body.tri(Vector3(0.18, 0.0, 0.0), Vector3(0.62, -0.05, 0.0), Vector3(0.18, 0.05, 0.06), Color(0.95, 0.65, 0.2), Vector3.UP)
		g.add_child(MeshKit.instance(body, MeshKit.mat_unlit()))
		g.add_child(wl)
		g.add_child(wr)
		add_child(g)
		var ctr: Vector2 = Vector2.ZERO
		if world.has("islands") and world["islands"].size() > 0:
			var isl: Dictionary = world["islands"][(i * 3) % world["islands"].size()]
			ctr = isl["pos"]
		gulls.append({"node": g, "wl": wl, "wr": wr, "ctr": ctr, "rad": 30.0 + 11.0 * float(i % 4), "ph": float(i) * 1.7, "h": 14.0 + 3.0 * float(i % 3), "spd": 0.22 + 0.04 * float(i % 3)})

func _build_flare_beam() -> void:
	flare_beam = MeshInstance3D.new()
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var h: float = 90.0
	b.quad(Vector3(-1.4, 0.0, 0.0), Vector3(1.4, 0.0, 0.0), Vector3(0.5, h, 0.0), Vector3(-0.5, h, 0.0), Color(1.0, 0.45, 0.3, 0.55), Vector3.BACK)
	b.quad(Vector3(0.0, 0.0, -1.4), Vector3(0.0, 0.0, 1.4), Vector3(0.0, h, 0.5), Vector3(0.0, h, -0.5), Color(1.0, 0.45, 0.3, 0.55), Vector3.RIGHT)
	flare_beam.mesh = b.build()
	flare_beam.material_override = MeshKit.mat_glow()
	flare_beam.visible = false
	add_child(flare_beam)
	flare_light = OmniLight3D.new()
	flare_light.light_color = Color(1.0, 0.4, 0.3)
	flare_light.omni_range = 90.0
	flare_light.light_energy = 0.0
	add_child(flare_light)

# ------------------------------------------------------------------ per-frame update

func choose_mood(sim) -> String:
	if mood_override != "":
		return mood_override
	return String(Rules.SEASONS[sim.season_idx]["id"])

func update_frame(dt: float, sim) -> void:
	anim_t += dt
	var wdir: float = sim.wind_dir_now
	wind_dir_v = Vector2.from_angle(wdir)
	wind_spd = sim.wind_spd_now
	wave_amp = 0.12 + 0.035 * wind_spd
	squall_cache.clear()
	var active: bool = sim.mode != "port"
	if active:
		for s in sim.squalls:
			var sp: Vector2 = s["pos"]
			squall_cache.append(Vector4(sp.x, sp.y, float(s["r"]), float(s["str"])))
	# mood
	var mname: String = choose_mood(sim)
	var target: Dictionary = MOODS[mname]
	mood_name = mname
	var boat_sk: float = 0.0
	if active:
		boat_sk = sim.squall_k(sim.pos)
	fog_amt = lerpf(fog_amt, 1.0 if (sim.in_fog and active) else 0.0, clampf(dt * 1.2, 0.0, 1.0))
	_apply_mood(target, clampf(dt * 0.8, 0.0, 1.0))
	if boat_sk > 0.05:
		var dark: float = clampf(boat_sk, 0.0, 1.0)
		env.ambient_light_energy = float(mood_cur["amb_e"]) * (1.0 - 0.35 * dark)
		sun.light_energy = float(mood_cur["sun_e"]) * (1.0 - 0.6 * dark) * (1.0 + flash * 2.5)
	# lightning in squalls
	flash = maxf(0.0, flash - dt * 3.0)
	if boat_sk > 0.35:
		flash_t -= dt
		if flash_t <= 0.0:
			flash = 1.0
			flash_t = rng.randf_range(4.0, 9.0)
	# water uniforms
	var fp: Vector2 = Vector2(cam.global_position.x, cam.global_position.z)
	fp = sim.pos
	focus_pos = fp
	var snap: float = 3.0
	near_mi.position = Vector3(roundf(fp.x / snap) * snap, 0.0, roundf(fp.y / snap) * snap)
	far_mi.position = Vector3(fp.x, -0.06, fp.y)
	_both("time_s", anim_t)
	_both("wind_dir", wind_dir_v)
	_both("wind_speed", wind_spd)
	near_mat.set_shader_parameter("wave_amp", wave_amp)
	far_mat.set_shader_parameter("wave_amp", wave_amp)
	_both("focus_xz", fp)
	var sq_names: Array = ["squall0", "squall1", "squall2", "squall3"]
	for i in range(4):
		var v: Vector4 = Vector4(0.0, 0.0, 1.0, 0.0)
		if i < squall_cache.size():
			v = squall_cache[i]
		_both(sq_names[i], v)
	_update_squalls(dt, sim, active)
	_update_fogs(sim, active)
	_update_hazards(dt, sim)
	_update_beacons(sim)
	_update_gulls(sim, boat_sk)

func _update_squalls(dt: float, sim, active: bool) -> void:
	for i in range(squall_nodes.size()):
		var sn: Dictionary = squall_nodes[i]
		var root: Node3D = sn["root"]
		if not active or i >= sim.squalls.size():
			root.visible = false
			continue
		var s: Dictionary = sim.squalls[i]
		var sp: Vector2 = s["pos"]
		var r: float = float(s["r"])
		root.visible = true
		root.position = Vector3(sp.x, 0.0, sp.y)
		var cl: MeshInstance3D = sn["cloud"]
		cl.position = Vector3(0.0, 22.0 * r / 80.0, 0.0)
		cl.scale = Vector3.ONE * (r / 80.0)
		cl.rotation.y = anim_t * 0.02 + float(i)
		var mm: MultiMesh = sn["rain"]
		var rr: RandomNumberGenerator = RandomNumberGenerator.new()
		rr.seed = int(sn["rseed"])
		for k in range(mm.instance_count):
			var a: float = rr.randf_range(0.0, TAU)
			var rad: float = sqrt(rr.randf_range(0.0, 1.0)) * r * 0.78
			var ph: float = rr.randf()
			var yy: float = 26.0 * (1.0 - fposmod(ph + anim_t * 1.15, 1.0))
			var len: float = 3.2 + rr.randf() * 2.0
			var tr: Transform3D = Transform3D(Basis().scaled(Vector3(1.0, len, 1.0)), Vector3(cos(a) * rad, yy, sin(a) * rad))
			mm.set_instance_transform(k, tr)
			mm.set_instance_color(k, Color(1.0, 1.0, 1.0, 0.8))

func _update_fogs(sim, active: bool) -> void:
	for i in range(fog_nodes.size()):
		var n: Node3D = fog_nodes[i]
		if not active or i >= sim.fogs.size():
			n.visible = false
			continue
		var f: Dictionary = sim.fogs[i]
		var fp: Vector2 = f["pos"]
		n.visible = true
		n.position = Vector3(fp.x, 0.0, fp.y)
		n.scale = Vector3.ONE * (float(f["r"]) / 52.0)
		n.rotation.y = anim_t * 0.01 * float(i + 1)

func _update_hazards(dt: float, sim) -> void:
	# wrecks and chests
	for i in range(wreck_nodes.size()):
		var wn: Dictionary = wreck_nodes[i]
		var wr: Dictionary = sim.world["wrecks"][i]
		var looted: bool = bool(wr["looted"])
		var chest: MeshInstance3D = wn["chest"]
		chest.visible = not looted
		(wn["lamp"] as OmniLight3D).visible = not looted
		(wn["halo"] as MeshInstance3D).visible = not looted
		chest.position.y = 1.0 + 0.2 * sin(anim_t * 1.6 + float(i))
		chest.rotation.y = anim_t * 0.5
		var prog: float = float(wr["progress"])
		if prog > 0.0:
			chest.position.y += prog * 4.0
	# crabs
	for cn in crab_nodes:
		var ref: Dictionary = cn["ref"]
		var n: Node3D = cn["node"]
		var cp: Vector2 = ref["pos"]
		var sp: Vector2 = Vector2(cp.x, cp.y)
		n.position = Vector3(sp.x, 0.45, sp.y)
		var to_boat: Vector2 = sim.pos - sp
		n.rotation.y = -to_boat.angle()
		var s: float = 1.0
		if bool(ref["tele"]):
			s = 1.0 + 0.25 * sin(anim_t * 30.0)
		n.scale = Vector3(s, s, s)
		n.position.y = 0.45 + (0.35 if bool(ref["tele"]) else 0.0)
	# floats
	for fn in float_nodes:
		var fref: Dictionary = fn["ref"]
		var r: Node3D = fn["root"]
		r.visible = not bool(fref["taken"])
		var fpos: Vector2 = fref["pos"]
		var hh: float = wave_height(fpos.x, fpos.y)
		r.position = Vector3(fpos.x, hh + 0.2, fpos.y)
		r.rotation.z = 0.12 * sin(anim_t * 1.3 + fpos.x)
		r.rotation.x = 0.1 * sin(anim_t * 1.1 + fpos.y)
		var pr: float = float(fref["progress"])
		if pr > 0.0:
			r.position.y += pr * 3.0
	# ghost-logs
	while log_nodes.size() < sim.logs.size():
		log_nodes.append(_make_log())
	for i in range(log_nodes.size()):
		var ln: Node3D = log_nodes[i]
		if i >= sim.logs.size() or sim.mode == "port":
			ln.visible = false
			continue
		var lg: Dictionary = sim.logs[i]
		var lp: Vector2 = lg["pos"]
		ln.visible = true
		var sc: float = float(lg["len"]) / 6.0
		ln.scale = Vector3(sc, 1.0, 1.0)
		ln.position = Vector3(lp.x, wave_height(lp.x, lp.y) - 0.1, lp.y)
		ln.rotation = Vector3(0.1 * sin(anim_t * 1.7 + float(i)), -float(lg["ang"]), 0.12 * sin(anim_t * 1.3 + float(i) * 2.0))
	# whirlpool uniforms stay static; pier beacon flare
	var dests: Array = sim._destinations() if sim.mode == "voyage" else []
	if flare_beam != null:
		var on: bool = sim.mode == "voyage" and sim.flare_t > 0.0 and dests.size() > 0
		flare_beam.visible = on
		flare_light.light_energy = 0.0
		if on:
			var bp: Vector2 = world["ports"][dests[0]]["berth"]
			flare_beam.position = Vector3(bp.x, 0.0, bp.y)
			flare_beam.rotation.y = anim_t * 0.4
			flare_light.position = Vector3(bp.x, 12.0, bp.y)
			flare_light.light_energy = 2.0 + sin(anim_t * 12.0) * 0.3

func _make_log() -> Node3D:
	var n: Node3D = Node3D.new()
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var wood: Color = Color(0.34, 0.36, 0.30)
	b.tube(Vector3(-3.0, 0.0, 0.0), Vector3(3.0, 0.0, 0.0), 0.42, 0.34, 6, wood)
	b.tube(Vector3(-1.0, 0.3, 0.0), Vector3(0.0, 1.1, 0.4), 0.12, 0.06, 4, wood)
	b.tube(Vector3(1.2, 0.3, 0.0), Vector3(1.9, 0.9, -0.4), 0.1, 0.05, 4, wood)
	b.blob(Vector3(-0.4, 0.3, 0.1), 0.42, 4, Color(0.30, 0.50, 0.38), 0.4, 6, 0.2)
	b.blob(Vector3(2.0, 0.25, 0.0), 0.3, 5, Color(0.30, 0.50, 0.38), 0.4, 6, 0.2)
	n.add_child(MeshKit.instance(b))
	var gb: MeshKit.Builder = MeshKit.Builder.new()
	gb.blob(Vector3(2.9, 0.15, 0.0), 0.18, 6, Color(0.55, 1.0, 0.95), 1.0, 5, 0.0)
	n.add_child(MeshKit.instance(gb, MeshKit.mat_unlit()))
	add_child(n)
	return n

func _update_beacons(sim) -> void:
	for pid in beacon_orbs.keys():
		var orb: MeshInstance3D = beacon_orbs[pid]
		var ol: OmniLight3D = beacon_lights[pid]
		var dests: Array = sim._destinations() if sim.mode == "voyage" else []
		var is_dest: bool = dests.has(pid)
		var pulse: float = 0.5 + 0.5 * sin(anim_t * 3.0)
		var s: float = 1.0 + (0.5 * pulse if is_dest else 0.0)
		orb.scale = Vector3(s, s, s)
		ol.light_energy = 0.7 + (1.3 * pulse if is_dest else 0.0)
	if highspire_beam != null:
		highspire_beam.visible = sim.beacons_lit >= 1
		highspire_beam.rotation.y = anim_t * 0.7

func _update_gulls(sim, boat_sk: float) -> void:
	for g in gulls:
		var n: Node3D = g["node"]
		var vis: bool = (boat_sk < 0.2 and mood_name == "calm") or mood_name == "dusk"
		n.visible = vis
		if not vis:
			continue
		var a: float = anim_t * float(g["spd"]) + float(g["ph"])
		var c: Vector2 = g["ctr"]
		var rad: float = g["rad"]
		var p: Vector3 = Vector3(c.x + cos(a) * rad, float(g["h"]) + sin(a * 1.7) * 2.0, c.y + sin(a) * rad)
		n.position = p
		n.rotation.y = -(a + PI * 0.5)
		n.rotation.x = -0.35
		var flap: float = sin(anim_t * 5.0 + float(g["ph"]) * 3.0) * 0.5
		(g["wl"] as Node3D).rotation.x = flap
		(g["wr"] as Node3D).rotation.x = -flap

# ------------------------------------------------------------------ camera

func update_camera(dt: float, sim, mode: String, shake_add: float = 0.0) -> void:
	cam_shake = maxf(0.0, cam_shake - dt * 2.4) + shake_add
	var boat: Vector3 = Vector3(sim.pos.x, 1.0, sim.pos.y)
	if cam_mode == "free":
		cam.global_position = cam_free_pos
		cam.look_at(cam_free_look, Vector3.UP)
		cam.fov = cam_free_fov
		return
	if mode == "orbit" or cam_mode == "orbit":
		cam_orbit_t += dt * 0.10
		var pt: Dictionary = sim.port()
		var pd: Vector2 = pt["dir"]
		var pp: Vector2 = pt["perp"]
		var out_v: Vector2 = (pp * 1.0 + pd * 0.55).normalized()
		var base_a: float = out_v.angle()
		var ang: float = base_a + sin(cam_orbit_t) * 0.55
		var dist: float = 17.0 * cam_dist_scale
		var tp: Vector3 = boat + Vector3(cos(ang) * dist, 5.0, sin(ang) * dist)
		cam_pos = cam_pos.lerp(tp, clampf(dt * 2.0, 0.0, 1.0))
		cam.global_position = cam_pos + _shake_v()
		cam.look_at(boat + Vector3(0.0, 2.0, 0.0), Vector3.UP)
		var rv: Vector3 = cam.global_transform.basis.x
		cam.look_at(boat + Vector3(0.0, 2.0, 0.0) - rv * orbit_shift, Vector3.UP)
		cam.fov = 58.0
		return
	# chase: sits behind the stern, lagging the heading a little so turns read
	var target_yaw: float = sim.hdg
	cam_yaw = lerp_angle(cam_yaw, target_yaw, clampf(dt * 1.8, 0.0, 1.0))
	var back: Vector3 = Vector3(cos(cam_yaw), 0.0, sin(cam_yaw))
	var dist2: float = (12.5 + sim.speed * 0.25) * cam_dist_scale
	var tp2: Vector3 = boat - back * dist2 + Vector3(0.0, 5.0 * cam_dist_scale, 0.0)
	cam_pos = cam_pos.lerp(tp2, clampf(dt * 4.0, 0.0, 1.0))
	var hmin: float = wave_height(cam_pos.x, cam_pos.z) + 1.4
	if cam_pos.y < hmin:
		cam_pos.y = hmin
	cam.global_position = cam_pos + _shake_v()
	var look: Vector3 = boat + back * (6.0 + cam_look_ahead) + Vector3(0.0, 1.6, 0.0)
	cam.look_at(look, Vector3.UP)
	cam.rotate_object_local(Vector3(0.0, 0.0, 1.0), deg_to_rad(-sim.heel * 0.22))
	cam.fov = 62.0 + clampf(sim.speed * 0.5, 0.0, 4.0)

func _shake_v() -> Vector3:
	if cam_shake < 0.01:
		return Vector3.ZERO
	return Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * cam_shake * 0.22

func snap_camera(sim) -> void:
	cam_yaw = sim.hdg
	var back: Vector3 = Vector3(cos(cam_yaw), 0.0, sin(cam_yaw))
	cam_pos = Vector3(sim.pos.x, 1.0, sim.pos.y) - back * 13.5 + Vector3(0.0, 5.6, 0.0)
