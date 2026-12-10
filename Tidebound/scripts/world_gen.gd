class_name WorldGen
extends RefCounted
## Builds the "Whispering Basalt" sector: seabed heights, sea-stacks, a long trench, a harbor lagoon,
## and all the salvage, creatures and hazards. Deterministic for a given seed.

const SEED := 20261206
const HARBOR := Vector2(330.0, 330.0)     # centre of the lagoon
const PIER_POS := Vector2(372.0, 348.0)
const START_POS := Vector2(400.0, 372.0)
const TRENCH_W := 230.0                    # px half-width of the trench blend
const LAGOON_SLOPE := 0.048               # m per px; must stay under the tier-1 walker limit (0.055) with margin
const LAGOON_FLAT := 56.0                  # px radius of the flat lagoon floor


static func _smin(a: float, b: float, k: float) -> float:
	## Smooth minimum: the blend is never steeper than the steeper of the two inputs.
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


static func stacks() -> Array:
	# [centre, radius, peak height (m)]
	return [
		[Vector2(760.0, 540.0), 62.0, 3.0],
		[Vector2(1180.0, 330.0), 50.0, 5.0],
		[Vector2(1640.0, 520.0), 70.0, 4.0],
		[Vector2(900.0, 1030.0), 56.0, 2.5],
		[Vector2(1330.0, 1330.0), 60.0, 3.5],
		[Vector2(2060.0, 760.0), 66.0, 4.5],
		[Vector2(540.0, 1180.0), 50.0, 3.0],
		[Vector2(2230.0, 1500.0), 52.0, 5.0],
		[Vector2(1500.0, 800.0), 42.0, 2.0],
	]


static func trench_points() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(1300.0, 960.0), Vector2(1560.0, 1120.0),
		Vector2(1840.0, 1230.0), Vector2(2130.0, 1330.0)])


static func _noise(sd: int, freq: float, oct: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oct
	return n


## Returns Vector2(distance to polyline, s along polyline 0..1)
static func trench_query(p: Vector2, pts: PackedVector2Array) -> Vector2:
	var total := 0.0
	var seg_len: Array[float] = []
	for i in range(pts.size() - 1):
		var l := pts[i].distance_to(pts[i + 1])
		seg_len.append(l)
		total += l
	var best_d := 1e9
	var best_s := 0.0
	var acc := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var q := a + ab * u
		var d := p.distance_to(q)
		if d < best_d:
			best_d = d
			best_s = (acc + u * seg_len[i]) / total
		acc += seg_len[i]
	return Vector2(best_d, best_s)


static func trench_floor(s: float) -> float:
	return lerpf(-21.0, -28.6, pow(s, 1.1))


static func trench_point_at(pts: PackedVector2Array, s: float) -> Vector2:
	var total := 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	var target := s * total
	var acc := 0.0
	for i in range(pts.size() - 1):
		var l := pts[i].distance_to(pts[i + 1])
		if acc + l >= target:
			return pts[i].lerp(pts[i + 1], (target - acc) / l)
		acc += l
	return pts[pts.size() - 1]


static func build_terrain(seed_value: int = SEED) -> Terrain:
	var terr := Terrain.new(200, 140)
	var n1 := _noise(seed_value, 0.0011, 4)
	var n2 := _noise(seed_value + 11, 0.0045, 3)
	var n3 := _noise(seed_value + 23, 0.013, 2)
	var nj := _noise(seed_value + 37, 0.02, 2)
	var stk := stacks()
	var tp := trench_points()
	for j in range(terr.rows):
		for i in range(terr.cols):
			var p := Vector2((float(i) + 0.5) * Terrain.CELL, (float(j) + 0.5) * Terrain.CELL)
			var hgt := -16.5 + 5.0 * n1.get_noise_2d(p.x, p.y) + 1.0 * n2.get_noise_2d(p.x, p.y) \
				+ 0.25 * n3.get_noise_2d(p.x, p.y)
			# shallow shoals ring every sea-stack
			for sk in stk:
				var sc0: Vector2 = sk[0]
				var sr0: float = sk[1]
				hgt += 5.5 * (1.0 - smoothstep(sr0 * 0.8, sr0 * 5.5, p.distance_to(sc0)))
			# trench
			var tq := trench_query(p, tp)
			if tq.x < TRENCH_W:
				var carve := 1.0 - smoothstep(TRENCH_W * 0.30, TRENCH_W, tq.x)
				var fl := trench_floor(tq.y)
				if fl < hgt:
					hgt = lerpf(hgt, fl, carve)
			# harbor lagoon: a shallow cone (never steeper than LAGOON_SLOPE) so tier-1 legs can always wade out
			var dh := p.distance_to(HARBOR)
			var cone := -29.0 + LAGOON_SLOPE * maxf(0.0, dh - LAGOON_FLAT)
			hgt = _smin(hgt, cone, 2.0)
			# sea-stacks
			for s in stk:
				var c: Vector2 = s[0]
				var r: float = s[1]
				var pk: float = s[2]
				var d := p.distance_to(c)
				if d < r:
					var k := 1.0 - d / r
					var jag := 0.8 + 0.35 * absf(nj.get_noise_2d(p.x, p.y))
					hgt += (pk + 16.5) * pow(k, 0.75) * jag
			terr.set_cell(i, j, clampf(hgt, Terrain.HMIN + 1.0, Terrain.HMAX - 0.5))
	return terr


static func _pick(rng: RandomNumberGenerator, terr: Terrain, rect: Rect2, hmin: float, hmax: float,
		max_slope: float, avoid: Array[Vector2], min_sep: float) -> Vector2:
	for _k in range(900):
		var p := Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y))
		var hh := terr.height_at(p)
		if hh < hmin or hh > hmax:
			continue
		if terr.gradient_at(p).length() > max_slope:
			continue
		var ok := true
		for a in avoid:
			if a.distance_to(p) < min_sep:
				ok = false
				break
		if ok:
			return p
	push_warning("WorldGen._pick fallback for rect %s" % [rect])
	return rect.get_center()


static func build(seed_value: int = SEED) -> Dictionary:
	var terr := build_terrain(seed_value)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var spots: Array[Spot] = []
	var creatures: Array[Creature] = []
	var hazards: Array[Dictionary] = []
	var avoid: Array[Vector2] = [HARBOR, PIER_POS, START_POS]
	var tp := trench_points()
	var stk := stacks()

	# --- pier + relay -----------------------------------------------------------------
	var pier := Spot.new("pier", Spot.Kind.PIER, PIER_POS)
	pier.title = "Sanctuary Pier"
	pier.radius = 95.0
	pier.revealed = true
	spots.append(pier)

	var rs: Array = stk[5]
	var rc: Vector2 = rs[0]
	var relay := Spot.new("relay_1", Spot.Kind.RELAY, rc + Vector2(-1.0, 0.25).normalized() * (0.30 * float(rs[1])))
	relay.title = "Abandoned Lighthouse Relay"
	relay.radius = 105.0
	relay.revealed = true
	spots.append(relay)
	avoid.append(relay.pos)

	# --- wrecks and vaults -------------------------------------------------------------
	var obs_pos := trench_point_at(tp, 0.24) + Vector2(0.0, -34.0)
	var obs := Spot.new("vault_observatory", Spot.Kind.VAULT, obs_pos)
	obs.title = "Trench Observatory Pod"
	obs.loot = {"tablet": 2, "scrap": 4}
	obs.radius = 52.0
	obs.floor_h = terr.height_at(obs_pos)
	spots.append(obs)
	avoid.append(obs_pos)

	var defs: Array = [
		# id, kind, title, rect, hmin, hmax, loot
		["vault_research", Spot.Kind.VAULT, "Half-buried Research Vessel", Rect2(620, 360, 380, 330), -14.5, -9.5,
			{"tablet": 2, "scrap": 5}],
		["wreck_ferry", Spot.Kind.WRECK, "Drowned Ferry", Rect2(420, 1040, 300, 260), -11.0, -6.0, {"scrap": 8, "tablet": 1}],
		["vault_tender", Spot.Kind.VAULT, "Beacon Tender", Rect2(1000, 780, 520, 340), -22.0, -18.5, {"tablet": 1, "scrap": 6}],
		["wreck_barge", Spot.Kind.WRECK, "Salt Barge", Rect2(1000, 700, 760, 520), -25.0, -22.0, {"scrap": 9, "tablet": 1}],
	]
	var wreck_positions: Array[Vector2] = []
	for d in defs:
		var p := _pick(rng, terr, d[3], d[4], d[5], 0.035, avoid, 170.0)
		var sp := Spot.new(d[0], d[1], p)
		sp.title = d[2]
		sp.loot = (d[6] as Dictionary).duplicate()
		sp.radius = 52.0
		sp.work_time = 2.2
		sp.floor_h = terr.height_at(p)
		spots.append(sp)
		avoid.append(p)
		wreck_positions.append(p)

	var lens_pos := trench_point_at(tp, 0.80)
	var lens := Spot.new("lens_1", Spot.Kind.LENS, lens_pos)
	lens.title = "Astrolabe Lens Vault"
	lens.loot = {"lens": 1}
	lens.radius = 56.0
	lens.floor_h = terr.height_at(lens_pos)
	spots.append(lens)
	avoid.append(lens_pos)

	for i in range(3):
		var p := _pick(rng, terr, Rect2(300, 300, 1800, 1200), -19.0, -12.0, 0.035, avoid, 200.0)
		var st := Spot.new("stele_%d" % i, Spot.Kind.STELE, p)
		st.title = "Salt-Glass Stele"
		st.loot = {"tablet": 1}
		st.radius = 40.0
		st.work_time = 1.8
		st.floor_h = terr.height_at(p)
		spots.append(st)
		avoid.append(p)

	# --- loose salvage -------------------------------------------------------------------
	for i in range(24):
		var p := _pick(rng, terr, Rect2(120, 120, 2160, 1440), -26.0, -3.5, 0.04, avoid, 95.0)
		var sc := Spot.new("scrap_%02d" % i, Spot.Kind.SCRAP, p)
		sc.title = "Scrap Pile"
		sc.loot = {"scrap": 3}
		sc.radius = 34.0
		sc.work_time = 1.0
		sc.floor_h = terr.height_at(p)
		spots.append(sc)
		avoid.append(p)
	for i in range(12):
		var p := _pick(rng, terr, Rect2(120, 120, 2160, 1440), -26.0, -10.0, 0.04, avoid, 95.0)
		var o := Spot.new("ore_%02d" % i, Spot.Kind.ORE, p)
		o.title = "Mineral Vein"
		o.loot = {"ore": 2}
		o.radius = 34.0
		o.work_time = 1.5
		o.floor_h = terr.height_at(p)
		spots.append(o)
		avoid.append(p)

	# --- creatures -----------------------------------------------------------------------
	for i in range(wreck_positions.size()):
		var hp := wreck_positions[i] + Vector2.from_angle(float(i) * 1.7) * 70.0
		var hk := Creature.new("husk_%d" % i, Creature.Kind.HUSK, hp)
		hk.roam = 85.0
		hk.heading = float(i)
		creatures.append(hk)
	var eel_a := Creature.new("eel_0", Creature.Kind.EEL, trench_point_at(tp, 0.55))
	var eel_b := Creature.new("eel_1", Creature.Kind.EEL, trench_point_at(tp, 0.90))
	eel_a.roam = 150.0
	eel_b.roam = 130.0
	creatures.append(eel_a)
	creatures.append(eel_b)
	var avoid_c: Array[Vector2] = avoid.duplicate()
	for i in range(7):
		var p := _pick(rng, terr, Rect2(420, 240, 1800, 1200), -25.0, -9.0, 0.035, avoid_c, 150.0)
		if p.distance_to(START_POS) < 380.0:
			p = _pick(rng, terr, Rect2(900, 240, 1300, 1200), -25.0, -9.0, 0.035, avoid_c, 150.0)
		creatures.append(Creature.new("anem_%d" % i, Creature.Kind.ANEMONE, p))
		avoid_c.append(p)

	# --- hazards -------------------------------------------------------------------------
	for i in range(5):
		var p := _pick(rng, terr, Rect2(500, 300, 1700, 1100), -25.0, -14.0, 0.03, avoid_c, 140.0)
		hazards.append({"kind": "brine", "pos": p, "r": rng.randf_range(30.0, 44.0), "id": "brine_%d" % i})
		avoid_c.append(p)
	for i in range(5):
		var p := _pick(rng, terr, Rect2(500, 300, 1700, 1100), -24.0, -12.0, 0.03, avoid_c, 140.0)
		hazards.append({"kind": "silt", "pos": p, "r": 38.0, "id": "silt_%d" % i, "revealed": false,
			"timer": 0.0, "hole": false})
		avoid_c.append(p)

	return {"terrain": terr, "spots": spots, "creatures": creatures, "hazards": hazards}
