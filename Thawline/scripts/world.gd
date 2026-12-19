extends RefCounted
## The ice shelf: height field, core vents, crevasses and set dressing. Pure data, built from a seed.

const R = preload("res://scripts/rules.gd")

# kind, compass angle (deg), distance from the rig (m), holds an Archive Data black box
const CORE_SPEC := [
	["small", -100.0, 24.0, false],
	["small", -30.0, 34.0, false],
	["small", 40.0, 40.0, false],
	["small", -160.0, 46.0, false],
	["medium", -60.0, 62.0, true],
	["medium", 150.0, 70.0, true],
	["medium", 92.0, 80.0, true],
	["volatile", -122.0, 104.0, true],
]
# angle, distance, radius
const CREVASSE_SPEC := [[-75.0, 46.0, 5.0], [10.0, 58.0, 5.5], [-140.0, 76.0, 6.0], [62.0, 88.0, 6.5], [-92.0, 74.0, 4.5]]

var seed_v := 7
var noise := FastNoiseLite.new()
var fine := FastNoiseLite.new()
var rig_pos := Vector3.ZERO
var relay_pos := Vector3.ZERO
var core_specs: Array = []
var crevasses: Array = []       # {pos, r, pts: PackedFloat32Array of jagged radii}
var decor: Array = []           # {kind, pos, rot, scale}


func setup(s: int) -> void:
	seed_v = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	noise.seed = s
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.011
	fine.seed = s + 11
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fine.frequency = 0.07
	relay_pos = polar(120.0, 36.0)
	# cores
	core_specs.clear()
	var i := 0
	for c in CORE_SPEC:
		var a: float = c[1]
		var d: float = c[2]
		if i > 0:
			a += rng.randf_range(-7.0, 7.0)
			d += rng.randf_range(-4.0, 4.0)
		var p := polar(a, d)
		core_specs.append({"kind": c[0], "pos": p, "box": c[3]})
		i += 1
	# crevasses (kept clear of cores, the rig and the relay)
	crevasses.clear()
	for c in CREVASSE_SPEC:
		var a2: float = c[0] + rng.randf_range(-5.0, 5.0)
		var d2: float = c[1] + rng.randf_range(-3.0, 3.0)
		var p2 := polar(a2, d2)
		var pts := PackedFloat32Array()
		for k in range(24):
			pts.append(rng.randf_range(0.72, 1.22))
		crevasses.append({"pos": p2, "r": c[2], "pts": pts})
	_dress(rng)


func polar(deg: float, dist: float) -> Vector3:
	var a := deg_to_rad(deg)
	var p := Vector3(cos(a) * dist, 0.0, sin(a) * dist)
	p.y = height(p.x, p.z)
	return p


func height(x: float, z: float) -> float:
	var d := sqrt(x * x + z * z)
	var h := noise.get_noise_2d(x, z) * 3.4 + fine.get_noise_2d(x, z) * 0.32
	var flat_rig := smoothstep(9.0, 26.0, d)
	var dr := Vector2(x - relay_pos.x, z - relay_pos.z).length()
	var flat_relay := smoothstep(5.0, 15.0, dr)
	h *= flat_rig * flat_relay
	# the shelf rises into glacier walls at the rim
	h += smoothstep(R.FIELD - 14.0, R.FIELD + 12.0, d) * 16.0
	return h


func ground(p: Vector3) -> float:
	return height(p.x, p.z)


func hatch_pos() -> Vector3:
	return rig_pos + R.HATCH


func crevasse_at(p: Vector3, margin: float = 0.0) -> int:
	var i := 0
	for c in crevasses:
		var cp: Vector3 = c["pos"]
		var r: float = c["r"]
		var dx := p.x - cp.x
		var dz := p.z - cp.z
		if sqrt(dx * dx + dz * dz) < r * 0.8 + margin:
			return i
		i += 1
	return -1


func _clear(p: Vector3, others: Array, gap: float) -> bool:
	for o in others:
		var op: Vector3 = o
		if Vector2(p.x - op.x, p.z - op.z).length() < gap:
			return false
	return true


func _dress(rng: RandomNumberGenerator) -> void:
	decor.clear()
	var keep: Array = [rig_pos, relay_pos]
	for c in core_specs:
		keep.append(c["pos"])
	for c in crevasses:
		keep.append(c["pos"])
	# expedition leftovers beside a few vents: a tent, crates, a pole with a rag
	for idx in [1, 3, 5, 6]:
		var cp: Vector3 = core_specs[idx]["pos"]
		var a := rng.randf_range(0.0, TAU)
		var tp := Vector3(cp.x + cos(a) * 8.0, 0.0, cp.z + sin(a) * 8.0)
		tp.y = height(tp.x, tp.z)
		decor.append({"kind": "tent", "pos": tp, "rot": a + 1.0, "scale": 1.0})
		var cr := Vector3(tp.x + 2.8, 0.0, tp.z + 1.0)
		cr.y = height(cr.x, cr.z)
		decor.append({"kind": "crate", "pos": cr, "rot": rng.randf_range(0.0, 3.0), "scale": 1.0})
		var pl := Vector3(tp.x - 2.5, 0.0, tp.z - 2.0)
		pl.y = height(pl.x, pl.z)
		decor.append({"kind": "pole", "pos": pl, "rot": 0.0, "scale": 1.0})
	# the broken sled and a lone antenna on the way out of the start area
	var sp := polar(-62.0, 17.0)
	decor.append({"kind": "sled", "pos": sp, "rot": 0.6, "scale": 1.0})
	var ap := polar(-8.0, 20.0)
	decor.append({"kind": "pole", "pos": ap, "rot": 0.0, "scale": 1.3})
	# interior ice blocks as landmarks
	var n := 0
	var guard := 0
	while n < 46 and guard < 600:
		guard += 1
		var p := polar(rng.randf_range(0.0, 360.0), rng.randf_range(22.0, R.FIELD - 6.0))
		if not _clear(p, keep, 11.0):
			continue
		decor.append({"kind": "block", "pos": p, "rot": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.7, 2.2)})
		n += 1
	# the rim: tall spires
	for k in range(70):
		var a3 := TAU * float(k) / 70.0 + rng.randf_range(-0.04, 0.04)
		var dd := R.FIELD + rng.randf_range(-2.0, 16.0)
		var p3 := Vector3(cos(a3) * dd, 0.0, sin(a3) * dd)
		p3.y = height(p3.x, p3.z)
		decor.append({"kind": "spire", "pos": p3, "rot": rng.randf_range(0.0, TAU), "scale": rng.randf_range(0.8, 2.2)})
