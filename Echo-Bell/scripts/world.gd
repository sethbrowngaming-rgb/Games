extends RefCounted
## The canyon for one dive: a height field, rock pillars, wrecks and vents.
## Same data feeds the simulation (collision) and the view (meshes).

const R = preload("res://scripts/rules.gd")

var seed_v: int = 1
var heights := PackedFloat32Array()
var na := FastNoiseLite.new()
var nb := FastNoiseLite.new()
var ph: Array = [0.0, 0.0, 0.0, 0.0]
var pillars: Array = []   # {x, z, r, base, top}
var wrecks: Array = []    # {kind, pos, yaw, boxes:[{c:Vector3, h:Vector3}], name}
var vents: Array = []     # {x, z, r, y}
var contract_id: String = "shallow"


func _init(p_seed: int = 1, p_contract: String = "shallow") -> void:
	seed_v = p_seed
	contract_id = p_contract
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	for i in range(4):
		ph[i] = rng.randf_range(0.0, TAU)
	na.seed = p_seed
	na.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	na.frequency = 0.045
	nb.seed = p_seed + 77
	nb.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nb.frequency = 0.16
	_build_grid()
	_place_wrecks()
	_build_pillars(rng)
	_place_vents(rng)


# ------------------------------------------------------------ canyon shape
func center_x(z: float) -> float:
	var zc := clampf(z, 0.0, R.CANYON_LEN)
	return clampf(54.0 * sin(zc * 0.011 + ph[0]) + 26.0 * sin(zc * 0.027 + ph[1]), -85.0, 85.0)


func canyon_depth(z: float) -> float:
	var zc := clampf(z, 0.0, R.CANYON_LEN)
	return 14.0 + 0.327 * zc + 5.0 * sin(zc * 0.05 + ph[2])


func half_width(z: float) -> float:
	var zc := clampf(z, 0.0, R.CANYON_LEN)
	return 27.0 + 6.0 * sin(zc * 0.021 + ph[3]) - zc * 0.012


func raw_height(x: float, z: float) -> float:
	var zc := clampf(z, 0.0, R.CANYON_LEN)
	var cx := center_x(zc)
	var d := canyon_depth(zc)
	var w := half_width(zc)
	var dx := absf(x - cx)
	var t := smoothstep(w, w + 40.0, dx)
	var h := -d + t * (d + 38.0)
	h += na.get_noise_2d(x, z) * (1.3 + 5.0 * t)
	h += nb.get_noise_2d(x, z) * (0.5 + 1.6 * t)
	if z > R.CANYON_LEN:
		h += smoothstep(R.CANYON_LEN, R.CANYON_LEN + 30.0, z) * (d + 34.0)
	return h


func _build_grid() -> void:
	var w := R.GX + 1
	var hgt := R.GZ + 1
	heights.resize(w * hgt)
	for iz in range(hgt):
		for ix in range(w):
			var x := R.X0 + float(ix) * R.CELL
			var z := R.Z0 + float(iz) * R.CELL
			heights[iz * w + ix] = raw_height(x, z)


func floor_at(x: float, z: float) -> float:
	var fx := clampf((x - R.X0) / R.CELL, 0.0, float(R.GX) - 0.001)
	var fz := clampf((z - R.Z0) / R.CELL, 0.0, float(R.GZ) - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var w := R.GX + 1
	var h00 := heights[iz * w + ix]
	var h10 := heights[iz * w + ix + 1]
	var h01 := heights[(iz + 1) * w + ix]
	var h11 := heights[(iz + 1) * w + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func slope_normal(x: float, z: float) -> Vector3:
	var gx := (floor_at(x + 1.0, z) - floor_at(x - 1.0, z)) * 0.5
	var gz := (floor_at(x, z + 1.0) - floor_at(x, z - 1.0)) * 0.5
	return Vector3(-gx, 1.0, -gz).normalized()


# ------------------------------------------------------------ wrecks
func wreck_world(w: Dictionary, local: Vector3) -> Vector3:
	var p: Vector3 = w["pos"]
	var yaw: float = w["yaw"]
	return p + Basis(Vector3.UP, yaw) * local


func _make_wreck(kind: String, nm: String, z: float, side: float, yaw: float, boxes: Array) -> Dictionary:
	var x := center_x(z) + side
	var y := floor_at(x, z) - 0.6
	return {"kind": kind, "name": nm, "pos": Vector3(x, y, z), "yaw": yaw, "boxes": boxes}


func _place_wrecks() -> void:
	# The trawler marks the shallow shelf in every dive.
	wrecks.append(_make_wreck("trawler", "Gull's Rest", 70.0, -11.0, 0.5, [
		{"c": Vector3(0, 2.4, 0), "h": Vector3(3.2, 2.4, 9.5)},
		{"c": Vector3(0, 6.0, -4.0), "h": Vector3(2.2, 1.6, 2.4)},
	]))
	if contract_id == "boxes":
		wrecks.append(_make_wreck("freighter", "Marigold", 252.0, -13.0, 0.32, [
			{"c": Vector3(0, 5.0, 0), "h": Vector3(6.5, 5.0, 22.0)},
			{"c": Vector3(0, 12.5, -14.0), "h": Vector3(4.8, 2.6, 5.2)},
		]))
	if contract_id == "caldera1":
		wrecks.append(_make_wreck("caldera", "USS Caldera", 392.0, -12.0, -0.28, [
			{"c": Vector3(0, 4.0, 0), "h": Vector3(5.2, 4.0, 26.0)},
			{"c": Vector3(0, 9.0, -19.0), "h": Vector3(4.0, 2.2, 6.0)},
		]))


func wreck_by_kind(kind: String) -> Dictionary:
	for w in wrecks:
		if w["kind"] == kind:
			return w
	return {}


# ------------------------------------------------------------ pillars & vents
func _near_wreck(x: float, z: float, pad: float) -> bool:
	for w in wrecks:
		var p: Vector3 = w["pos"]
		if Vector2(x - p.x, z - p.z).length() < 30.0 + pad:
			return true
	return false


func _build_pillars(rng: RandomNumberGenerator) -> void:
	var z := 24.0
	while z < R.CANYON_LEN - 20.0:
		z += rng.randf_range(24.0, 40.0)
		var w := half_width(z)
		var x := center_x(z) + rng.randf_range(-(w - 11.0), w - 11.0)
		if _near_wreck(x, z, 6.0):
			continue
		var r := rng.randf_range(2.6, 5.4)
		var base := floor_at(x, z) - 2.0
		var top := minf(base + rng.randf_range(16.0, 42.0), -6.0)
		if top - base < 8.0:
			continue
		pillars.append({"x": x, "z": z, "r": r, "base": base, "top": top})


func _place_vents(rng: RandomNumberGenerator) -> void:
	if contract_id != "caldera1":
		return
	for zv in [305.0, 338.0, 366.0, 418.0]:
		var w := half_width(zv)
		var x := center_x(zv) + rng.randf_range(-(w - 12.0), w - 12.0)
		vents.append({"x": x, "z": zv, "r": 7.0, "y": floor_at(x, zv)})


# ------------------------------------------------------------ queries
func in_bounds(p: Vector3) -> bool:
	return p.x > R.X0 + 6.0 and p.x < R.X1 - 6.0 and p.z > R.Z0 + 6.0 and p.z < R.Z1 - 6.0


## Walk the canyon centre-line from z toward target z (used by the test bot and film director).
func lane_point(z: float, side: float = 0.0) -> Vector3:
	var x := center_x(z) + side
	return Vector3(x, floor_at(x, z) + 6.0, z)
