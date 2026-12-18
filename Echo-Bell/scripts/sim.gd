extends RefCounted
## All Echo Bell game logic. No nodes. Step it with step(dt, input) and read
## the public fields; one-shot happenings are appended to `events`.
##
## input keys: thrust -1..1, turn -1..1 (+ right), ballast -1..1 (+ blow/rise),
## aim_yaw, aim_pitch (radians), actions: Array[String]

const R = preload("res://scripts/rules.gd")
const World = preload("res://scripts/world.gd")

# ---------------------------------------------------------------- set-up data
var profile: Dictionary = {}
var contract: Dictionary = {}
var world
var rng := RandomNumberGenerator.new()
var enemies_enabled := true
var guided := true

# ---------------------------------------------------------------- run state
var t := 0.0
var finished := false
var result := ""
var summary_data: Dictionary = {}
var events: Array = []

# bell
var pos := Vector3(0, -2, 0)
var vel := Vector3.ZERO
var heading := 0.0
var thrust := 0.0
var turn_v := 0.0
var aim_yaw := 0.0
var aim_pitch := 0.0
var ballast := 0.5
var breakers: Array = [true, true, true, true]   # propulsion, floodlights, sonar, scrubber
var saved_breakers: Array = [true, true, true, true]
var battery := 220.0
var battery_cap := 220.0
var oxygen := 100.0
var o2_total := 780.0
var hull := 100.0
var hull_rating := 80.0
var wide_mode := true
var ping_cd := 0.0
var emp_t := 0.0
var blow_t := 0.0
var blow_charges := 2
var decoys_left := 2
var foam_left := 3
var shake := 0.0
var max_depth := 0.0
var thrust_noise_mult := 1.0
var claw_speed := 1.0
var cargo: Array = []         # {type, id}
var leaks: Array = []         # {ang, sev}
var pings: Array = []         # {pos, dir, wide, t, range, dur, cos}
var decoys: Array = []
var items: Array = []
var eels: Array = []
var jellies: Array = []
var stalkers: Array = []
var claw := {"active": false, "item": -1, "t": 0.0, "need": 0.0, "phase": ""}
var noise_level := 0.0
var burst := 0.0
var cont_noise := 0.0
var woke := false
var bites := 0
var tremor_at := 100.0
var tremor_t := 0.0
var tremor_done := false
var next_id := 1
var creak_t := 0.0
var glide_cd := 0.0
var flood_hold := false


# ================================================================ set-up
func setup(p_profile: Dictionary, contract_id: String, p_seed: int = -1) -> void:
	profile = p_profile
	for c in R.CONTRACTS:
		if c["id"] == contract_id:
			contract = c
	var sd := p_seed
	if sd < 0:
		sd = int(contract["seed"]) + int(profile.get("dives", 0)) * 101
	rng.seed = sd
	world = World.new(sd, contract_id)
	var up: Dictionary = profile.get("upgrades", {})
	var tier := 0
	if up.get("hull1", false):
		tier = 1
	if up.get("hull2", false):
		tier = 2
	hull_rating = R.HULL_RATING[tier]
	battery_cap = R.BATT_CAP * (1.4 if up.get("battery1", false) else 1.0)
	battery = battery_cap
	thrust_noise_mult = 0.5 if up.get("thruster1", false) else 1.0
	claw_speed = 1.4 if up.get("claw1", false) else 1.0
	o2_total = R.O2_SECONDS * (1.25 if up.get("tank1", false) else 1.0)
	hull = float(profile.get("hull", 100.0))
	decoys_left = int(profile.get("decoys", R.START_DECOYS))
	foam_left = int(profile.get("foam", R.START_FOAM))
	blow_charges = R.BLOW_CHARGES
	pos = Vector3(world.center_x(0.0), -2.0, 0.0)
	tremor_at = rng.randf_range(80.0, 150.0)
	_spawn_items()
	if enemies_enabled:
		_spawn_enemies()


func _add_item(type: String, p: Vector3, lock: String = "none") -> void:
	items.append({"id": next_id, "type": type, "pos": p, "lock": lock, "taken": false, "falling": false})
	next_id += 1


func _lane_item(type: String, z: float, side: float, lift: float = 0.8, lock: String = "none") -> void:
	var x: float = world.center_x(z) + side
	_add_item(type, Vector3(x, world.floor_at(x, z) + lift, z), lock)


func _wreck_item(type: String, kind: String, local: Vector3, lock: String = "none") -> void:
	var w: Dictionary = world.wreck_by_kind(kind)
	if w.is_empty():
		return
	_add_item(type, world.wreck_world(w, local), lock)


func _spawn_items() -> void:
	var cid: String = contract["id"]
	var sc := 0
	if cid == "shallow":
		_lane_item("safe", 88.0, 11.0, 1.0, "chain")
		for z in [34.0, 52.0, 77.0, 100.0, 118.0, 134.0]:
			_lane_item("scrap", z, rng.randf_range(-12.0, 12.0))
		_lane_item("copper", 44.0, -9.0)
		_lane_item("copper", 122.0, 8.0)
		_lane_item("helmet", 106.0, -14.0)
		_wreck_item("crate", "trawler", Vector3(4.0, 1.4, 2.0))
	elif cid == "boxes":
		_wreck_item("box", "freighter", Vector3(7.1, 3.5, -9.0), "hatch")
		_wreck_item("box", "freighter", Vector3(7.1, 3.5, 13.0), "hatch")
		for z in [165.0, 188.0, 222.0, 275.0, 296.0]:
			_lane_item("scrap", z, rng.randf_range(-11.0, 11.0))
		for z in [176.0, 238.0, 284.0]:
			_lane_item("copper", z, rng.randf_range(-12.0, 12.0))
		_lane_item("crate", 205.0, 12.0)
		_lane_item("helmet", 232.0, -13.0)
		_lane_item("crate", 290.0, -10.0)
	elif cid == "caldera1":
		_wreck_item("log", "caldera", Vector3(5.9, 5.0, -19.0), "hatch")
		_wreck_item("ti", "caldera", Vector3(6.4, 3.0, 17.0))
		for z in [312.0, 350.0, 372.0, 408.0]:
			_lane_item("scrap", z, rng.randf_range(-10.0, 10.0))
		_lane_item("copper", 330.0, 9.0)
		_lane_item("copper", 400.0, -8.0)
		_lane_item("crate", 345.0, -12.0)
	sc += 0


func _spawn_enemies() -> void:
	var cid: String = contract["id"]
	if cid == "shallow":
		_add_eel(96.0, "sleep")
	elif cid == "boxes":
		_add_eel(210.0, "roam")
		for z in [150.0, 192.0, 232.0, 270.0]:
			_add_jelly(z, rng.randf_range(-9.0, 9.0))
	elif cid == "caldera1":
		_add_eel(330.0, "roam")
		_add_stalker(384.0)
		for z in [298.0, 346.0, 372.0]:
			_add_jelly(z, rng.randf_range(-9.0, 9.0))


func _add_eel(z: float, state: String) -> void:
	var x: float = world.center_x(z) + 6.0
	var p := Vector3(x, world.floor_at(x, z) + 7.0, z)
	eels.append({"pos": p, "dir": Vector3(0, 0, 1), "state": state, "state_t": 0.0, "home": p, "home_z": z,
		"wp": p, "target": p, "speed": 0.0, "heard": -99.0, "angle": 0.0, "cool": 0.0})


func _add_jelly(z: float, side: float) -> void:
	var x: float = world.center_x(z) + side
	var p := Vector3(x, world.floor_at(x, z) + rng.randf_range(5.0, 12.0), z)
	jellies.append({"pos": p, "cd": 0.0, "n": rng.randi_range(4, 6), "ph": rng.randf() * TAU})


func _add_stalker(z: float) -> void:
	var x: float = world.center_x(z)
	var p := Vector3(x, world.floor_at(x, z) + 3.2, z)
	stalkers.append({"pos": p, "dir": Vector3(0, 0, 1), "state": "patrol", "state_t": 0.0, "home_z": z,
		"wp": p, "speed": 0.0, "lost_t": 0.0, "cool": 0.0})


# ================================================================ queries
func depth() -> float:
	return maxf(0.0, -pos.y)


func zone() -> int:
	return R.zone_index(depth())


func aim_dir() -> Vector3:
	var yw := heading + aim_yaw
	return Vector3(sin(yw) * cos(aim_pitch), sin(aim_pitch), cos(yw) * cos(aim_pitch)).normalized()


func forward() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))


func power_on(i: int) -> bool:
	return bool(breakers[i]) and emp_t <= 0.0 and battery > 0.0


func cargo_weight() -> float:
	var w := 0.0
	for c in cargo:
		w += float(R.ITEMS[c["type"]]["weight"])
	return w


func cargo_count(type: String) -> int:
	var n := 0
	for c in cargo:
		if c["type"] == type:
			n += 1
	return n


func targets_status() -> Array:
	var out: Array = []
	for tg in contract["targets"]:
		out.append({"type": tg["type"], "need": tg["n"], "have": mini(cargo_count(tg["type"]), int(tg["n"]))})
	return out


func targets_done() -> bool:
	for s in targets_status():
		if int(s["have"]) < int(s["need"]):
			return false
	return true


func heat() -> float:
	var h := 0.0
	if power_on(1):
		h += 3.0
	h += 2.0 * absf(thrust)
	if power_on(2):
		h += 0.6
	if power_on(3):
		h += 0.5
	return h


func say(text: String, dur: float = 4.0) -> void:
	events.append({"t": "say", "text": text, "dur": dur})


func ev(kind: String, data: Dictionary = {}) -> void:
	var d := data.duplicate()
	d["t"] = kind
	events.append(d)


func closest_threat() -> float:
	var best := 9999.0
	for e in eels:
		best = minf(best, pos.distance_to(e["pos"]))
	for s in stalkers:
		best = minf(best, pos.distance_to(s["pos"]))
	return best


func _noise(amount: float) -> void:
	burst = maxf(burst, amount)


# ================================================================ main step
func step(dt: float, inp: Dictionary) -> void:
	if finished:
		return
	t += dt
	shake = maxf(0.0, shake - dt * 1.4)
	glide_cd = maxf(0.0, glide_cd - dt)
	ping_cd = maxf(0.0, ping_cd - dt)
	emp_t = maxf(0.0, emp_t - dt)
	blow_t = maxf(0.0, blow_t - dt)
	aim_yaw = clampf(float(inp.get("aim_yaw", aim_yaw)), -R.AIM_YAW_MAX, R.AIM_YAW_MAX)
	aim_pitch = clampf(float(inp.get("aim_pitch", aim_pitch)), -R.AIM_PITCH_MAX, R.AIM_PITCH_MAX)
	for a in inp.get("actions", []):
		_action(String(a), inp)
	_controls(dt, inp)
	_dynamics(dt)
	_collide()
	_systems(dt)
	_noise_tick(dt)
	_items_tick(dt)
	_decoys_tick(dt)
	_claw_tick(dt)
	_pings_tick(dt)
	_tremor_tick(dt)
	if enemies_enabled:
		_creatures(dt)
	_check_end()


# ---------------------------------------------------------------- actions
func _action(a: String, inp: Dictionary) -> void:
	match a:
		"ping":
			_fire_ping()
		"mode":
			wide_mode = not wide_mode
			ev("mode", {"wide": wide_mode})
		"claw":
			_claw_press()
		"decoy":
			_launch_decoy()
		"foam":
			patch_leak(int(inp.get("leak", -1)))
		"blow":
			_blow()
		"drop":
			drop_cargo(int(inp.get("drop_idx", -1)))
		"silent":
			_silent_running()
		"b0", "b1", "b2", "b3":
			var i := int(a.substr(1))
			breakers[i] = not breakers[i]
			ev("breaker", {"i": i, "on": breakers[i]})


func _silent_running() -> void:
	if breakers[0] or breakers[1] or breakers[2]:
		saved_breakers = breakers.duplicate()
		breakers = [false, false, false, true]
		say("SILENT RUNNING. Drifting.", 3.0)
	else:
		breakers = saved_breakers.duplicate()
		say("Power restored.", 2.5)
	ev("breaker", {"i": -1, "on": false})


func _fire_ping() -> void:
	if not power_on(2):
		ev("ping_fail")
		if emp_t > 0.0:
			say("SONAR OFFLINE. Breakers tripped.", 2.5)
		elif not breakers[2]:
			say("SONAR BREAKER IS OFF.", 2.5)
		return
	if ping_cd > 0.0:
		ev("ping_fail")
		return
	var dir := aim_dir()
	var p := {"pos": pos, "dir": dir, "wide": wide_mode, "t": 0.0}
	if wide_mode:
		p["range"] = R.WIDE_RANGE
		p["dur"] = R.WIDE_DUR
		p["cos"] = -1.0
		ping_cd = R.WIDE_CD
		battery = maxf(0.0, battery - R.PING_COST_WIDE)
		_noise(R.NOISE_PING_WIDE)
	else:
		p["range"] = R.NARROW_RANGE
		p["dur"] = R.NARROW_DUR
		p["cos"] = R.NARROW_COS
		ping_cd = R.NARROW_CD
		battery = maxf(0.0, battery - R.PING_COST_NARROW)
		_noise(R.NOISE_PING_NARROW)
	pings.append(p)
	if pings.size() > 2:
		pings.pop_front()
	ev("ping", {"wide": wide_mode})


func _launch_decoy() -> void:
	if decoys_left <= 0:
		say("NO DECOY BUOYS LEFT.", 2.5)
		return
	decoys_left -= 1
	var dir := aim_dir()
	decoys.append({"pos": pos + dir * 3.0, "dir": dir, "dist": 0.0, "t": R.DECOY_TIME, "tick": 0.0})
	ev("decoy")
	say("Decoy away.", 2.0)


func _blow() -> void:
	if blow_charges <= 0:
		say("BLOW VALVE EMPTY.", 2.5)
		return
	blow_charges -= 1
	blow_t = R.BLOW_TIME
	_noise(R.NOISE_BLOW)
	ev("blow")
	say("EMERGENCY BLOW! Everything can hear you.", 3.5)


func patch_leak(idx: int = -1) -> void:
	if leaks.is_empty():
		say("No leaks to seal.", 2.0)
		return
	if foam_left <= 0:
		say("OUT OF PATCH FOAM.", 2.5)
		return
	var i := idx
	if i < 0 or i >= leaks.size():
		i = 0
	leaks.remove_at(i)
	foam_left -= 1
	_noise(R.NOISE_FOAM)
	ev("foam")


func drop_cargo(idx: int = -1) -> void:
	if cargo.is_empty():
		say("Rack is empty.", 2.0)
		return
	var pick := idx
	if pick < 0 or pick >= cargo.size():
		pick = 0
		var worst := 1e9
		for i in range(cargo.size()):
			var ty: String = cargo[i]["type"]
			var v := float(R.ITEMS[ty]["value"])
			if ty == "log" or ty == "ti":
				v = 9999.0
			var ratio := v / float(R.ITEMS[ty]["weight"])
			if ratio < worst:
				worst = ratio
				pick = i
	var c: Dictionary = cargo[pick]
	cargo.remove_at(pick)
	_add_item(String(c["type"]), pos + Vector3(0, -1.5, 0), "none")
	items[items.size() - 1]["falling"] = true
	ev("dropped", {"type": c["type"]})
	say("Dropped " + String(R.ITEMS[c["type"]]["name"]) + ".", 2.5)


# ---------------------------------------------------------------- controls / physics
func _controls(dt: float, inp: Dictionary) -> void:
	var tin := clampf(float(inp.get("thrust", 0.0)), -1.0, 1.0)
	var uin := clampf(float(inp.get("turn", 0.0)), -1.0, 1.0)
	if not power_on(0):
		tin = 0.0
		uin = 0.0
	thrust = move_toward(thrust, tin, dt * 3.5)
	turn_v = move_toward(turn_v, uin * R.TURN_RATE, dt * 3.0)
	heading = wrapf(heading + turn_v * dt, -PI, PI)
	aim_yaw = clampf(float(inp.get("aim_yaw", 0.0)), -R.AIM_YAW_MAX, R.AIM_YAW_MAX)
	aim_pitch = clampf(float(inp.get("aim_pitch", 0.0)), -R.AIM_PITCH_MAX, R.AIM_PITCH_MAX)
	var bdir := clampf(float(inp.get("ballast", 0.0)), -1.0, 1.0)
	ballast = clampf(ballast + bdir * R.BALLAST_RATE * dt, 0.0, 1.0)
	flood_hold = absf(bdir) > 0.05


func current_vec() -> Vector3:
	if contract.get("mod", "none") != "current":
		return Vector3.ZERO
	var a := 0.5 + 0.4 * sin(t * 0.04)
	return Vector3(cos(t * 0.021), 0.0, sin(t * 0.021) * 0.6) * a * 0.9


func _in_vent() -> bool:
	for v in world.vents:
		var d := Vector2(pos.x - float(v["x"]), pos.z - float(v["z"])).length()
		var vy: float = v["y"]
		if d < float(v["r"]) + (pos.y - vy) * 0.12 and pos.y > vy - 2.0 and pos.y < vy + 45.0:
			return true
	return false


func _dynamics(dt: float) -> void:
	var f := forward()
	var k := 1.0 if thrust >= 0.0 else R.REVERSE_FACTOR
	vel.x += f.x * thrust * R.THRUST_ACC * k * dt
	vel.z += f.z * thrust * R.THRUST_ACC * k * dt
	var cur := current_vec()
	vel.x += cur.x * dt
	vel.z += cur.z * dt
	vel.x -= vel.x * R.DRAG_H * dt
	vel.z -= vel.z * R.DRAG_H * dt
	var hs := Vector2(vel.x, vel.z)
	if hs.length() > R.MAX_SPEED:
		hs = hs.normalized() * R.MAX_SPEED
		vel.x = hs.x
		vel.z = hs.y
	if blow_t > 0.0:
		ballast = move_toward(ballast, 1.0, dt * 1.4)
	var av := (ballast - 0.5) * 2.0 * R.BALLAST_ACC - cargo_weight() * R.CARGO_ACC - float(leaks.size()) * 0.08
	if blow_t > 0.0:
		av += R.BLOW_ACC
	if _in_vent():
		av += 2.9
	vel.y += av * dt
	vel.y -= vel.y * R.DRAG_V * dt
	pos += vel * dt
	if pos.y > -0.3 and not finished:
		pos.y = -0.3
		if vel.y > 0.0:
			vel.y = 0.0
	if not world.in_bounds(pos):
		pos.x = clampf(pos.x, R.X0 + 6.0, R.X1 - 6.0)
		pos.z = clampf(pos.z, R.Z0 + 6.0, R.Z1 - 6.0)
		vel.x *= 0.3
		vel.z *= 0.3
	max_depth = maxf(max_depth, depth())


func _impact(speed: float, normal: Vector3) -> void:
	if speed > 1.1:
		var dmg := clampf((speed - 1.1) * 2.6, 0.0, 14.0)
		_noise(R.NOISE_SCRAPE * clampf(speed / 4.0, 0.3, 1.0))
		ev("scrape", {"v": speed})
		if dmg > 1.5:
			damage(dmg, "rock")
			shake = maxf(shake, 0.4)
	elif speed > 0.3:
		_noise(R.NOISE_SCRAPE * 0.35)
		ev("scrape", {"v": speed})
	vel -= normal * normal.dot(vel) * 1.2


func _collide() -> void:
	# terrain: treat the surface under the bell as a plane
	var fy: float = world.floor_at(pos.x, pos.z)
	var n: Vector3 = world.slope_normal(pos.x, pos.z)
	var clear := (pos.y - fy) * n.y
	if clear < R.BELL_R:
		var pen := R.BELL_R - clear
		pos += n * pen
		var vn := vel.dot(n)
		if vn < 0.0:
			_impact(-vn, n)
		elif vel.length() > 1.0 and clear < R.BELL_R * 0.85:
			_noise(R.NOISE_SCRAPE * 0.25)
	# rock pillars
	for p in world.pillars:
		var base: float = p["base"]
		var top: float = p["top"]
		if pos.y < base - R.BELL_R or pos.y > top + R.BELL_R:
			continue
		var dx := pos.x - float(p["x"])
		var dz := pos.z - float(p["z"])
		var d := sqrt(dx * dx + dz * dz)
		var rr: float = float(p["r"]) * (1.0 - 0.3 * clampf((pos.y - base) / maxf(1.0, top - base), 0.0, 1.0))
		if d < rr + R.BELL_R:
			var nn := Vector3(dx, 0.0, dz).normalized() if d > 0.001 else Vector3(1, 0, 0)
			pos.x = float(p["x"]) + nn.x * (rr + R.BELL_R)
			pos.z = float(p["z"]) + nn.z * (rr + R.BELL_R)
			var vn2 := vel.dot(nn)
			if vn2 < 0.0:
				_impact(-vn2, nn)
	# wrecks (oriented boxes)
	for w in world.wrecks:
		var wp: Vector3 = w["pos"]
		var bs := Basis(Vector3.UP, float(w["yaw"]))
		var local: Vector3 = bs.inverse() * (pos - wp)
		for b in w["boxes"]:
			var c: Vector3 = b["c"]
			var h: Vector3 = b["h"]
			var q := local - c
			var cl := Vector3(clampf(q.x, -h.x, h.x), clampf(q.y, -h.y, h.y), clampf(q.z, -h.z, h.z))
			var diff := q - cl
			var dist := diff.length()
			if dist < R.BELL_R:
				var nl: Vector3
				if dist > 0.001:
					nl = diff / dist
				else:
					var px := h.x - absf(q.x)
					var py := h.y - absf(q.y)
					var pz := h.z - absf(q.z)
					if py <= px and py <= pz:
						nl = Vector3(0, signf(q.y) if q.y != 0.0 else 1.0, 0)
					elif px <= pz:
						nl = Vector3(signf(q.x) if q.x != 0.0 else 1.0, 0, 0)
					else:
						nl = Vector3(0, 0, signf(q.z) if q.z != 0.0 else 1.0)
					dist = -minf(px, minf(py, pz))
				var nw: Vector3 = bs * nl
				pos += nw * (R.BELL_R - dist)
				local = bs.inverse() * (pos - wp)
				var vn3 := vel.dot(nw)
				if vn3 < 0.0:
					_impact(-vn3, nw)


func damage(amount: float, src: String) -> void:
	hull = maxf(0.0, hull - amount)
	shake = maxf(shake, clampf(amount / 18.0, 0.2, 1.0))
	ev("hit", {"amount": amount, "src": src})
	var nl := int(amount / 7.0)
	for i in range(nl):
		if leaks.size() < 6:
			leaks.append({"ang": rng.randf() * TAU, "sev": rng.randf_range(0.6, 1.0)})


# ---------------------------------------------------------------- power, air, pressure
func _systems(dt: float) -> void:
	var draw := 0.0
	if power_on(0):
		draw += R.DRAW_PROP * (0.1 + 0.9 * absf(thrust))
	if power_on(1):
		draw += R.DRAW_LIGHTS
	if power_on(2):
		draw += R.DRAW_SONAR
	if power_on(3):
		draw += R.DRAW_SCRUB
	battery = maxf(0.0, battery - draw * dt)
	if battery <= 0.0 and (breakers[0] or breakers[1] or breakers[2] or breakers[3]):
		say("BATTERY DEAD. Blackout.", 4.0)
		ev("blackout")
		breakers = [false, false, false, false]
	var o2rate := 100.0 / o2_total
	if not power_on(3):
		o2rate *= R.O2_NO_SCRUB_MULT
	oxygen = maxf(0.0, oxygen - o2rate * dt)
	# pressure
	var rating := hull_rating
	var dep := depth()
	if dep > rating:
		var over := dep - rating
		hull = maxf(0.0, hull - over * 0.045 * dt)
		creak_t -= dt
		if creak_t <= 0.0:
			creak_t = 2.0
			ev("creak")
			if rng.randf() < 0.3:
				damage(3.0, "pressure")
		shake = maxf(shake, 0.15)
	elif dep > rating - 12.0:
		creak_t -= dt
		if creak_t <= 0.0:
			creak_t = 4.0
			ev("creak")
	for l in leaks:
		hull = maxf(0.0, hull - float(l["sev"]) * 0.11 * dt)
	if emp_t > 0.0:
		pass


func _noise_tick(dt: float) -> void:
	burst = maxf(0.0, burst - R.NOISE_DECAY * dt)
	var c := 0.0
	if power_on(0):
		c += R.NOISE_THRUST * absf(thrust) * thrust_noise_mult
	if power_on(3):
		c += R.NOISE_SCRUB
	if flood_hold:
		c += 7.0
	if claw["active"]:
		c = maxf(c, float(claw.get("noise", R.NOISE_CLAW)))
	cont_noise = c
	noise_level = maxf(burst, c)


func noise_sources() -> Array:
	var out: Array = [{"pos": pos, "loud": noise_level, "kind": "bell"}]
	for d in decoys:
		out.append({"pos": d["pos"], "loud": R.NOISE_DECOY, "kind": "decoy"})
	return out


# ---------------------------------------------------------------- items & decoys
func _items_tick(dt: float) -> void:
	for it in items:
		if it["falling"] and not it["taken"]:
			var p: Vector3 = it["pos"]
			p.y -= 3.0 * dt
			var fy: float = world.floor_at(p.x, p.z) + 0.8
			if p.y <= fy:
				p.y = fy
				it["falling"] = false
			it["pos"] = p


func _decoys_tick(dt: float) -> void:
	var keep: Array = []
	for d in decoys:
		d["t"] = float(d["t"]) - dt
		var p: Vector3 = d["pos"]
		if float(d["dist"]) < R.DECOY_RANGE:
			var step_v: Vector3 = (d["dir"] as Vector3) * 9.0 * dt
			p += step_v
			d["dist"] = float(d["dist"]) + step_v.length()
		else:
			p.y -= 1.2 * dt
		p.y = maxf(p.y, world.floor_at(p.x, p.z) + 0.6)
		d["pos"] = p
		d["tick"] = float(d["tick"]) - dt
		if float(d["tick"]) <= 0.0:
			d["tick"] = 0.6
			ev("decoy_tick", {"pos": p})
		if float(d["t"]) > 0.0:
			keep.append(d)
	decoys = keep


# ---------------------------------------------------------------- claw
func _claw_press() -> void:
	if claw["active"]:
		claw["active"] = false
		ev("claw_stop")
		say("Claw retracted.", 1.8)
		return
	if emp_t > 0.0 or battery <= 0.0:
		say("NO POWER TO THE CLAW.", 2.5)
		return
	if cargo.size() >= R.MAX_CARGO:
		say("RACK FULL. Drop something.", 2.8)
		return
	var aim := aim_dir()
	var cp := pos + aim * 2.4
	var best := -1
	var bd := 1e9
	for i in range(items.size()):
		var it: Dictionary = items[i]
		if it["taken"] or it["falling"]:
			continue
		var ip: Vector3 = it["pos"]
		var d := ip.distance_to(cp)
		if d > 8.0:
			continue
		var to := (ip - pos).normalized()
		if to.dot(aim) < 0.45:
			continue
		if d < bd:
			bd = d
			best = i
	if best < 0:
		ev("claw_miss")
		say("NOTHING IN REACH. Aim at it and close in.", 2.8)
		return
	var lock: String = items[best]["lock"]
	claw["active"] = true
	claw["item"] = best
	claw["t"] = 0.0
	if lock == "chain":
		claw["phase"] = "cut"
		claw["need"] = 1.8
		claw["noise"] = R.NOISE_CHAIN
		say("Cutting the anchor chain.", 2.5)
	elif lock == "hatch":
		claw["phase"] = "pry"
		claw["need"] = 3.2
		claw["noise"] = R.NOISE_PRY
		say("Prying the rusted hatch. This is loud.", 3.0)
	else:
		claw["phase"] = "grab"
		claw["need"] = 1.4
		claw["noise"] = R.NOISE_CLAW
	ev("claw_start", {"phase": claw["phase"]})


func _claw_tick(dt: float) -> void:
	if not claw["active"]:
		return
	var i: int = claw["item"]
	if i < 0 or i >= items.size() or items[i]["taken"]:
		claw["active"] = false
		return
	var it: Dictionary = items[i]
	var ip: Vector3 = it["pos"]
	if ip.distance_to(pos) > 9.5 or emp_t > 0.0 or battery <= 0.0:
		claw["active"] = false
		ev("claw_stop")
		say("Lost the grip.", 2.0)
		return
	claw["t"] = float(claw["t"]) + dt * claw_speed
	if float(claw["t"]) < float(claw["need"]):
		return
	claw["t"] = 0.0
	var ph: String = claw["phase"]
	if ph == "cut" or ph == "pry":
		it["lock"] = "none"
		ev("claw_done", {"phase": ph})
		claw["phase"] = "grab"
		claw["need"] = 1.4
		claw["noise"] = R.NOISE_CLAW
		return
	# grab
	it["taken"] = true
	claw["active"] = false
	cargo.append({"type": it["type"], "id": it["id"]})
	ev("grabbed", {"type": it["type"]})
	var nm: String = R.ITEMS[it["type"]]["name"]
	var wt: float = R.ITEMS[it["type"]]["weight"]
	say("Secured: " + nm + ".  Bell is " + str(int(wt)) + " heavier.", 3.2)
	if targets_done():
		say("ALL TARGETS SECURED. Return to the surface.", 5.0)


# ---------------------------------------------------------------- pings
func _pings_tick(dt: float) -> void:
	var keep: Array = []
	for p in pings:
		p["t"] = float(p["t"]) + dt
		if float(p["t"]) < float(p["dur"]):
			keep.append(p)
	pings = keep


func _tremor_tick(dt: float) -> void:
	if not tremor_done and t >= tremor_at:
		tremor_done = true
		tremor_t = 3.5
		shake = 1.0
		_noise(R.NOISE_TREMOR)
		ev("tremor")
		say("TECTONIC TREMOR! The canyon is shifting.", 4.0)
	if tremor_t > 0.0:
		tremor_t -= dt
		shake = maxf(shake, 0.7)


# ---------------------------------------------------------------- creatures
func _steer(e: Dictionary, want: Vector3, speed: float, turn: float, dt: float) -> void:
	var p: Vector3 = e["pos"]
	var d: Vector3 = e["dir"]
	var to := want - p
	if to.length() > 0.01:
		d = d.slerp(to.normalized(), clampf(turn * dt, 0.0, 1.0)).normalized()
	var ahead := p + d * 12.0
	var fl: float = world.floor_at(ahead.x, ahead.z)
	if fl + 3.5 > ahead.y:
		d.y += 0.6 * dt * 4.0
		var cxv: float = world.center_x(ahead.z)
		d.x += clampf((cxv - ahead.x) * 0.01, -0.3, 0.3)
		d = d.normalized()
	e["dir"] = d
	e["speed"] = move_toward(float(e["speed"]), speed, 6.0 * dt)
	p += d * float(e["speed"]) * dt
	var fl2: float = world.floor_at(p.x, p.z) + 2.5
	if p.y < fl2:
		p.y = fl2
	p.y = minf(p.y, -4.0)
	p.x = clampf(p.x, R.X0 + 10.0, R.X1 - 10.0)
	p.z = clampf(p.z, R.Z0 + 10.0, R.Z1 - 10.0)
	e["pos"] = p


func _rand_wp(home_z: float, span: float, up_lo: float, up_hi: float) -> Vector3:
	var z := clampf(home_z + rng.randf_range(-span, span), 20.0, R.CANYON_LEN - 15.0)
	var x: float = world.center_x(z) + rng.randf_range(-12.0, 12.0)
	return Vector3(x, minf(world.floor_at(x, z) + rng.randf_range(up_lo, up_hi), -5.0), z)


func _creatures(dt: float) -> void:
	var srcs := noise_sources()
	for e in eels:
		_eel(e, srcs, dt)
	for s in stalkers:
		_stalker(s, dt)
	for j in jellies:
		_jelly(j, dt)


func _eel(e: Dictionary, srcs: Array, dt: float) -> void:
	var p: Vector3 = e["pos"]
	e["state_t"] = float(e["state_t"]) + dt
	e["cool"] = maxf(0.0, float(e["cool"]) - dt)
	var best := -1e9
	var bp := p
	var bkind := ""
	for s in srcs:
		var sp: Vector3 = s["pos"]
		var q: float = float(s["loud"]) - p.distance_to(sp) * R.NOISE_ATTEN
		if q > best:
			best = q
			bp = sp
			bkind = String(s["kind"])
	e["heard"] = best
	var st: String = e["state"]
	var heard := best > R.NOISE_HEAR
	if heard and st != "retreat":
		e["target"] = bp
		e["target_kind"] = bkind
		if st != "hunt":
			e["state"] = "hunt"
			e["state_t"] = 0.0
			st = "hunt"
			woke = true
			ev("growl", {"pos": p})
			if guided:
				say("Something heard you...", 2.5)
	match st:
		"sleep":
			e["angle"] = float(e["angle"]) + dt * 0.25
			var h: Vector3 = e["home"]
			var w := h + Vector3(cos(float(e["angle"])), 0.15 * sin(float(e["angle"]) * 2.0), sin(float(e["angle"]))) * 7.0
			_steer(e, w, 1.2, 1.2, dt)
		"roam":
			var wp: Vector3 = e["wp"]
			if p.distance_to(wp) < 9.0:
				e["wp"] = _rand_wp(float(e["home_z"]), 55.0, 4.0, 16.0)
			_steer(e, e["wp"], R.EEL_SPEED_ROAM, 0.9, dt)
		"hunt":
			var tg: Vector3 = e["target"]
			_steer(e, tg, R.EEL_SPEED_HUNT, 2.2, dt)
			var db := p.distance_to(pos)
			if db < R.EEL_BITE_RANGE and heard and bkind == "bell" and noise_level > 8.0 and float(e["cool"]) <= 0.0:
				_eel_bite(e)
			elif p.distance_to(tg) < 9.0 and not heard:
				e["state"] = "linger"
				e["state_t"] = 0.0
				e["angle"] = 0.0
			elif p.distance_to(tg) < 6.0 and bkind == "decoy":
				pass
		"linger":
			e["angle"] = float(e["angle"]) + dt * 0.55
			var tg2: Vector3 = e["target"]
			var w2 := tg2 + Vector3(cos(float(e["angle"])), 0.2, sin(float(e["angle"]))) * 8.0
			_steer(e, w2, 3.0, 1.4, dt)
			if float(e["state_t"]) > R.EEL_LINGER_TIME:
				e["state"] = "roam"
				e["wp"] = _rand_wp(float(e["home_z"]), 55.0, 4.0, 16.0)
				ev("eel_lost")
				if guided:
					say("It lost you. Stay quiet.", 3.0)
		"retreat":
			var away := p + (p - pos).normalized() * 30.0
			_steer(e, away, 7.0, 1.5, dt)
			if float(e["state_t"]) > R.EEL_RETREAT_TIME:
				e["state"] = "roam"
				e["wp"] = _rand_wp(float(e["home_z"]), 55.0, 4.0, 16.0)
	# the silent pass: a creature right on top of a quiet bell
	if glide_cd <= 0.0 and p.distance_to(pos) < 6.5 and noise_level < 6.0 and not heard:
		glide_cd = 14.0
		ev("glide", {"pos": p})
		say("It glides over the glass. Do not move.", 4.0)


func _eel_bite(e: Dictionary) -> void:
	e["cool"] = 12.0
	e["state"] = "retreat"
	e["state_t"] = 0.0
	bites += 1
	damage(R.EEL_BITE_DMG, "eel")
	var away := (pos - (e["pos"] as Vector3)).normalized()
	vel += away * 5.5
	_noise(40.0)
	ev("bite", {"pos": e["pos"]})
	say("IT HAS YOU! Hull breached.", 3.5)


func _stalker(s: Dictionary, dt: float) -> void:
	var p: Vector3 = s["pos"]
	s["state_t"] = float(s["state_t"]) + dt
	s["cool"] = maxf(0.0, float(s["cool"]) - dt)
	var h := heat()
	var det := h * R.STALKER_HEAT_RANGE
	var db := p.distance_to(pos)
	var st: String = s["state"]
	if st == "patrol":
		if det > db and h > 0.4:
			s["state"] = "chase"
			s["state_t"] = 0.0
			s["lost_t"] = 0.0
			woke = true
			ev("stalker_alert", {"pos": p})
			if guided:
				say("The Stalker has locked onto your heat. CUT THE POWER.", 4.5)
		else:
			var wp: Vector3 = s["wp"]
			if Vector2(p.x - wp.x, p.z - wp.z).length() < 8.0:
				var nz := _rand_wp(float(s["home_z"]), 42.0, 3.2, 3.2)
				s["wp"] = nz
			_stalk_move(s, s["wp"], R.STALKER_SPEED, dt)
			if glide_cd <= 0.0 and db < 9.0 and h < 0.8:
				glide_cd = 14.0
				ev("glide", {"pos": p})
				say("The Stalker drags past your viewport. Do not breathe.", 4.0)
	elif st == "chase":
		_stalk_move(s, pos, R.STALKER_CHASE, dt)
		# running cold (scrubber only) breaks the lock fast, wherever it is; running warm needs distance
		var cold := h <= R.STALKER_COLD
		if cold or det < db * 0.8:
			s["lost_t"] = float(s["lost_t"]) + dt
			if float(s["lost_t"]) > (3.0 if cold else 5.0):
				s["state"] = "patrol"
				s["state_t"] = 0.0
				ev("stalker_lost")
				if guided:
					say("The Stalker lost your heat.", 3.0)
		else:
			s["lost_t"] = 0.0
		if db < R.STALKER_SNAP_RANGE and h > R.STALKER_COLD and float(s["cool"]) <= 0.0:
			s["cool"] = 14.0
			s["state"] = "retreat"
			s["state_t"] = 0.0
			bites += 1
			damage(R.STALKER_SNAP_DMG, "stalker")
			vel += (pos - p).normalized() * 9.0
			_noise(60.0)
			ev("snap", {"pos": p})
			say("JAWS! The hull screams.", 4.0)
	elif st == "retreat":
		var away := p + (p - pos).normalized() * 30.0
		_stalk_move(s, away, 3.4, dt)
		if float(s["state_t"]) > 10.0:
			s["state"] = "patrol"
			s["state_t"] = 0.0
			s["wp"] = _rand_wp(float(s["home_z"]), 42.0, 3.2, 3.2)


func _stalk_move(s: Dictionary, goal: Vector3, speed: float, dt: float) -> void:
	var p: Vector3 = s["pos"]
	var to := Vector3(goal.x - p.x, 0.0, goal.z - p.z)
	var d: Vector3 = s["dir"]
	if to.length() > 0.01:
		d = d.slerp(to.normalized(), clampf(1.1 * dt, 0.0, 1.0))
		d.y = 0.0
		d = d.normalized()
	s["dir"] = d
	s["speed"] = move_toward(float(s["speed"]), speed, 2.0 * dt)
	p += d * float(s["speed"]) * dt
	var ty: float = world.floor_at(p.x, p.z) + 3.2
	p.y = lerpf(p.y, ty, clampf(3.0 * dt, 0.0, 1.0))
	s["pos"] = p


func _jelly(j: Dictionary, dt: float) -> void:
	j["cd"] = maxf(0.0, float(j["cd"]) - dt)
	var jp: Vector3 = j["pos"]
	if float(j["cd"]) <= 0.0 and jp.distance_to(pos) < R.JELLY_EMP_RANGE:
		j["cd"] = R.EMP_COOLDOWN
		emp_t = R.EMP_TIME
		ev("emp", {"pos": jp})
		say("EMP SHOCK! Breakers tripped for 10 seconds.", 4.0)
		_noise(12.0)


# ---------------------------------------------------------------- end of dive
func _check_end() -> void:
	if finished:
		return
	if pos.y > -1.4 and max_depth > 8.0 and t > 12.0 and vel.y >= 0.0:
		_finish("surfaced")
	elif oxygen <= 0.0:
		_finish("oxygen")
	elif hull <= 0.0:
		_finish("lost")


func _finish(res: String) -> void:
	finished = true
	result = res
	ev("finished", {"result": res})
	summary_data = _settle()


func _settle() -> Dictionary:
	var kept: Array = cargo.duplicate()
	var lost: Array = []
	if result == "lost":
		lost = kept
		kept = []
	elif result == "oxygen":
		var k2: Array = []
		for c in kept:
			if rng.randf() < 0.55 and c["type"] != "log":
				lost.append(c)
			else:
				k2.append(c)
		kept = k2
	var sold := {}
	var value := 0
	var logs_found := 0
	var ti := 0
	for c in kept:
		var ty: String = c["type"]
		var v: int = R.ITEMS[ty]["value"]
		sold[ty] = int(sold.get(ty, 0)) + 1
		value += v
		if ty == "log":
			logs_found += 1
		if ty == "ti":
			ti += 1
	var done := false
	if result != "lost":
		done = true
		for tg in contract["targets"]:
			if int(sold.get(tg["type"], 0)) < int(tg["n"]):
				done = false
	var pay := int(contract["pay"]) if done else 0
	var bonus := 0
	if done and not woke:
		bonus = 150
	var fee := 0
	if result == "oxygen" or result == "lost":
		fee = R.FEE_RESCUE
	return {
		"result": result, "sold": sold, "value": value, "pay": pay, "bonus": bonus, "fee": fee,
		"total": value + pay + bonus - fee, "done": done, "logs": logs_found, "ti": ti,
		"lost_n": lost.size(), "hull": hull, "decoys": decoys_left, "foam": foam_left,
		"time": t, "max_depth": max_depth, "bites": bites, "woke": woke, "contract": contract["id"],
	}
