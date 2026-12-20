extends RefCounted
## Flat-shaded low-poly mesh builder. Everything in Tidebreak Courier is built from these shapes.

const PAL := {
	"wood": Color(0.50, 0.33, 0.20), "wood_dark": Color(0.33, 0.21, 0.13), "wood_light": Color(0.68, 0.50, 0.30),
	"terracotta": Color(0.80, 0.37, 0.23), "terracotta_dark": Color(0.62, 0.26, 0.17), "brass": Color(0.86, 0.68, 0.26),
	"sand": Color(0.90, 0.80, 0.58), "rock": Color(0.58, 0.48, 0.40), "rock_dark": Color(0.40, 0.32, 0.30),
	"moss": Color(0.30, 0.56, 0.30), "canvas": Color(0.97, 0.92, 0.80), "plaster": Color(0.95, 0.89, 0.76),
	"slate": Color(0.22, 0.28, 0.38), "teal": Color(0.10, 0.50, 0.55), "white": Color(0.96, 0.97, 0.96),
	"red": Color(0.82, 0.22, 0.18), "iron": Color(0.25, 0.27, 0.30),
}

static var _lit: StandardMaterial3D = null
static var _unlit: StandardMaterial3D = null
static var _glow: StandardMaterial3D = null
static var _alpha: StandardMaterial3D = null

static func mat_lit() -> StandardMaterial3D:
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.vertex_color_use_as_albedo = true
		_lit.roughness = 0.92
		_lit.metallic = 0.0
		_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _lit

static func mat_unlit() -> StandardMaterial3D:
	if _unlit == null:
		_unlit = StandardMaterial3D.new()
		_unlit.vertex_color_use_as_albedo = true
		_unlit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_unlit.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _unlit

static func mat_glow() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.no_depth_test = false
	return _glow

static func mat_alpha() -> StandardMaterial3D:
	if _alpha == null:
		_alpha = StandardMaterial3D.new()
		_alpha.vertex_color_use_as_albedo = true
		_alpha.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_alpha.cull_mode = BaseMaterial3D.CULL_DISABLED
		_alpha.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _alpha

static func tint(c: Color, amt: float) -> Color:
	return Color(clampf(c.r + amt, 0.0, 1.0), clampf(c.g + amt, 0.0, 1.0), clampf(c.b + amt, 0.0, 1.0), c.a)

class Builder:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3 = Vector3.ZERO) -> void:
		var n: Vector3 = (b - a).cross(c - a)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		var bb: Vector3 = b
		var cc: Vector3 = c
		if hint != Vector3.ZERO and n.dot(hint) < 0.0:
			n = -n
			bb = c
			cc = b
		# Godot front faces are clockwise, so push (a, c, b) for a counter-clockwise (a, b, c) input
		verts.append(a)
		verts.append(cc)
		verts.append(bb)
		for i in range(3):
			norms.append(n)
			cols.append(col)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, hint: Vector3 = Vector3.ZERO) -> void:
		tri(a, b, c, col, hint)
		tri(a, c, d, col, hint)

	func box(center: Vector3, size: Vector3, col: Color, top_col: Color = Color(-1.0, 0.0, 0.0, 0.0)) -> void:
		var h: Vector3 = size * 0.5
		var x0: float = center.x - h.x
		var x1: float = center.x + h.x
		var y0: float = center.y - h.y
		var y1: float = center.y + h.y
		var z0: float = center.z - h.z
		var z1: float = center.z + h.z
		var tc: Color = col if top_col.r < 0.0 else top_col
		quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), tc, Vector3.UP)
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), col, Vector3.DOWN)
		quad(Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), col, Vector3.RIGHT)
		quad(Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), col, Vector3.LEFT)
		quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), col, Vector3.BACK)
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), col, Vector3.FORWARD)

	# Vertical frustum. r1 = 0 makes a cone.
	func frustum(base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, top_col: Color = Color(-1.0, 0.0, 0.0, 0.0), rot: float = 0.0) -> void:
		var tc: Color = col if top_col.r < 0.0 else top_col
		var top: Vector3 = base + Vector3(0.0, h, 0.0)
		for i in range(sides):
			var a0: float = rot + TAU * float(i) / float(sides)
			var a1: float = rot + TAU * float(i + 1) / float(sides)
			var b0: Vector3 = base + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var b1: Vector3 = base + Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var t0: Vector3 = top + Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var t1: Vector3 = top + Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			var mid: Vector3 = (b0 + b1 + t0 + t1) * 0.25 - (base + Vector3(0.0, h * 0.5, 0.0))
			var shade: float = 0.04 * sin(a0 * 2.0 + 0.7)
			if r1 > 0.001:
				quad(b0, b1, t1, t0, Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), col.a), Vector3(mid.x, 0.0, mid.z))
				tri(top, t0, t1, tc, Vector3.UP)
			else:
				tri(b0, b1, top, Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), col.a), Vector3(mid.x, 0.0, mid.z))
			tri(base, b0, b1, col, Vector3.DOWN)

	# Tube from a to b with radii r0 -> r1
	func tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
		var d: Vector3 = b - a
		if d.length() < 0.0001:
			return
		var dn: Vector3 = d.normalized()
		var u: Vector3 = dn.cross(Vector3.UP)
		if u.length() < 0.01:
			u = dn.cross(Vector3.RIGHT)
		u = u.normalized()
		var v: Vector3 = dn.cross(u).normalized()
		for i in range(sides):
			var a0: float = TAU * float(i) / float(sides)
			var a1: float = TAU * float(i + 1) / float(sides)
			var o0: Vector3 = u * cos(a0) + v * sin(a0)
			var o1: Vector3 = u * cos(a1) + v * sin(a1)
			quad(a + o0 * r0, a + o1 * r0, b + o1 * r1, b + o0 * r1, col, (o0 + o1))
			tri(a, a + o0 * r0, a + o1 * r0, col, -dn)
			tri(b, b + o0 * r1, b + o1 * r1, col, dn)

	# Flat extruded convex polygon (points in XZ around their own centre)
	func prism(center: Vector3, pts: PackedVector2Array, height: float, col: Color, top_col: Color = Color(-1.0, 0.0, 0.0, 0.0)) -> void:
		var tc: Color = col if top_col.r < 0.0 else top_col
		var n: int = pts.size()
		var top: Vector3 = center + Vector3(0.0, height, 0.0)
		for i in range(n):
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[(i + 1) % n]
			var b0: Vector3 = center + Vector3(p0.x, 0.0, p0.y)
			var b1: Vector3 = center + Vector3(p1.x, 0.0, p1.y)
			var t0: Vector3 = b0 + Vector3(0.0, height, 0.0)
			var t1: Vector3 = b1 + Vector3(0.0, height, 0.0)
			var mid: Vector3 = Vector3((p0.x + p1.x) * 0.5, 0.0, (p0.y + p1.y) * 0.5)
			quad(b0, b1, t1, t0, col, mid)
			tri(top, t0, t1, tc, Vector3.UP)

	# Jagged low-poly mound
	func rock(center: Vector3, r: float, h: float, sides: int, seed_v: int, col_lo: Color, col_hi: Color, squash: float = 1.0) -> void:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_v
		var ring_r: Array = [1.0, 0.82, 0.55, 0.28]
		var ring_y: Array = [-0.12, 0.30, 0.68, 0.92]
		var rings: Array = []
		for ri in range(ring_r.size()):
			var ring: Array = []
			for i in range(sides):
				var a: float = TAU * float(i) / float(sides) + rng.randf_range(-0.12, 0.12)
				var rad: float = r * float(ring_r[ri]) * rng.randf_range(0.82, 1.15)
				var yy: float = h * float(ring_y[ri]) * rng.randf_range(0.88, 1.1)
				ring.append(center + Vector3(cos(a) * rad, yy, sin(a) * rad * squash))
			rings.append(ring)
		var apex: Vector3 = center + Vector3(rng.randf_range(-0.1, 0.1) * r, h, rng.randf_range(-0.1, 0.1) * r)
		for ri in range(ring_r.size() - 1):
			for i in range(sides):
				var j: int = (i + 1) % sides
				var a0: Vector3 = rings[ri][i]
				var a1: Vector3 = rings[ri][j]
				var b0: Vector3 = rings[ri + 1][i]
				var b1: Vector3 = rings[ri + 1][j]
				var f: float = float(ri) / float(ring_r.size())
				var c: Color = col_lo.lerp(col_hi, f + rng.randf_range(-0.12, 0.12))
				var mid: Vector3 = (a0 + a1 + b0 + b1) * 0.25 - center
				quad(a0, a1, b1, b0, c, Vector3(mid.x, 0.3, mid.z))
		var last: int = ring_r.size() - 1
		for i in range(sides):
			var j2: int = (i + 1) % sides
			var q0: Vector3 = rings[last][i]
			var q1: Vector3 = rings[last][j2]
			tri(q0, q1, apex, col_hi.lerp(Color.WHITE, 0.08), Vector3.UP)

	# Chunky low-poly sphere
	func blob(center: Vector3, radius: float, seed_v: int, col: Color, sy: float = 1.0, sides: int = 7, jitter: float = 0.14) -> void:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_v
		var lat: Array = [-1.0, -0.5, 0.2, 0.7]
		var rows: Array = []
		for li in range(lat.size()):
			var yy: float = float(lat[li])
			var rr: float = sqrt(maxf(0.0, 1.0 - yy * yy))
			var ring: Array = []
			for i in range(sides):
				var a: float = TAU * float(i) / float(sides) + float(li) * 0.4
				var k: float = radius * rng.randf_range(1.0 - jitter, 1.0 + jitter)
				ring.append(center + Vector3(cos(a) * rr * k, yy * radius * sy, sin(a) * rr * k))
			rows.append(ring)
		var top: Vector3 = center + Vector3(0.0, radius * sy, 0.0)
		var bot: Vector3 = center + Vector3(0.0, -radius * sy, 0.0)
		for i in range(sides):
			var j: int = (i + 1) % sides
			tri(bot, rows[0][i], rows[0][j], col, Vector3.DOWN)
			for ri in range(rows.size() - 1):
				var shade: float = 0.06 * (float(ri) - 1.0) + rng.randf_range(-0.03, 0.03)
				var c2: Color = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), col.a)
				var a0: Vector3 = rows[ri][i]
				var a1: Vector3 = rows[ri][j]
				var b0: Vector3 = rows[ri + 1][i]
				var b1: Vector3 = rows[ri + 1][j]
				var mid: Vector3 = (a0 + a1 + b0 + b1) * 0.25 - center
				quad(a0, a1, b1, b0, c2, mid)
			var l: int = rows.size() - 1
			tri(rows[l][i], rows[l][j], top, Color(clampf(col.r + 0.1, 0.0, 1.0), clampf(col.g + 0.1, 0.0, 1.0), clampf(col.b + 0.1, 0.0, 1.0), col.a), Vector3.UP)

	func build() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		var m: ArrayMesh = ArrayMesh.new()
		if verts.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m

static func instance(b: Builder, mat: Material = null) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = b.build()
	mi.material_override = mat if mat != null else mat_lit()
	return mi
