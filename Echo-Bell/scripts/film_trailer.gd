extends Node
## The trailer: 60 seconds, hard cuts on the beat of a 120 bpm grid, text cards, no narration.
## Shot lengths come from film/trailer_timeline.json (the same file the music generator reads).

const R = preload("res://scripts/rules.gd")

var d  # the film director (film.gd)
var shots := {}


func run() -> void:
	var path := ProjectSettings.globalize_path("res://film/trailer_timeline.json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for s in data["shots"]:
		shots[s["id"]] = float(s["dur"])
	d.set_fade(1.0)
	d.set_card("", "", 0.0)
	await d.frame(1)
	var only: Array = String(d.args.get("only", "")).split(",", false)
	for s in data["shots"]:
		var id: String = s["id"]
		if not only.is_empty() and not only.has(id):
			continue
		print("SHOT ", id, " ", s["dur"], " at frame ", d.frames_done)
		d.begin_seg(float(s["dur"]))
		d.set_card("", "", 0.0)
		await call("shot_" + id)
		await d.play_to(1.0)
	print("TRAILER FRAMES ", d.frames_done)


# a hard cut with a one-frame-ish dip so scene rebuilds never show
func cut_in(driver: Callable = Callable()) -> void:
	d.set_fade(0.55)
	await d.play_to(0.04, driver, 0.0)


func card(text: String, sub: String, style: String, a: float, b: float, c: float, e: float, driver: Callable) -> void:
	d.set_card(text, sub, 0.0, style)
	await d.play_to(a, driver)
	await d.play_to(b, driver, -1.0, 1.0)
	await d.play_to(c, driver)
	await d.play_to(e, driver, -1.0, 0.0)


# ------------------------------------------------------------------ drivers
func drv_bot(s, m: Dictionary) -> Dictionary:
	return d.drv_bot(s, m)


func drv_jelly(s, m: Dictionary) -> Dictionary:
	var inp: Dictionary = d.drv_hold(s, m)
	if s.emp_t > 0.0:
		m["hit"] = true
	inp["thrust"] = 0.0 if m.get("hit", false) else 0.6
	return inp


func drv_stalker(s, m: Dictionary) -> Dictionary:
	var inp: Dictionary = d.drv_hold(s, m)
	m["t"] = float(m.get("t", 0.0)) + 1.0 / 60.0
	var st: Dictionary = s.stalkers[0]
	if not m.has("alert_t") and String(st["state"]) == "chase":
		m["alert_t"] = float(m["t"])
	if m.has("alert_t") and not m.has("cut") and float(m["t"]) - float(m["alert_t"]) > 1.0:
		m["cut"] = true
		(inp["actions"] as Array).append("silent")
	inp["thrust"] = 0.0 if m.has("cut") else 0.55
	return inp


func cam_eel(s, _t: float) -> void:
	d.look(s.pos + Vector3(8.0, 2.4, -10.0), s.pos + Vector3(-1.0, 0.0, 4.0), 62.0)


# ------------------------------------------------------------------ shots
func shot_open() -> void:
	d.show_menu("none")
	d.set_fade(1.0)
	await card("THE OCEAN IS DARK", "", "hero", 0.10, 0.24, 0.72, 0.88, Callable())
	d.set_fade(1.0)


func shot_descent() -> void:
	d.new_dive("shallow", false, 11)
	d.mem = {"ping_every": 2.4}
	var drv := Callable(self, "drv_bot")
	d.warm(0.3, drv)
	await cut_in(drv)
	await card("SOUND IS YOUR ONLY LIGHT", "", "lower", 0.10, 0.22, 0.80, 0.94, drv)


func shot_reveal() -> void:
	d.new_dive("boxes", false, 23, ["hull1"])
	d.approach("freighter", 52.0, 13.0)
	d.mem = {"aim_yaw": 0.0, "aim_pitch": -0.04}
	d.warm(0.4, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["ping"]
	await d.play_to(1.0, d.drv_hold)


func shot_chase() -> void:
	d.new_dive("boxes", false, 23, ["hull1"])
	d.approach("freighter", 38.0, 14.0)
	d.mem = {"thrust": 0.45, "aim_yaw": 0.0, "aim_pitch": 0.0}
	d.warm(0.5, d.drv_hold)
	d.mem["actions"] = ["ping"]
	d.to_free(func(s, t):
		var f: Vector3 = s.forward()
		d.look(s.pos - f * 12.0 + Vector3(5.0 + t * 1.2, 3.5, 0.0), s.pos + f * 8.0 + Vector3(0, -1.0, 0), 64.0))
	await cut_in(d.drv_hold)
	await d.play_to(0.5, d.drv_hold)
	d.mem["actions"] = ["ping"]
	await d.play_to(1.0, d.drv_hold)


func shot_eel() -> void:
	d.new_dive("shallow", true, 11)
	d.teleport(d.canyon_pos(70.0, 7.0), 0.0)
	var e: Dictionary = d.sim.eels[0]
	var epos: Vector3 = d.sim.pos + Vector3(9.0, 1.0, 30.0)
	e["pos"] = epos
	e["dir"] = Vector3(-0.3, 0.0, -1.0).normalized()
	e["state"] = "roam"
	e["wp"] = epos + Vector3(-22.0, 0.0, -20.0)
	e["target"] = d.sim.pos
	d.mem = {}
	d.aim_at(epos)
	d.warm(0.2, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["ping"]
	d.set_card("BUT EVERYTHING HERE LISTENS", "", 0.0, "lower")
	await d.play_to(0.25, d.drv_hold, -1.0, 1.0)
	await d.play_to(0.88, d.drv_hold)
	await d.play_to(1.0, d.drv_hold, -1.0, 0.0)


func shot_silent() -> void:
	d.new_dive("shallow", true, 11)
	d.teleport(d.canyon_pos(70.0, 7.0), 0.0)
	var e: Dictionary = d.sim.eels[0]
	e["pos"] = d.sim.pos + Vector3(7.0, 1.0, 20.0)
	e["dir"] = Vector3(-0.3, 0.0, -1.0).normalized()
	e["state"] = "hunt"
	e["target"] = d.sim.pos
	e["speed"] = 8.0
	d.mem = {"actions": ["silent"], "thrust": 0.0}
	d.to_free(Callable(self, "cam_eel"))
	d.warm(0.1, d.drv_hold)
	await cut_in(d.drv_hold)
	await d.play_to(1.0, d.drv_hold)


func shot_jelly() -> void:
	d.new_dive("boxes", true, 23, ["hull1"], true, ["eels"])
	var jp: Vector3 = d.sim.jellies[1]["pos"]
	d.teleport(jp + Vector3(1.0, -3.0, -17.0), 0.0)
	d.face(jp)
	d.mem = {}
	d.aim_at(jp)
	var drv := Callable(self, "drv_jelly")
	d.warm(0.2, drv)
	await cut_in(drv)
	d.mem["actions"] = ["ping"]
	await card("ONE SHOCK AND YOU ARE BLIND", "", "lower", 0.40, 0.52, 0.86, 0.96, drv)


func shot_stalker() -> void:
	d.new_dive("caldera1", true, 37, ["hull1"], true, ["eels", "jellies"])
	var st: Dictionary = d.sim.stalkers[0]
	var sp: Vector3 = st["pos"]
	d.teleport(sp + Vector3(0, 2.2, -34.0), 0.0)
	st["dir"] = Vector3(0, 0, -1)
	st["state"] = "patrol"
	st["wp"] = sp + Vector3(0, 0, -40)
	d.mem = {"t": 0.0}
	d.aim_at(sp)
	var drv := Callable(self, "drv_stalker")
	d.warm(0.2, drv)
	d.mem["t"] = 0.0
	await cut_in(drv)
	d.mem["actions"] = ["ping"]
	await card("RUN HOT AND IT FINDS YOU", "", "lower", 0.18, 0.30, 0.86, 0.96, drv)


func shot_claw() -> void:
	d.new_dive("shallow", false, 11)
	var safe_p := Vector3.ZERO
	for it in d.sim.items:
		if it["type"] == "safe":
			safe_p = it["pos"]
	var cxs: float = d.sim.world.center_x(safe_p.z)
	var side := signf(cxs - safe_p.x)
	d.teleport(safe_p + Vector3(side * 4.6, 0.7, 0.0), atan2(-side, 0.0))
	d.mem = {"safe_p": safe_p}
	d.aim_at(safe_p)
	d.to_free(func(s, _t):
		var f: Vector3 = s.forward()
		var r: Vector3 = f.cross(Vector3.UP).normalized()
		var mid: Vector3 = (s.pos + d.mem["safe_p"]) * 0.5
		d.look(mid + r * 7.5 + Vector3(0, 1.8, 0) - f * 1.0, mid + Vector3(0, -0.2, 0), 56.0))
	d.warm(0.3, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["claw"]
	await d.play_to(1.0, d.drv_hold)


func shot_caldera() -> void:
	d.new_dive("caldera1", false, 37, ["hull1"])
	var wc: Vector3 = d.approach("caldera", 30.0, 14.0)
	d.sim.pos.x += 6.0
	d.face(wc + Vector3(0, 0, 4))
	d.mem = {"thrust": 0.2}
	d.aim_at(wc + Vector3(2.0, 6.0, 0.0))
	d.warm(0.4, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["ping"]
	await card("FIVE LOGS. ONE WRECK.", "", "lower", 0.15, 0.28, 0.84, 0.96, d.drv_hold)


func shot_glass() -> void:
	d.new_dive("boxes", false, 23, ["hull1"])
	d.approach("freighter", 30.0, 12.0)
	d.sim.hull = 22.0
	d.sim.oxygen = 16.0
	d.sim.leaks = [{"ang": 3.7, "sev": 0.9}, {"ang": 5.5, "sev": 0.8}, {"ang": 1.0, "sev": 0.7}]
	d.mem = {"aim_yaw": 0.1, "aim_pitch": -0.05}
	d.warm(0.3, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["ping"]
	d.main.cockpit.flash = 0.35
	await d.play_to(0.45, d.drv_hold)
	d.main.cockpit.flash = 0.35
	await d.play_to(0.8, d.drv_hold)
	d.main.cockpit.flash = 0.35
	await d.play_to(1.0, d.drv_hold)


func shot_hatch() -> void:
	d.new_dive("boxes", false, 23, ["hull1"])
	var bx_p := Vector3.ZERO
	for it in d.sim.items:
		if it["type"] == "box":
			bx_p = it["pos"]
			break
	d.teleport(bx_p + Vector3(0, 0.4, -5.0), 0.0)
	d.mem = {}
	d.aim_at(bx_p)
	d.warm(0.2, d.drv_hold)
	await cut_in(d.drv_hold)
	d.mem["actions"] = ["claw"]
	await d.play_to(1.0, d.drv_hold)


func shot_surface() -> void:
	d.new_dive("shallow", false, 11)
	d.teleport(d.canyon_pos(2.0, 0.0) * Vector3(1, 0, 1) + Vector3(0, -11.0, 2.0), 0.0)
	d.mem = {"ballast": 1.0}
	d.warm(0.2, d.drv_hold)
	d.to_free(func(s, t):
		var cxb: float = s.world.center_x(0.0)
		d.look(s.pos + Vector3(8.0 - t * 0.8, -2.0, 12.0), Vector3(cxb, -1.0, -8.0), 66.0))
	await cut_in(d.drv_hold)
	await d.play_to(1.0, d.drv_hold)


func shot_title() -> void:
	d.show_menu("none")
	d.set_fade(0.0)
	await card("ECHO BELL", "DEEP OCEAN SALVAGE", "hero", 0.04, 0.16, 0.93, 1.0, Callable())


func shot_end() -> void:
	d.show_menu("none")
	d.set_fade(0.0)
	d.set_card("FREE TO PLAY THE FIRST TWO ZONES", "WINDOWS DEMO   -   FREE ON ITCH.IO", 0.0, "end")
	await d.play_to(0.12, Callable(), -1.0, 1.0)
	await d.play_to(0.78)
	await d.play_to(1.0, Callable(), 1.0, 0.0)
