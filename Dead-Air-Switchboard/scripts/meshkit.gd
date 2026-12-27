extends RefCounted
## Builds every mesh in the game from code. Each vertex also stores a smoothed normal in COLOR,
## which the outline shader needs so ink lines do not split at hard edges.

var tris: Array = []     # flat list: [a, b, c, na, nb, nc, ua, ub, uc]

const SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE := preload("res://shaders/outline.gdshader")
static var _ink: ShaderMaterial = null

static func ink() -> ShaderMaterial:
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = OUTLINE
	return _ink

static func mat(col: Color, o: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base", col)
	m.set_shader_parameter("glow", 0.0)
	for k in o:
		if k == "tex":
			m.set_shader_parameter("tex", o[k])
			m.set_shader_parameter("use_tex", 1.0)
		elif k != "ink":
			m.set_shader_parameter(k, o[k])
	if o.get("ink", true):
		m.next_pass = ink()
	return m

func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	if g.dot(na + nb + nc) > 0.0:            # Godot front faces are clockwise
		tris.append([a, c, b, na, nc, nb, ua, uc, ub])
	else:
		tris.append([a, b, c, na, nb, nc, ua, ub, uc])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]) -> void:
	tri(a, b, c, n, n, n, uv[0], uv[1], uv[2])
	tri(a, c, d, n, n, n, uv[0], uv[2], uv[3])

## A box with chamfered edges, so it catches light along its rim.
func box(s: Vector3, bev := 0.06, at := Vector3.ZERO):
	var e := s * 0.5
	var b := minf(bev, minf(e.x, minf(e.y, e.z)) * 0.9)
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var p: Array = []
			for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var w := Vector3.ZERO
				w[ax] = e[ax] * sg
				w[u] = (e[u] - b) * q[0]
				w[v] = (e[v] - b) * q[1]
				p.append(w + at)
			quad(p[0], p[1], p[2], p[3], n)
			for sg2 in [-1.0, 1.0]:              # chamfer strip shared with axis u
				var m := Vector3.ZERO
				m[ax] = sg
				m[u] = sg2
				m = m.normalized()
				var r: Array = []
				for q in [[0, -1], [0, 1], [1, 1], [1, -1]]:
					var w := Vector3.ZERO
					w[ax] = (e[ax] if q[0] == 0 else e[ax] - b) * sg
					w[u] = (e[u] - b if q[0] == 0 else e[u]) * sg2
					w[v] = (e[v] - b) * q[1]
					r.append(w + at)
				quad(r[0], r[1], r[2], r[3], m)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var k := Vector3(sx, sy, sz)
				var n := k.normalized()
				tri(at + k * Vector3(e.x, e.y - b, e.z - b), at + k * Vector3(e.x - b, e.y, e.z - b), at + k * Vector3(e.x - b, e.y - b, e.z), n, n, n)
	return self

## Spins a profile of (radius, height) points around Y. Sharp corners stay sharp.
func lathe(prof: Array, seg := 20, at := Vector3.ZERO, basis := Basis.IDENTITY):
	for i in prof.size() - 1:
		var p: Vector2 = prof[i]
		var q: Vector2 = prof[i + 1]
		var d := (q - p).normalized()
		var n2 := Vector2(d.y, -d.x)
		for s in seg:
			var a0 := TAU * s / seg
			var a1 := TAU * (s + 1) / seg
			var c0 := Vector3(cos(a0), 0, sin(a0))
			var c1 := Vector3(cos(a1), 0, sin(a1))
			var n0 := basis * (c0 * n2.x + Vector3.UP * n2.y)
			var n1 := basis * (c1 * n2.x + Vector3.UP * n2.y)
			var a := at + basis * (c0 * p.x + Vector3.UP * p.y)
			var b := at + basis * (c1 * p.x + Vector3.UP * p.y)
			var c := at + basis * (c1 * q.x + Vector3.UP * q.y)
			var e := at + basis * (c0 * q.x + Vector3.UP * q.y)
			tri(a, b, c, n0, n1, n1)
			tri(a, c, e, n0, n1, n0)
	return self

func cyl(r: float, h: float, seg := 20, at := Vector3.ZERO, basis := Basis.IDENTITY, bev := 0.03):
	return lathe([Vector2(0, 0), Vector2(r - bev, 0), Vector2(r, bev), Vector2(r, h - bev), Vector2(r - bev, h), Vector2(0, h)], seg, at, basis)

func ring(r: float, w: float, h: float, seg := 24, at := Vector3.ZERO, basis := Basis.IDENTITY):
	return lathe([Vector2(r - w, 0), Vector2(r, 0), Vector2(r, h), Vector2(r - w, h), Vector2(r - w, 0)], seg, at, basis)

func tube(pts: PackedVector3Array, r: float, seg := 7):
	var rings: Array = []
	var side := Vector3.RIGHT
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if absf(d.dot(side)) > 0.95:
			side = Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.UP
		var u := (side - d * side.dot(d)).normalized()
		var v := d.cross(u)
		side = u
		var ringv: Array = []
		for s in seg:
			var a := TAU * s / seg
			ringv.append(u * cos(a) + v * sin(a))
		rings.append(ringv)
	for i in pts.size() - 1:
		for s in seg:
			var s1 := (s + 1) % seg
			var n0: Vector3 = rings[i][s]
			var n1: Vector3 = rings[i][s1]
			var n2: Vector3 = rings[i + 1][s1]
			var n3: Vector3 = rings[i + 1][s]
			tri(pts[i] + n0 * r, pts[i] + n1 * r, pts[i + 1] + n2 * r, n0, n1, n2)
			tri(pts[i] + n0 * r, pts[i + 1] + n2 * r, pts[i + 1] + n3 * r, n0, n2, n3)
	return self

func build() -> ArrayMesh:
	var smooth := {}
	for t in tris:
		var fn: Vector3 = (t[3] + t[4] + t[5]).normalized()
		for k in 3:
			var key := (t[k] as Vector3).snapped(Vector3.ONE * 0.002)
			smooth[key] = smooth.get(key, Vector3.ZERO) + fn
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	for t in tris:
		for k in 3:
			v.append(t[k])
			n.append(t[3 + k])
			u.append(t[6 + k])
			var s: Vector3 = (smooth[(t[k] as Vector3).snapped(Vector3.ONE * 0.002)] as Vector3).normalized()
			c.append(Color(s.x * 0.5 + 0.5, s.y * 0.5 + 0.5, s.z * 0.5 + 0.5))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	if v.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	tris.clear()
	return m

## Convenience: finish the mesh and hang it on a parent node.
func put(parent: Node3D, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = build()
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi
