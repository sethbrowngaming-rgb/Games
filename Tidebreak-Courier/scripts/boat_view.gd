extends Node3D
## The skiff. Every upgrade, crate, leech and lantern is physically attached to this one boat.

const MeshKit = preload("res://scripts/meshkit.gd")
const Rules = preload("res://scripts/rules.gd")

var wave_h: Callable = Callable()
var tilt: Node3D
var mast_node: Node3D
var boom_pivot: Node3D
var sail_mi: MeshInstance3D
var ribbon_pivot: Node3D
var ribbon_mi: MeshInstance3D
var cargo_root: Node3D
var water_mi: MeshInstance3D
var rudder_node: Node3D
var lamp_light: OmniLight3D
var lamp_mi: MeshInstance3D
var plates_node: Node3D
var lantern_node: Node3D
var leech_node: Node3D
var crate_sig: String = ""
var up_sig: String = ""
var t_anim: float = 0.0
var spray_request: float = 0.0
var storm_sail: bool = false

const XS: Array = [-2.4, -1.6, -0.5, 0.7, 1.8, 2.7]
const HW: Array = [0.62, 0.84, 0.95, 0.86, 0.56, 0.04]
const KY: Array = [-0.30, -0.46, -0.52, -0.46, -0.30, 0.0]
const DY: Array = [0.52, 0.44, 0.40, 0.43, 0.58, 0.82]

func _ready() -> void:
	tilt = Node3D.new()
	add_child(tilt)
	_build_hull()
	_build_rig()
	_build_misc()

func _stations(inset: float, lift: float) -> Array:
	var st: Array = []
	for i in range(XS.size()):
		var x: float = XS[i]
		var w: float = maxf(0.02, float(HW[i]) - inset)
		var k: float = float(KY[i]) + lift
		var d: float = float(DY[i]) - (0.0 if inset == 0.0 else 0.03)
		st.append([Vector3(x, d, -w), Vector3(x, k + (d - k) * 0.30, -w * 0.72), Vector3(x, k, 0.0), Vector3(x, k + (d - k) * 0.30, w * 0.72), Vector3(x, d, w)])
	return st

func _build_hull() -> void:
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var outer: Array = _stations(0.0, 0.0)
	var inner: Array = _stations(0.10, 0.12)
	var stripe: Color = MeshKit.PAL["terracotta"]
	for i in range(outer.size() - 1):
		for j in range(4):
			var a0: Vector3 = outer[i][j]
			var a1: Vector3 = outer[i][j + 1]
			var b1: Vector3 = outer[i + 1][j + 1]
			var b0: Vector3 = outer[i + 1][j]
			var mid: Vector3 = (a0 + a1 + b1 + b0) * 0.25
			var hint: Vector3 = Vector3(0.0, mid.y - 0.15, mid.z)
			var base: Color = MeshKit.PAL["wood"]
			if j == 0 or j == 3:
				base = stripe if i % 2 == 0 else MeshKit.tint(stripe, -0.05)
			elif j == 2 or j == 1:
				base = MeshKit.tint(base, -0.04 * float(i % 2))
			b.quad(a0, a1, b1, b0, base, hint)
			var ia0: Vector3 = inner[i][j]
			var ia1: Vector3 = inner[i][j + 1]
			var ib1: Vector3 = inner[i + 1][j + 1]
			var ib0: Vector3 = inner[i + 1][j]
			b.quad(ia0, ia1, ib1, ib0, MeshKit.PAL["wood_light"] if (i + j) % 2 == 0 else MeshKit.tint(MeshKit.PAL["wood_light"], -0.06), -hint)
	# rim
	for i in range(outer.size() - 1):
		for side in [0, 4]:
			b.quad(outer[i][side], outer[i + 1][side], inner[i + 1][side], inner[i][side], MeshKit.PAL["wood_dark"], Vector3.UP)
	# transom and foredeck
	var c0: Vector3 = Vector3(XS[0], 0.0, 0.0)
	for j in range(4):
		b.tri(c0, outer[0][j], outer[0][j + 1], MeshKit.PAL["wood_dark"], Vector3.LEFT)
	b.quad(outer[4][0], outer[4][4], outer[5][4], outer[5][0], MeshKit.PAL["wood_light"], Vector3.UP)
	b.quad(outer[0][0], outer[0][4], outer[1][4], outer[1][0], MeshKit.PAL["wood_light"], Vector3.UP)
	# thwarts and keel strip
	b.box(Vector3(-0.55, 0.22, 0.0), Vector3(0.16, 0.07, 1.5), MeshKit.PAL["wood_dark"])
	b.box(Vector3(1.15, 0.26, 0.0), Vector3(0.16, 0.07, 1.1), MeshKit.PAL["wood_dark"])
	b.box(Vector3(0.0, -0.55, 0.0), Vector3(5.0, 0.07, 0.14), MeshKit.PAL["wood_dark"])
	# bow cleat and stern post
	b.box(Vector3(2.45, 0.9, 0.0), Vector3(0.12, 0.16, 0.12), MeshKit.PAL["brass"])
	b.box(Vector3(-2.4, 0.78, 0.0), Vector3(0.1, 0.55, 0.1), MeshKit.PAL["wood_dark"])
	var mi: MeshInstance3D = MeshKit.instance(b)
	mi.name = "Hull"
	tilt.add_child(mi)

func _build_rig() -> void:
	mast_node = Node3D.new()
	mast_node.position = Vector3(0.7, 0.05, 0.0)
	tilt.add_child(mast_node)
	var mb: MeshKit.Builder = MeshKit.Builder.new()
	mb.tube(Vector3(0.0, -0.4, 0.0), Vector3(0.0, 4.4, 0.0), 0.075, 0.045, 6, MeshKit.PAL["wood_dark"])
	mb.box(Vector3(0.0, 4.5, 0.0), Vector3(0.14, 0.12, 0.14), MeshKit.PAL["brass"])
	mb.tube(Vector3(0.0, 2.6, 0.0), Vector3(1.9, 0.15, 0.0), 0.02, 0.02, 4, MeshKit.PAL["wood_dark"])
	mb.tube(Vector3(0.0, 2.6, 0.0), Vector3(-2.2, 0.1, 0.0), 0.02, 0.02, 4, MeshKit.PAL["wood_dark"])
	mast_node.add_child(MeshKit.instance(mb))
	boom_pivot = Node3D.new()
	boom_pivot.position = Vector3(0.0, 0.85, 0.0)
	mast_node.add_child(boom_pivot)
	var bb: MeshKit.Builder = MeshKit.Builder.new()
	bb.tube(Vector3(0.0, 0.0, 0.0), Vector3(-2.75, 0.0, 0.0), 0.05, 0.045, 5, MeshKit.PAL["wood"])
	bb.box(Vector3(-2.75, 0.0, 0.0), Vector3(0.1, 0.1, 0.1), MeshKit.PAL["brass"])
	boom_pivot.add_child(MeshKit.instance(bb))
	sail_mi = MeshInstance3D.new()
	sail_mi.material_override = MeshKit.mat_lit()
	boom_pivot.add_child(sail_mi)
	ribbon_pivot = Node3D.new()
	ribbon_pivot.position = Vector3(0.0, 4.5, 0.0)
	mast_node.add_child(ribbon_pivot)
	ribbon_mi = MeshInstance3D.new()
	ribbon_mi.material_override = MeshKit.mat_unlit()
	ribbon_pivot.add_child(ribbon_mi)
	_update_sail(0.0, "drawing", 0.0)
	_update_ribbon(0.0, 0.0)

func _build_misc() -> void:
	cargo_root = Node3D.new()
	tilt.add_child(cargo_root)
	water_mi = MeshInstance3D.new()
	water_mi.material_override = MeshKit.mat_alpha()
	tilt.add_child(water_mi)
	rudder_node = Node3D.new()
	rudder_node.position = Vector3(-2.42, 0.0, 0.0)
	tilt.add_child(rudder_node)
	var rb: MeshKit.Builder = MeshKit.Builder.new()
	rb.box(Vector3(-0.05, -0.25, 0.0), Vector3(0.1, 0.65, 0.34), MeshKit.PAL["wood_dark"])
	rb.box(Vector3(-0.1, 0.65, 0.0), Vector3(0.9, 0.06, 0.07), MeshKit.PAL["wood_dark"])
	rudder_node.add_child(MeshKit.instance(rb))
	# stern lantern: the boat's own cargo-condition gauge
	var lb: MeshKit.Builder = MeshKit.Builder.new()
	lb.tube(Vector3(-2.35, 0.8, 0.45), Vector3(-2.35, 1.45, 0.45), 0.03, 0.03, 4, MeshKit.PAL["wood_dark"])
	lb.box(Vector3(-2.35, 1.5, 0.45), Vector3(0.22, 0.04, 0.22), MeshKit.PAL["iron"])
	tilt.add_child(MeshKit.instance(lb))
	var gb: MeshKit.Builder = MeshKit.Builder.new()
	gb.blob(Vector3(-2.35, 1.35, 0.45), 0.12, 3, Color(1.0, 0.9, 0.55), 1.2, 6, 0.05)
	lamp_mi = MeshKit.instance(gb, MeshKit.mat_unlit())
	tilt.add_child(lamp_mi)
	lamp_light = OmniLight3D.new()
	lamp_light.position = Vector3(-2.35, 1.35, 0.45)
	lamp_light.omni_range = 9.0
	lamp_light.light_energy = 0.9
	lamp_light.light_color = Color(1.0, 0.82, 0.5)
	tilt.add_child(lamp_light)
	plates_node = Node3D.new()
	tilt.add_child(plates_node)
	lantern_node = Node3D.new()
	tilt.add_child(lantern_node)
	leech_node = Node3D.new()
	tilt.add_child(leech_node)

func _update_sail(boom_deg: float, state: String, belly_amt: float) -> void:
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var s: float = 1.12 if storm_sail else 1.0
	var col: Color = Color(0.74, 0.68, 0.54) if storm_sail else MeshKit.PAL["canvas"]
	var a: Vector3 = Vector3(0.0, 0.08, 0.0)
	var top: Vector3 = Vector3(0.0, 3.35 * s, 0.0)
	var c: Vector3 = Vector3(-2.6 * s, 0.12, 0.0)
	var flutter: float = 0.0
	if state == "luffing" or state == "irons" or state == "backwinded":
		flutter = 0.22
	var side: float = signf(boom_deg) if absf(boom_deg) > 0.5 else 1.0
	var belly: float = side * belly_amt + sin(t_anim * 13.0) * flutter
	var m1: Vector3 = (a + top + c) / 3.0 + Vector3(0.0, 0.0, belly)
	var m2: Vector3 = Vector3(-1.3 * s, 0.35, belly * 0.4)
	var hint: Vector3 = Vector3(0.0, 0.0, side)
	b.tri(a, m1, top, col, hint)
	b.tri(top, m1, c, MeshKit.tint(col, -0.04), hint)
	b.tri(c, m1, a, MeshKit.tint(col, -0.07), hint)
	b.tri(a, m2, c, MeshKit.tint(col, -0.1), hint)
	# reef band and stitch stripe
	b.tri(Vector3(0.0, 1.5 * s, 0.0), m1 + Vector3(0.0, 0.0, 0.01), Vector3(-1.1 * s, 0.9, 0.0), MeshKit.PAL["terracotta"] if not storm_sail else Color(0.30, 0.38, 0.5), hint)
	sail_mi.mesh = b.build()

func _update_ribbon(rel_rad: float, strength: float) -> void:
	ribbon_pivot.rotation.y = -rel_rad
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var segs: int = 6
	var col_a: Color = Color(0.95, 0.35, 0.18)
	var col_b: Color = Color(1.0, 0.85, 0.3)
	var prev_c: Vector3 = Vector3.ZERO
	var prev_l: Vector3 = Vector3(0.0, 0.0, -0.05)
	var prev_r: Vector3 = Vector3(0.0, 0.0, 0.05)
	var length: float = 0.25 + 0.12 * clampf(strength, 0.0, 14.0)
	for i in range(1, segs + 1):
		var f: float = float(i) / float(segs)
		var x: float = length * f
		var flut: float = sin(t_anim * (8.0 + strength) - f * 6.0) * 0.12 * f * (0.4 + strength * 0.08)
		var yy: float = -0.25 * f * f * (1.2 - strength * 0.06) + sin(t_anim * 6.0 - f * 5.0) * 0.04 * f
		var cc: Vector3 = Vector3(x, yy, flut)
		var wd: float = 0.07 * (1.0 - f * 0.5)
		var l: Vector3 = cc + Vector3(0.0, 0.0, -wd)
		var r: Vector3 = cc + Vector3(0.0, 0.0, wd)
		b.quad(prev_l, prev_r, r, l, col_a.lerp(col_b, f), Vector3.UP)
		prev_l = l
		prev_r = r
		prev_c = cc
	ribbon_mi.mesh = b.build()

func _slot_pos(slot: int, lvl_scale: float = 1.0) -> Vector3:
	var sl: Dictionary = Rules.SLOTS[slot]
	return Vector3(float(sl["long"]) * 1.35 - 0.35, -0.12 + float(sl["lvl"]) * 0.52 * lvl_scale, float(sl["lat"]) * 0.78)

func _rebuild_crates(sim) -> void:
	for ch in cargo_root.get_children():
		ch.queue_free()
	var b: MeshKit.Builder = MeshKit.Builder.new()
	for cr in sim.crates:
		var s: int = int(cr["slot"])
		if s < 0:
			continue
		var p: Vector3 = _slot_pos(s)
		var info: Dictionary = Rules.CARGO[cr["kind"]]
		var col: Color = info["color"]
		var dmg: float = 1.0 - clampf(float(cr["integ"]) / 100.0, 0.0, 1.0)
		col = col.lerp(Color(0.25, 0.18, 0.12), dmg * 0.6)
		if cr["kind"] == "scrap":
			b.box(p, Vector3(0.6, 0.44, 0.56), col, MeshKit.tint(col, 0.1))
			b.box(p + Vector3(0.05, 0.28, 0.0), Vector3(0.3, 0.12, 0.3), MeshKit.PAL["rock_dark"])
		else:
			b.box(p, Vector3(0.62, 0.5, 0.58), col, MeshKit.tint(col, 0.08))
			b.box(p + Vector3(0.0, 0.0, 0.0), Vector3(0.66, 0.08, 0.62), MeshKit.PAL["brass"])
			b.box(p + Vector3(0.0, 0.0, 0.0), Vector3(0.08, 0.54, 0.62), MeshKit.PAL["wood_dark"])
	cargo_root.add_child(MeshKit.instance(b))

func _rebuild_upgrades(sim) -> void:
	for n in [plates_node, lantern_node]:
		for ch in n.get_children():
			ch.queue_free()
	if sim.has_up("hull_plates"):
		var b: MeshKit.Builder = MeshKit.Builder.new()
		for i in range(1, 5):
			var x: float = float(XS[i]) - 0.15
			var w: float = float(HW[i]) + 0.02
			var y: float = 0.12
			b.box(Vector3(x, y, w * 0.9), Vector3(0.7, 0.34, 0.05), MeshKit.PAL["iron"])
			b.box(Vector3(x, y, -w * 0.9), Vector3(0.7, 0.34, 0.05), MeshKit.PAL["iron"])
			b.box(Vector3(x - 0.28, y + 0.12, w * 0.9 + 0.03), Vector3(0.06, 0.06, 0.04), MeshKit.PAL["brass"])
			b.box(Vector3(x - 0.28, y + 0.12, -w * 0.9 - 0.03), Vector3(0.06, 0.06, 0.04), MeshKit.PAL["brass"])
		plates_node.add_child(MeshKit.instance(b))
	if sim.has_up("lanterns"):
		var lb: MeshKit.Builder = MeshKit.Builder.new()
		for i in range(5):
			var f: float = float(i) / 4.0
			var p: Vector3 = Vector3(0.7 + 1.9 * f, 2.6 - 2.45 * f + 0.0, 0.0)
			lb.blob(p + Vector3(0.0, -0.22, 0.0), 0.09, 20 + i, Color(1.0, 0.78, 0.35), 1.2, 6, 0.04)
		lantern_node.add_child(MeshKit.instance(lb, MeshKit.mat_unlit()))
	storm_sail = sim.has_up("storm_sail")

func _rebuild_leeches(n: int) -> void:
	for ch in leech_node.get_children():
		ch.queue_free()
	if n <= 0:
		return
	var b: MeshKit.Builder = MeshKit.Builder.new()
	var spots: Array = [Vector3(-0.6, -0.38, 0.85), Vector3(0.6, -0.4, -0.84), Vector3(-1.4, -0.3, -0.7), Vector3(1.2, -0.3, 0.55), Vector3(0.0, -0.5, 0.78), Vector3(-0.2, -0.5, -0.75)]
	for i in range(mini(n, spots.size())):
		b.blob(spots[i], 0.15, 40 + i, Color(0.26, 0.2, 0.22), 0.7, 6, 0.3)
		b.blob(spots[i] + Vector3(0.1, 0.05, 0.03), 0.09, 50 + i, Color(0.45, 0.36, 0.34), 0.7, 5, 0.3)
	leech_node.add_child(MeshKit.instance(b))

func update_from(sim, pos: Vector2, hdg: float, heel: float, boom: float, rudder: float, dt: float) -> void:
	t_anim += dt
	var h: float = 0.0
	var pitch: float = 0.0
	var roll_w: float = 0.0
	var f: Vector2 = Vector2.from_angle(hdg)
	var rv: Vector2 = Vector2(-f.y, f.x)
	if wave_h.is_valid():
		h = float(wave_h.call(pos.x, pos.y))
		var hb: float = float(wave_h.call(pos.x + f.x * 2.2, pos.y + f.y * 2.2))
		var hs: float = float(wave_h.call(pos.x - f.x * 2.2, pos.y - f.y * 2.2))
		var hr: float = float(wave_h.call(pos.x + rv.x * 1.0, pos.y + rv.y * 1.0))
		var hl: float = float(wave_h.call(pos.x - rv.x * 1.0, pos.y - rv.y * 1.0))
		pitch = atan2(hb - hs, 4.4)
		roll_w = atan2(hr - hl, 2.0)
	position = Vector3(pos.x, h + 0.12, pos.y)
	rotation.y = -hdg
	tilt.rotation.x = deg_to_rad(heel) - roll_w * 0.8
	tilt.rotation.z = pitch * 0.9
	boom_pivot.rotation.y = deg_to_rad(boom)
	rudder_node.rotation.y = -rudder * 0.5
	var wdir: float = sim.wind_here.angle() if sim.mode == "voyage" else sim.wind_dir_now
	var wspd: float = sim.wind_here.length() if sim.mode == "voyage" else sim.wind_spd_now
	_update_ribbon(wrapf(wdir - hdg, -PI, PI), wspd)
	var belly: float = 0.25 + 0.5 * sim.eff if sim.mode == "voyage" else 0.2
	_update_sail(boom, sim.sail_state if sim.mode == "voyage" else "drawing", belly)
	mast_node.rotation.x = sim.side * clampf(sim.eff * wspd * wspd / 900.0, 0.0, 0.12) if sim.mode == "voyage" else 0.0
	# crates, upgrades, leeches rebuild only when they change
	var sig: String = ""
	for cr in sim.crates:
		sig += "%d:%s:%d;" % [int(cr["slot"]), cr["kind"], int(float(cr["integ"]) / 20.0)]
	if sig != crate_sig:
		crate_sig = sig
		_rebuild_crates(sim)
	var usig: String = "%s|%s|%s|%d" % [str(sim.has_up("hull_plates")), str(sim.has_up("lanterns")), str(sim.has_up("storm_sail")), sim.leeches]
	if usig != up_sig:
		up_sig = usig
		_rebuild_upgrades(sim)
		_rebuild_leeches(sim.leeches)
	# bilge water
	var wl: float = clampf(sim.water / 100.0, 0.0, 1.0)
	if wl > 0.02:
		var yy: float = -0.28 + wl * 0.62
		var wb: MeshKit.Builder = MeshKit.Builder.new()
		var hwid: float = 0.7
		var slosh: float = sin(t_anim * 3.0) * 0.04 * wl
		wb.quad(Vector3(-1.7, yy + slosh, -hwid), Vector3(1.6, yy - slosh, -hwid), Vector3(1.6, yy - slosh, hwid), Vector3(-1.7, yy + slosh, hwid), Color(0.12, 0.45, 0.5, 0.65), Vector3.UP)
		water_mi.mesh = wb.build()
		water_mi.rotation.x = -deg_to_rad(heel) * 0.7
		water_mi.visible = true
	else:
		water_mi.visible = false
	# lantern = cargo condition
	var worst: float = 100.0
	var any: bool = false
	for cr in sim.crates:
		if cr["kind"] != "scrap":
			worst = minf(worst, float(cr["integ"]))
			any = true
	var lc: Color = Color(0.65, 1.0, 0.55) if worst > 70.0 else (Color(1.0, 0.82, 0.35) if worst > 35.0 else Color(1.0, 0.35, 0.25))
	if not any:
		lc = Color(1.0, 0.9, 0.6)
	var flick: float = 1.0
	if absf(heel) > Rules.HEEL_WARN or sim.water > 40.0:
		flick = 0.6 + 0.4 * sin(t_anim * 18.0)
	lamp_light.light_color = lc
	lamp_light.light_energy = 0.9 * flick
	lamp_mi.material_override = _lamp_material(lc * flick)

var _lamp_cache: StandardMaterial3D = null
func _lamp_material(c: Color) -> Material:
	if _lamp_cache == null:
		_lamp_cache = StandardMaterial3D.new()
		_lamp_cache.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamp_cache.vertex_color_use_as_albedo = false
	_lamp_cache.albedo_color = c
	return _lamp_cache
