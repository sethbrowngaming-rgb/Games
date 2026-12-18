extends Node
## The narrated walkthrough. Segment lengths come from film/walkthrough_timeline.json, which is built from the
## narration clip lengths, so every scene lasts exactly as long as its voice-over.

const R = preload("res://scripts/rules.gd")
const P = preload("res://scripts/profile.gd")

var d  # the film director (film.gd)


func run() -> void:
	var path := ProjectSettings.globalize_path("res://film/walkthrough_timeline.json")
	var tl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	d.set_fade(1.0)
	await d.frame(1)
	var only: Array = String(d.args.get("only", "")).split(",", false)
	for s in tl["segments"]:
		var id: String = s["id"]
		var dur: float = s["dur"]
		if not only.is_empty() and not only.has(id):
			continue
		print("SEG ", id, " ", dur, " at frame ", d.frames_done)
		d.begin_seg(dur)
		await call("seg_" + id, dur)
		await d.play_to(1.0, Callable(), 1.0)
		print("SEG END ", id, " frame ", d.frames_done)
	print("WALKTHROUGH FRAMES ", d.frames_done)


func end_seg(driver: Callable = Callable()) -> void:
	await d.play_to(0.94, driver)
	await d.play_to(1.0, driver, 1.0)


# ------------------------------------------------------------------ drivers
func drv_cockpit(s, m: Dictionary) -> Dictionary:
	var inp: Dictionary = d.drv_bot(s, m)
	var q: Array = m.get("queue", [])
	if not q.is_empty():
		(inp["actions"] as Array).append_array(q)
		m["queue"] = []
	return inp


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
	if m.has("alert_t") and not m.has("p2") and float(m["t"]) - float(m["alert_t"]) > 0.35:
		m["p2"] = true
		(inp["actions"] as Array).append("ping")  # one more look at what is coming
	if m.has("alert_t") and not m.has("cut") and float(m["t"]) - float(m["alert_t"]) > 1.1:
		m["cut"] = true
		(inp["actions"] as Array).append("silent")
	inp["thrust"] = 0.0 if m.has("cut") else 0.55
	return inp


# ------------------------------------------------------------------ segments
func seg_intro(_D: float) -> void:
	d.show_menu("title")
	await d.play_to(0.07, Callable(), 0.0)
	await end_seg()


func seg_barge(_D: float) -> void:
	var pr := P.fresh()
	pr["credits"] = 1260
	pr["ti"] = 1
	pr["logs"] = [1, 2]
	(pr["upgrades"] as Dictionary)["battery1"] = true
	(pr["upgrades"] as Dictionary)["hull1"] = true
	pr["lease_paid"] = 1500
	d.show_menu("barge", pr)
	d.main.ui.selected = 0
	d.main.sel = 0
	d.main.ui.read_log = 1
	await d.play_to(0.06, Callable(), 0.0)
	await d.play_to(0.30)
	d.main.ui.selected = 1
	d.main.sel = 1
	await d.play_to(0.52)
	d.main.ui.selected = 2
	d.main.sel = 2
	d.main.ui.read_log = 2
	await d.play_to(0.78)
	d.main.ui.selected = 1
	d.main.sel = 1
	await end_seg()


func seg_brief(_D: float) -> void:
	d.show_menu("brief")
	d.main.ui.selected = 1
	d.main.sel = 1
	await d.play_to(0.07, Callable(), 0.0)
	await end_seg()


func seg_cockpit(_D: float) -> void:
	d.set_fade(1.0)
	d.new_dive("shallow", false, 11)
	d.mem = {"ping_every": 4.6}
	var drv := Callable(self, "drv_cockpit")
	d.warm(0.5, drv)
	await d.play_to(0.07, drv, 0.0)
	await d.play_to(0.40, drv)
	d.mem["queue"] = ["b1"]  # floodlights off
	await d.play_to(0.52, drv)
	d.mem["queue"] = ["b1"]  # and back on
	await d.play_to(0.70, drv)
	d.mem["queue"] = ["b3"]  # scrubber off, then on
	await d.play_to(0.78, drv)
	d.mem["queue"] = ["b3"]
	await end_seg(drv)


func seg_sonar(_D: float) -> void:
	d.set_fade(1.0)
	d.new_dive("boxes", false, 23, ["hull1"])
	var wp: Vector3 = d.approach("freighter", 52.0, 13.0)
	d.mem = {"aim_yaw": 0.0, "aim_pitch": -0.04}
	d.warm(0.6, d.drv_hold)
	await d.play_to(0.06, d.drv_hold, 0.0)
	d.mem["actions"] = ["ping"]  # wide, loud
	await d.play_to(0.44, d.drv_hold)
	d.mem["actions"] = ["mode"]
	await d.play_to(0.49, d.drv_hold)
	d.aim_at(wp + Vector3(0, 2.0, -8.0))
	d.mem["actions"] = ["ping"]  # narrow, quiet
	await d.play_to(0.62, d.drv_hold)
	d.aim_at(wp + Vector3(0, 4.0, 14.0))
	d.mem["actions"] = ["ping"]
	await d.play_to(0.76, d.drv_hold)
	d.aim_at(wp + Vector3(0, 8.0, 2.0))
	d.mem["actions"] = ["ping"]
	await end_seg(d.drv_hold)


func seg_claw(_D: float) -> void:
	d.set_fade(1.0)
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
	d.warm(0.4, d.drv_hold)
	await d.play_to(0.06, d.drv_hold, 0.0)
	await d.play_to(0.14, d.drv_hold)
	d.mem["actions"] = ["claw"]  # cut the chain, then grab
	await d.play_to(0.26, d.drv_hold)
	d.to_free(func(s, _t):
		var f: Vector3 = s.forward()
		var r: Vector3 = f.cross(Vector3.UP).normalized()
		var mid: Vector3 = (s.pos + d.mem["safe_p"]) * 0.5
		d.look(mid + r * 7.5 + Vector3(0, 1.8, 0) - f * 1.0, mid + Vector3(0, -0.2, 0), 56.0))
	await d.play_to(0.58, d.drv_hold)
	d.to_cockpit()
	d.mem["aim_yaw"] = 0.0
	d.mem["aim_pitch"] = 0.0
	d.mem["ballast"] = -1.0  # the safe is heavy: the bell sinks
	await d.play_to(0.78, d.drv_hold)
	d.mem["ballast"] = 1.0  # pump ballast to climb back
	await end_seg(d.drv_hold)


func cam_eel(s, _t: float) -> void:
	d.look(s.pos + Vector3(8.0, 2.4, -10.0), s.pos + Vector3(-1.0, 0.0, 4.0), 62.0)


func seg_eel(_D: float) -> void:
	d.set_fade(1.0)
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
	await d.play_to(0.06, d.drv_hold, 0.0)
	await d.play_to(0.22, d.drv_hold)
	d.mem["actions"] = ["ping"]  # loud: the Echo-Eater hears it
	await d.play_to(0.31, d.drv_hold)
	d.mem["actions"] = ["silent"]  # kill the power and drift
	d.mem["thrust"] = 0.0
	d.to_free(Callable(self, "cam_eel"))
	await d.play_to(0.80, d.drv_hold)
	d.to_cockpit()
	await end_seg(d.drv_hold)


func seg_jelly(_D: float) -> void:
	d.set_fade(1.0)
	d.new_dive("boxes", true, 23, ["hull1"], true, ["eels"])
	var jp: Vector3 = d.sim.jellies[1]["pos"]
	d.teleport(jp + Vector3(1.0, -3.0, -23.0), 0.0)
	d.face(jp)
	d.mem = {}
	d.aim_at(jp)
	var drv := Callable(self, "drv_jelly")
	d.warm(0.2, drv)
	await d.play_to(0.06, drv, 0.0)
	d.mem["actions"] = ["ping"]
	await d.play_to(0.52, drv)
	d.mem["actions"] = ["ping"]  # sonar is dead during the EMP
	await end_seg(drv)


func seg_stalker(_D: float) -> void:
	d.set_fade(1.0)
	d.new_dive("caldera1", true, 37, ["hull1"], true, ["eels", "jellies"])
	var st: Dictionary = d.sim.stalkers[0]
	var sp: Vector3 = st["pos"]
	d.teleport(sp + Vector3(0, 2.2, -34.0), 0.0)
	st["dir"] = Vector3(0, 0, -1)
	st["state"] = "patrol"
	st["wp"] = sp + Vector3(0, 0, -40)
	d.mem = {}
	d.aim_at(sp)
	var drv := Callable(self, "drv_stalker")
	d.warm(0.2, drv)
	d.mem["t"] = 0.0
	await d.play_to(0.06, drv, 0.0)
	d.mem["actions"] = ["ping"]  # the first ping shows the Stalker prowling ahead
	await end_seg(drv)


func seg_caldera(_D: float) -> void:
	d.set_fade(1.0)
	d.new_dive("caldera1", false, 37, ["hull1"])
	var wc: Vector3 = d.approach("caldera", 34.0, 14.0)
	d.sim.pos.x += 5.0
	d.face(wc + Vector3(0, 0, 4))
	d.mem = {"ping_every": 4.0}
	d.aim_at(wc + Vector3(2.0, 6.0, 0.0))
	d.warm(0.3, d.drv_hold)
	await d.play_to(0.06, d.drv_hold, 0.0)
	d.mem["actions"] = ["ping"]
	await d.play_to(0.34, d.drv_hold)
	d.mem["thrust"] = 0.35
	d.mem["aim_yaw"] = 0.12
	await d.play_to(0.52, d.drv_hold)
	d.mem["actions"] = ["mode"]
	await d.play_to(0.56, d.drv_hold)
	d.aim_at(wc + Vector3(0.0, 6.0, 4.0))
	d.mem["actions"] = ["ping"]
	await d.play_to(0.80, d.drv_hold)
	d.mem["thrust"] = 0.0
	await end_seg(d.drv_hold)


func seg_surface(_D: float) -> void:
	d.set_fade(1.0)
	# run a whole dive with the autopilot out of sight, to get a real debrief
	d.new_dive("shallow", false, 11)
	d.mem = {}
	d.warm(260.0, d.drv_bot)
	var guard := 0
	while not d.sim.finished and guard < 400:
		d.warm(1.0, d.drv_bot)
		guard += 1
	var summ: Dictionary = d.sim.summary_data
	# the surfacing shot: the bell rising under the barge
	d.new_dive("shallow", false, 11)
	d.teleport(d.canyon_pos(2.0, 0.0) * Vector3(1, 0, 1) + Vector3(0, -11.0, 2.0), 0.0)
	d.mem = {"ballast": 1.0}
	d.warm(0.2, d.drv_hold)
	d.to_free(func(s, _t):
		var cxb: float = s.world.center_x(0.0)
		d.look(s.pos + Vector3(8.0, -2.0, 12.0), Vector3(cxb, -1.0, -8.0), 66.0))
	await d.play_to(0.06, d.drv_hold, 0.0)
	await d.play_to(0.46, d.drv_hold, 1.0)
	d.show_menu("debrief")
	d.main.sel = 0
	d.main.ui.selected = 0
	d.main.ui.summary = summ
	d.main.ui.found_log = null
	await d.play_to(0.52, Callable(), 0.0)
	await end_seg()


func seg_outro(_D: float) -> void:
	d.show_menu("none")
	d.set_card("ECHO BELL", "DEEP OCEAN SALVAGE\nFREE FIRST TWO ZONES  -  FULL GAME $3.99  -  ITCH.IO", 0.0)
	await d.play_to(0.08, Callable(), 0.0, 0.0)
	await d.play_to(0.20, Callable(), -1.0, 1.0)
	await d.play_to(0.86)
	await d.play_to(0.94, Callable(), -1.0, 1.0)
	await d.play_to(1.0, Callable(), 1.0, 0.0)
