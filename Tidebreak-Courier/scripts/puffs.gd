extends Node3D
## Pooled soft sprites: spray, steam and sparks face the camera; wake foam lies flat on the sea.

const CAP := 420
const SEG := 12

var bb: MultiMeshInstance3D
var flat: MultiMeshInstance3D
var items: Array = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _disc_mesh(horizontal: bool, core: float) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var norms: PackedVector3Array = PackedVector3Array()
	for i in range(SEG):
		var a0: float = TAU * float(i) / float(SEG)
		var a1: float = TAU * float(i + 1) / float(SEG)
		var p0: Vector3 = Vector3(cos(a0), sin(a0), 0.0) * 0.5
		var p1: Vector3 = Vector3(cos(a1), sin(a1), 0.0) * 0.5
		var pc: Vector3 = Vector3.ZERO
		var q0: Vector3 = p0 * core
		var q1: Vector3 = p1 * core
		if horizontal:
			p0 = Vector3(p0.x, 0.0, p0.y)
			p1 = Vector3(p1.x, 0.0, p1.y)
			q0 = Vector3(q0.x, 0.0, q0.y)
			q1 = Vector3(q1.x, 0.0, q1.y)
		var up: Vector3 = Vector3.UP if horizontal else Vector3.BACK
		# solid core fan
		verts.append_array(PackedVector3Array([pc, q1, q0]))
		for k in range(3):
			cols.append(Color(1, 1, 1, 1))
			norms.append(up)
		# soft rim ring
		verts.append_array(PackedVector3Array([q0, q1, p1, q0, p1, p0]))
		cols.append_array(PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
		for k in range(6):
			norms.append(up)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

func _make_mmi(horizontal: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _disc_mesh(horizontal, 0.45 if horizontal else 0.3)
	mm.instance_count = CAP
	mm.visible_instance_count = 0
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not horizontal:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	return mi

func _ready() -> void:
	rng.seed = 77
	bb = _make_mmi(false)
	flat = _make_mmi(true)
	add_child(bb)
	add_child(flat)

func emit(pos: Vector3, vel: Vector3, life: float, s0: float, s1: float, col: Color, grav: float = 0.0, is_flat: bool = false) -> void:
	if items.size() >= CAP * 2:
		return
	items.append({"p": pos, "v": vel, "life": life, "max": life, "s0": s0, "s1": s1, "c": col, "g": grav, "f": is_flat})

func spray(pos: Vector3, dir: Vector3, count: int, power: float = 1.0) -> void:
	for i in range(count):
		var v: Vector3 = dir * rng.randf_range(0.5, 1.4) * power + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(1.5, 4.0), rng.randf_range(-1.0, 1.0)) * power
		emit(pos, v, rng.randf_range(0.5, 1.0), rng.randf_range(0.25, 0.5), rng.randf_range(0.5, 0.9), Color(0.96, 0.99, 0.98, 0.9), -9.0)

func foam(pos: Vector3, count: int = 1) -> void:
	for i in range(count):
		emit(pos + Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25)), Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15)), rng.randf_range(1.8, 2.8), 0.7, 2.0, Color(0.96, 0.99, 0.97, 0.7), 0.0, true)

func steam(pos: Vector3, count: int = 1) -> void:
	for i in range(count):
		emit(pos, Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.8, 1.6), rng.randf_range(-0.2, 0.2)), rng.randf_range(1.0, 1.8), 0.3, 1.0, Color(0.95, 0.93, 0.88, 0.5), 0.0)

func spark(pos: Vector3, count: int = 6) -> void:
	for i in range(count):
		emit(pos, Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(2.0, 7.0), rng.randf_range(-3.0, 3.0)), rng.randf_range(0.5, 1.1), 0.3, 0.08, Color(1.0, 0.72, 0.28, 1.0), -7.0)

func _process(dt: float) -> void:
	var keep: Array = []
	for it in items:
		it["life"] = float(it["life"]) - dt
		if float(it["life"]) <= 0.0:
			continue
		var v: Vector3 = it["v"]
		v.y += float(it["g"]) * dt
		it["v"] = v
		it["p"] = (it["p"] as Vector3) + v * dt
		keep.append(it)
	items = keep
	var nb: int = 0
	var nf: int = 0
	var mb: MultiMesh = bb.multimesh
	var mf: MultiMesh = flat.multimesh
	for it in items:
		var f: float = 1.0 - float(it["life"]) / float(it["max"])
		var s: float = lerpf(float(it["s0"]), float(it["s1"]), f)
		var c: Color = it["c"]
		var alpha: float = c.a * (1.0 - f * f)
		var tr: Transform3D = Transform3D(Basis().scaled(Vector3(s, s, s)), it["p"])
		if bool(it["f"]):
			if nf < CAP:
				mf.set_instance_transform(nf, tr)
				mf.set_instance_color(nf, Color(c.r, c.g, c.b, alpha))
				nf += 1
		elif nb < CAP:
			mb.set_instance_transform(nb, tr)
			mb.set_instance_color(nb, Color(c.r, c.g, c.b, alpha))
			nb += 1
	mb.visible_instance_count = nb
	mf.visible_instance_count = nf
