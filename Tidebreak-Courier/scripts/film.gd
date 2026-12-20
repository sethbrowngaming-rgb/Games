extends Node
## Film director. Plays scripted scenes on the real game and records stills, the walkthrough or the trailer.
##   --cut=stills|walk|trailer     which plan to run
##   --shots=<dir>                 where stills / QA frames / the beat log go
##   --timeline=<json>             walkthrough beat lengths (from make_timeline.py)
##   --qa                          save a frame mid-beat for every beat (fast contact-sheet check)
## Under Movie Maker (--write-movie --fixed-fps 30) frame time is exactly 1/30 s, so every run is repeatable.

const Rules = preload("res://scripts/rules.gd")
const Overlay = preload("res://scripts/film_overlay.gd")

var main = null
var mood_lock: String = ""
var cut: String = "stills"
var out_dir: String = "user://shots"
var qa: bool = false
var t: float = 0.0
var plan: Array = []
var plan_i: int = -1
var beat_log: Array = []
var done_acts: Dictionary = {}
var shot_taken: bool = false
var tw: Dictionary = {"mode": ""}
var overlay: Control = null
var overlay_layer: CanvasLayer = null
var finished: bool = false
var tail: float = 0.0
var cam_cache: Dictionary = {}

func _ready() -> void:
	out_dir = String(main.args.get("shots", "user://shots"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tidebreak_save.json"))
	main.port_ui.has_save = false
	main.port_ui.mark_dirty()
	cut = String(main.args.get("cut", "stills"))
	qa = main.args.has("qa")
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 20
	add_child(overlay_layer)
	overlay = Overlay.new()
	overlay_layer.add_child(overlay)
	match cut:
		"walk":
			plan = _walk_plan()
		"trailer":
			plan = _trailer_plan()
		_:
			plan = _stills_plan()
	print("FILM cut=", cut, " beats=", plan.size())

# ------------------------------------------------------------------ plans

func _stills_plan() -> Array:
	var p: Array = []
	p.append({"id": "title", "len": 3.2, "scene": "ui_title", "shot": 2.6, "name": "01_title"})
	p.append({"id": "contracts", "len": 3.0, "scene": "ui_contracts", "shot": 2.2, "name": "02_port_contracts", "acts": [{"at": 0.9, "do": "accept0"}, {"at": 1.3, "do": "accept0"}]})
	p.append({"id": "rig", "len": 3.4, "scene": "ui_rig", "shot": 2.8, "name": "03_rig_and_cargo", "acts": [{"at": 0.2, "do": "auto_stow"}, {"at": 1.2, "do": "swap"}]})
	p.append({"id": "upgrades", "len": 2.6, "scene": "ui_upgrades", "shot": 2.0, "name": "04_upgrades"})
	p.append({"id": "harbor", "len": 5.0, "scene": "port_clean", "mood": "calm", "clean": true, "shot": 4.4, "name": "05_harbor_dawn", "cam": "chase"})
	p.append({"id": "sail_chase", "len": 6.0, "scene": "sail_calm", "mood": "calm", "shot": 5.5, "name": "06_sailing_calm"})
	p.append({"id": "sail_bow", "len": 5.0, "scene": "sail_calm", "mood": "calm", "clean": true, "cam": [[26, 9.0, 1.6, 66, 1.8], [-14, 7.5, 1.4, 66, 2.0]], "shot": 4.4, "name": "07_bow_wave"})
	p.append({"id": "sail_side", "len": 5.0, "scene": "sail_calm2", "mood": "calm", "cam": [[84, 15, 3.0, 58, 2.0], [100, 13, 2.8, 58, 2.0]], "shot": 4.4, "name": "08_trim_and_wind"})
	p.append({"id": "gale", "len": 7.0, "scene": "gale_heel", "mood": "gale", "cam": [[78, 14, 2.8, 60, 2.2], [96, 12, 2.4, 60, 2.2]], "shot": 6.2, "name": "09_gale_heel"})
	p.append({"id": "squall_far", "len": 5.0, "scene": "squall_approach", "mood": "squall", "clean": true, "cam": [[170, 22, 9.0, 56, 3.0], [150, 24, 11.0, 56, 3.0]], "shot": 4.4, "name": "10_squall_ahead"})
	p.append({"id": "squall_in", "len": 6.0, "scene": "squall_inside", "mood": "squall", "shot": 5.2, "name": "11_inside_the_squall"})
	p.append({"id": "wreck", "len": 7.0, "scene": "wreck_crab", "mood": "calm", "cam": [[70, 17, 3.6, 58, 1.6], [105, 15, 3.2, 58, 1.6]], "shot": 6.0, "name": "12_salvage_and_crab"})
	p.append({"id": "fog", "len": 6.0, "scene": "fog_flare", "mood": "calm", "shot": 5.4, "name": "13_fog_and_flare"})
	p.append({"id": "dock", "len": 8.0, "scene": "dock", "mood": "calm", "until": "result", "shot": 22.0, "name": "14_gentle_docking"})
	p.append({"id": "result", "len": 3.0, "scene": "keep", "shot": 2.2, "name": "15_payout"})
	p.append({"id": "lighthouse", "len": 6.0, "scene": "lighthouse", "mood": "dusk", "clean": true, "look_lh": 0.75, "cam": [[160, 15, 2.6, 56, 3.0], [150, 16, 3.2, 56, 3.2]], "shot": 5.2, "name": "16_beacon_at_dusk"})
	return p

func _trailer_plan() -> Array:
	var p: Array = []
	p.append({"id": "t_harbor", "len": 5.5, "scene": "port_clean", "mood": "calm", "clean": true, "cam": "chase",
		"cards": [["The archipelago is out of mail.", "", 0.7, 4.3, "tag"]]})
	p.append({"id": "t_chase", "len": 4.5, "scene": "sail_calm", "mood": "calm", "cam": "chase",
		"cards": [["TRIM THE SAIL", "", 0.4, 3.8, "tag"]]})
	p.append({"id": "t_bow", "len": 3.5, "scene": "sail_calm", "mood": "calm", "clean": true, "cam": [[26, 9.0, 1.6, 68, 1.8], [-14, 7.5, 1.4, 68, 2.0]]})
	p.append({"id": "t_side", "len": 4.0, "scene": "sail_calm2", "mood": "calm", "clean": true, "cam": [[84, 15, 3.0, 58, 2.0], [104, 12, 2.6, 58, 2.0]],
		"cards": [["READ THE WIND", "", 0.3, 3.4, "tag"]]})
	p.append({"id": "t_gale", "len": 4.5, "scene": "gale_heel", "mood": "gale", "cam": [[78, 14, 2.8, 62, 2.2], [98, 11.5, 2.3, 62, 2.2]],
		"cards": [["RIDE THE GUSTS", "", 0.5, 3.8, "tag"]]})
	p.append({"id": "t_squall1", "len": 4.0, "scene": "squall_approach", "mood": "squall", "clean": true, "cam": [[170, 22, 9.0, 56, 3.0], [145, 24, 12.0, 56, 3.0]],
		"cards": [["OUTRUN THE SQUALLS", "", 0.3, 3.4, "tag"]]})
	p.append({"id": "t_squall2", "len": 3.5, "scene": "squall_inside", "mood": "squall", "cam": "chase"})
	p.append({"id": "t_wreck", "len": 6.0, "scene": "wreck_crab", "mood": "calm", "cam": [[70, 17, 3.6, 58, 1.6], [108, 15, 3.2, 58, 1.6]],
		"cards": [["SALVAGE THE WRECKS", "", 0.4, 5.0, "tag"]]})
	p.append({"id": "t_fog", "len": 5.0, "scene": "fog_flare", "mood": "calm", "cam": "chase",
		"cards": [["LIGHT THE WAY", "", 0.4, 4.0, "tag"]]})
	p.append({"id": "t_dock", "len": 5.5, "scene": "dock_far", "mood": "calm", "clean": true, "cam": [[130, 16, 3.2, 56, 2.0], [165, 14, 2.8, 56, 2.0]],
		"cards": [["DELIVER THE MAIL", "", 0.4, 4.6, "tag"]]})
	p.append({"id": "t_light", "len": 6.5, "scene": "lighthouse", "mood": "dusk", "clean": true, "look_lh": 0.75, "cam": [[160, 15, 2.6, 56, 3.0], [145, 17, 3.6, 56, 3.4]],
		"cards": [["RESTORE THE BEACONS", "", 0.4, 5.6, "tag"]]})
	p.append({"id": "t_dusk", "len": 4.5, "scene": "port_clean", "mood": "dusk", "clean": true, "cam": "chase"})
	p.append({"id": "t_end", "len": 9.0, "scene": "port_clean", "mood": "calm", "clean": true, "cam": "chase", "fade_out": 2.0,
		"cards": [["TIDEBREAK COURIER", "A low-poly ocean survival sim", 0.4, 3.6, "title"], ["TIDEBREAK COURIER", "Play the free demo on itch.io|Full game unlock: $4.99|PC and mobile", 4.2, 4.8, "end"]]})
	return p

func _walk_plan() -> Array:
	var p: Array = []
	var path: String = String(main.args.get("timeline", ""))
	var lens: Dictionary = {}
	if path != "" and FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for b in d["beats"]:
				lens[String(b["id"])] = float(b["len"])
	var L = func(id: String, dflt: float) -> float:
		return float(lens.get(id, dflt))
	p.append({"id": "intro", "len": L.call("intro", 11.0), "scene": "ui_title"})
	p.append({"id": "contracts", "len": L.call("contracts", 18.0), "scene": "ui_contracts", "acts": [{"at": 0.55, "do": "accept0"}, {"at": 0.78, "do": "accept0"}]})
	p.append({"id": "rig", "len": L.call("rig", 20.0), "scene": "ui_rig", "acts": [{"at": 0.12, "do": "auto_stow"}, {"at": 0.62, "do": "swap"}]})
	p.append({"id": "upgrades", "len": L.call("upgrades", 12.0), "scene": "ui_upgrades"})
	p.append({"id": "depart", "len": L.call("depart", 12.0), "scene": "depart", "mood": "calm",
		"cards": [["A / D  rudder", "Q / E  sail trim", 0.6, 7.0, "tag"]]})
	p.append({"id": "trim", "len": L.call("trim", 20.0), "scene": "sail_calm", "mood": "calm", "cam": [[84, 16, 3.2, 58, 2.0], [110, 15, 3.0, 58, 2.0]],
		"callouts": [["compass", "WIND + NO-GO ZONE", 1.5, 6.0], ["trim", "TRIM DIAL: STAY IN THE GREEN", 8.0, 6.0]]})
	p.append({"id": "heel", "len": L.call("heel", 18.0), "scene": "gale_heel", "mood": "gale", "cam": [[78, 14, 2.8, 60, 2.2], [98, 12, 2.4, 60, 2.2]],
		"callouts": [["heel", "HEEL METER", 2.0, 7.0]]})
	p.append({"id": "weather", "len": L.call("weather", 16.0), "scene": "squall_approach", "mood": "squall", "cam": "chase",
		"callouts": [["baro", "BAROMETER FALLS BEFORE A SQUALL", 1.5, 7.0]]})
	p.append({"id": "hazards", "len": L.call("hazards", 24.0), "scene": "wreck_crab", "mood": "calm", "cam": [[70, 17, 3.6, 58, 1.6], [108, 15, 3.2, 58, 1.6]],
		"callouts": [["gear", "REPAIR + SALVAGE GEAR", 12.0, 7.0]]})
	p.append({"id": "fog", "len": L.call("fog", 12.0), "scene": "fog_flare", "mood": "calm", "cam": "chase"})
	p.append({"id": "dock", "len": L.call("dock", 14.0), "scene": "dock", "mood": "calm", "until": "result", "cam": "chase"})
	p.append({"id": "payout", "len": L.call("payout", 14.0), "scene": "keep"})
	p.append({"id": "progress", "len": L.call("progress", 16.0), "scene": "ui_progress", "acts": [{"at": 0.45, "do": "tab", "arg": 2}]})
	p.append({"id": "outro", "len": L.call("outro", 12.0), "scene": "port_clean", "mood": "dusk", "clean": true, "cam": "chase", "fade_out": 1.8,
		"cards": [["TIDEBREAK COURIER", "Free demo on itch.io|Full game unlock: $4.99|PC and mobile", 1.0, 11.6, "end"]]})
	return p

# ------------------------------------------------------------------ helpers

func _sim():
	return main.sim

func _ports() -> Dictionary:
	return main.sim.world["ports"]

func _to_state(s: String) -> void:
	var m = main
	if s == "title":
		m._set_state("title")
		return
	# port
	if m.state == "failed":
		m._on_recover()
	elif m.state == "result":
		m._on_result_continue()
	elif m.state == "title":
		m._on_start()
	elif m.state == "voyage" or m.state == "pause":
		# cut back to harbor without finishing the voyage (trailer / stills only)
		m.sim.mode = "port"
		m.sim._enter_port("gulls_crest")
		m.sim.squalls = []
		m.sim.fogs = []
		m.sim.logs = []
		m._snap_view()
		m.world_view.snap_camera(m.sim)
		m._set_state("port")
	if m.state == "port":
		m.port_ui.show_screen("port")

func _ensure_voyage() -> void:
	var m = main
	if m.state == "title":
		m._on_start()
	if m.state == "failed":
		m._on_recover()
	if m.state == "result":
		m._on_result_continue()
	if m.sim.mode == "port":
		if m.sim.contracts.is_empty():
			m.sim.accept_offer(0)
			m.sim.accept_offer(0)
		m.set_autopilot(true)
		m.do_depart()
	m.set_autopilot(true)

func _route(from_id: String, to_id: String, frac: float, lat: float) -> Dictionary:
	var a: Vector2 = _ports()[from_id]["berth"]
	var b: Vector2 = _ports()[to_id]["approach"]
	var d: Vector2 = (b - a).normalized()
	return {"p": a.lerp(b, frac) + Vector2(-d.y, d.x) * lat, "h": d.angle(), "d": d}

func _place(p: Vector2, h: float, spd: float, wind_rel: float, wind_spd: float, season: int) -> void:
	var s = main.sim
	s.season_idx = season
	tw["wind_dir"] = h + wind_rel
	tw["wind_spd"] = wind_spd
	s.wind_base_dir = h + wind_rel
	s.wind_base_spd = wind_spd
	s.dbg_place(p, h, spd)
	s.heel = 0.0
	s.heel_v = 0.0
	s.grounded = false
	s.capsize_t = 0.0
	s.sink_t = 0.0
	s.hull = 100.0
	s.water = 0.0
	s.leaks = 0
	s.boom = (1.0 if sin(wind_rel) >= 0.0 else -1.0) * 34.0
	s.rudder = 0.0
	main.bot.phase = 0
	main.bot.force_dest = "kettle_cove"
	main.bot.last_dest = "kettle_cove"
	main.hud.toasts.clear()
	main._snap_view()
	main.world_view.snap_camera(s)

func _clear_weather(p: Vector2, d: Vector2, far_squall: bool) -> void:
	var s = main.sim
	s.squalls = []
	s.fogs = []
	s.logs = []
	if far_squall:
		s.dbg_squall(p + d * 250.0 + Vector2(-d.y, d.x) * -120.0, 62.0, 0.6)

func _scene(name: String, b: Dictionary) -> void:
	tw = {"mode": "", "safe": true}
	var m = main
	var bot = m.bot
	bot.heel_limit = 27.0
	bot.cruise_ease = 0.0
	bot.salvage = false
	bot.dock_speed_ease = 1.0
	m.world_view.cam_mode = "chase"
	m.hud.visible_hud = not bool(b.get("clean", false))
	match name:
		"ui_title":
			_to_state("title")
		"ui_contracts":
			_to_state("port")
			m.port_ui.tab = 0
			m.port_ui.mark_dirty()
		"ui_rig":
			_to_state("port")
			m.port_ui.tab = 1
			m.port_ui.mark_dirty()
		"ui_upgrades":
			_to_state("port")
			m.port_ui.tab = 2
			m.port_ui.mark_dirty()
		"ui_progress":
			_to_state("port")
			m.port_ui.tab = 0
			m.port_ui.mark_dirty()
		"port_clean":
			_to_state("port")
			m.port_ui.show_screen("none")
		"depart":
			_ensure_voyage()
			tw["safe"] = true
		"sail_calm":
			_ensure_voyage()
			var r: Dictionary = _route("gulls_crest", "kettle_cove", 0.34, 14.0)
			_clear_weather(r["p"], r["d"], true)
			_place(r["p"], float(r["h"]), 4.2, 1.25, 5.6, 0)
		"sail_calm2":
			_ensure_voyage()
			var r2: Dictionary = _route("gulls_crest", "kettle_cove", 0.52, -10.0)
			_clear_weather(r2["p"], r2["d"], true)
			_place(r2["p"], float(r2["h"]), 4.2, 1.15, 5.8, 0)
		"gale_heel":
			_ensure_voyage()
			var r3: Dictionary = _route("gulls_crest", "kettle_cove", 0.42, 8.0)
			_clear_weather(r3["p"], r3["d"], true)
			_place(r3["p"], float(r3["h"]), 4.0, 1.15, 11.0, 2)
			tw["mode"] = "heel_stunt"
			tw["maxh"] = 0.0
		"squall_approach":
			_ensure_voyage()
			var r4: Dictionary = _route("gulls_crest", "kettle_cove", 0.40, 0.0)
			_clear_weather(r4["p"], r4["d"], false)
			var dd: Vector2 = r4["d"]
			m.sim.dbg_squall(r4["p"] + dd * 85.0 + Vector2(-dd.y, dd.x) * 22.0, 78.0, 1.0)
			_place(r4["p"], float(r4["h"]), 4.5, 1.1, 7.2, 1)
		"squall_inside":
			_ensure_voyage()
			var r5: Dictionary = _route("gulls_crest", "kettle_cove", 0.40, 0.0)
			_clear_weather(r5["p"], r5["d"], false)
			var d5: Vector2 = r5["d"]
			m.sim.dbg_squall(r5["p"] + d5 * 16.0, 92.0, 1.0)
			_place(r5["p"], float(r5["h"]), 4.5, 1.1, 7.2, 1)
		"wreck_crab":
			_ensure_voyage()
			var w: Dictionary = m.sim.world["wrecks"][0]
			var wp: Vector2 = w["pos"]
			var out: Vector2 = Vector2.from_angle(0.32)
			var bp: Vector2 = wp + out * 21.0
			m.sim.squalls = []
			m.sim.fogs = []
			m.sim.logs = []
			w["looted"] = false
			w["progress"] = 0.0
			_place(bp, (wp - bp).angle(), 1.2, 1.2, 4.0, 0)
			m.sim.boom = 60.0
			m.sim.flares = 3
			tw["mode"] = "salvage"
			tw["safe"] = false
			bot.salvage = true
		"fog_flare":
			_ensure_voyage()
			var kc: Dictionary = _ports()["kettle_cove"]
			var ap: Vector2 = kc["approach"]
			var out2: Vector2 = (ap - (kc["berth"] as Vector2)).normalized()
			m.sim.squalls = []
			m.sim.logs = []
			m.sim.fogs = []
			m.sim.fogs.append({"pos": ap + out2 * 14.0, "r": 58.0, "vel": Vector2.ZERO})
			m.sim.flares = 3
			m.sim.flare_t = 0.0
			_place(ap + out2 * 72.0, (-out2).angle(), 4.2, 1.2, 5.2, 0)
		"dock":
			_ensure_voyage()
			var kc2: Dictionary = _ports()["kettle_cove"]
			var ap2: Vector2 = kc2["approach"]
			var out3: Vector2 = (ap2 - (kc2["berth"] as Vector2)).normalized()
			_clear_weather(ap2, -out3, false)
			_place(ap2 + out3 * 46.0, (-out3).angle(), 3.8, 1.2, 5.0, 0)
			# staging: the stunt scenes batter the crates, so the filmed delivery is a careful one
			for cr in main.sim.crates:
				if String(cr["kind"]) != "scrap":
					cr["integ"] = maxf(float(cr["integ"]), 94.0)
		"dock_far":
			_ensure_voyage()
			var kc3: Dictionary = _ports()["kettle_cove"]
			var ap3: Vector2 = kc3["approach"]
			var out4: Vector2 = (ap3 - (kc3["berth"] as Vector2)).normalized()
			_clear_weather(ap3, -out4, false)
			_place(ap3 + out4 * 52.0, (-out4).angle(), 4.0, 1.2, 5.0, 0)
		"lighthouse":
			_ensure_voyage()
			m.sim.beacons_lit = 1
			var hs: Dictionary = _ports()["highspire"]
			var ha: Vector2 = hs["approach"]
			var out5: Vector2 = (ha - (hs["berth"] as Vector2)).normalized()
			_clear_weather(ha, -out5, false)
			_place(ha + out5 * 70.0, (-out5).angle(), 4.4, 1.2, 5.0, 0)
		"keep":
			pass

# ------------------------------------------------------------------ per-frame

func tweak_input(inp: Dictionary) -> Dictionary:
	var s = main.sim
	if tw.has("wind_dir"):
		s.wind_base_dir = float(tw["wind_dir"])
		s.wind_base_spd = float(tw["wind_spd"])
	if String(tw.get("mode", "")) == "heel_stunt":
		# hold the skiff on the edge: over-trim until the heel meter is deep in the red, ease before it goes over
		var h: float = absf(s.heel)
		tw["maxh"] = maxf(float(tw.get("maxh", 0.0)), h)
		var sd: float = signf(s.boom) if absf(s.boom) > 1.0 else s.side
		var mag: float = absf(s.boom)
		var want_mag: float = mag
		if h > 46.0:
			want_mag = mag + 32.0
		elif h < 38.0:
			want_mag = maxf(s.opt - 16.0, 8.0)
		want_mag = clampf(want_mag, 6.0, Rules.MAX_BOOM)
		inp["boom_delta"] = clampf((sd * want_mag - s.boom) / (Rules.BOOM_RATE * Rules.STEP), -1.0, 1.0)
	if String(tw.get("mode", "")) == "salvage":
		inp["winch"] = true
		inp["rudder"] = 0.0
		var want: float = (1.0 if s.boom >= 0.0 else -1.0) * Rules.MAX_BOOM
		inp["boom_delta"] = clampf((want - s.boom) / (Rules.BOOM_RATE * Rules.STEP), -1.0, 1.0)
	return inp

func _do_act(a: Dictionary) -> void:
	var m = main
	match String(a["do"]):
		"accept0":
			m.sim.accept_offer(0)
			m.port_ui.mark_dirty()
			m.audio.sfx("ui")
		"auto_stow":
			m.sim.auto_stow()
			m.port_ui.mark_dirty()
			m.audio.sfx("ui")
		"swap":
			var moved: bool = false
			for sl in range(12):
				if m.sim.slot_allowed(sl) and m.sim.slot_owner(sl) < 0:
					if m.sim.move_crate(0, sl):
						moved = true
						break
			if moved:
				m.port_ui.mark_dirty()
				m.audio.sfx("ui")
		"tab":
			m.port_ui.tab = int(a.get("arg", 0))
			m.port_ui.mark_dirty()
			m.audio.sfx("ui")

func _cam_update(b: Dictionary, lt: float) -> void:
	var cam = b.get("cam", "chase")
	var wv = main.world_view
	if typeof(cam) == TYPE_STRING:
		wv.cam_mode = "chase"
		return
	var k0: Array = cam[0]
	var k1: Array = cam[1]
	var u: float = smoothstep(0.0, 1.0, clampf(lt / maxf(float(b["len"]), 0.1), 0.0, 1.0))
	var ang: float = deg_to_rad(lerpf(float(k0[0]), float(k1[0]), u))
	var dist: float = lerpf(float(k0[1]), float(k1[1]), u)
	var h: float = lerpf(float(k0[2]), float(k1[2]), u)
	var fov: float = lerpf(float(k0[3]), float(k1[3]), u)
	var ly: float = lerpf(float(k0[4]), float(k1[4]), u)
	var ls: Dictionary = main.lerp_state()
	var p: Vector2 = ls["pos"]
	var hd: float = float(ls["hdg"])
	var base: Vector3 = Vector3(p.x, wv.wave_height(p.x, p.y), p.y)
	var f3: Vector3 = Vector3(cos(hd), 0.0, sin(hd))
	var s3: Vector3 = Vector3(-sin(hd), 0.0, cos(hd))
	var off: Vector3 = f3 * (cos(ang) * dist) + s3 * (sin(ang) * dist)
	wv.cam_mode = "free"
	wv.cam_free_pos = base + off + Vector3(0.0, h, 0.0)
	wv.cam_free_look = base + Vector3(0.0, ly, 0.0) + f3 * 1.5
	var lm: float = float(b.get("look_lh", 0.0))
	if lm > 0.0:
		var lh: Vector2 = main.sim.world["ports"]["highspire"]["island"]
		wv.cam_free_look = wv.cam_free_look.lerp(Vector3(lh.x, 24.0, lh.y), lm)
	wv.cam_free_fov = fov

func _begin_beat(b: Dictionary) -> void:
	if plan_i > 0 and tw.has("maxh"):
		print("MAXHEEL ", snappedf(float(tw["maxh"]), 0.1))
	b["t0"] = t
	beat_log.append({"id": b["id"], "t0": t, "len": b["len"]})
	overlay.clear_all()
	done_acts = {}
	shot_taken = false
	mood_lock = String(b.get("mood", ""))
	_scene(String(b.get("scene", "keep")), b)
	for c in b.get("cards", []):
		var style: String = String(c[4]) if c.size() > 4 else "tag"
		overlay.add_card(String(c[0]), String(c[1]), t + float(c[2]), t + float(c[2]) + float(c[3]), style)
	print("BEAT ", b["id"], " t=", snappedf(t, 0.01))
	if plan_i > 0 and float(tw.get("maxh", -1.0)) >= 0.0:
		pass

func _beat_done(b: Dictionary, lt: float) -> bool:
	if lt < float(b["len"]):
		return false
	if String(b.get("until", "")) == "result":
		if main.state != "result" and lt < float(b["len"]) + 70.0:
			return false
		if main.state == "result" and not b.has("result_t"):
			b["result_t"] = lt
		if main.state == "result" and lt < float(b.get("result_t", lt)) + 1.5:
			return false
	return true

func _keepalive() -> void:
	var s = main.sim
	if s.mode != "voyage":
		return
	for c in s.contracts:
		c["t_left"] = maxf(float(c["t_left"]), 80.0)
	if bool(tw.get("safe", true)):
		s.hull = 100.0
		s.water = minf(s.water, 8.0)
		s.leaks = 0
	else:
		s.hull = maxf(s.hull, 55.0)
		s.water = minf(s.water, 45.0)
	if s.capsize_t > 0.6:
		s.capsize_t = 0.0

func late_update(dt: float) -> void:
	if finished:
		tail -= dt
		if tail <= 0.0:
			_finish()
		return
	t += dt
	if plan_i < 0 or (plan_i < plan.size() and _beat_done(plan[plan_i], t - float(plan[plan_i]["t0"]))):
		plan_i += 1
		if plan_i >= plan.size():
			finished = true
			tail = 0.6
			return
		_begin_beat(plan[plan_i])
	var b: Dictionary = plan[plan_i]
	var lt: float = t - float(b["t0"])
	_keepalive()
	for i in range(b.get("acts", []).size()):
		var a: Dictionary = b["acts"][i]
		var key: String = "a%d" % i
		var at: float = float(a["at"])
		if at < 1.0 and cut == "walk":
			at = at * float(b["len"])
		if lt >= at and not done_acts.has(key):
			done_acts[key] = true
			_do_act(a)
	_cam_update(b, lt)
	# call-outs follow the live HUD layout
	overlay.callouts.clear()
	for co in b.get("callouts", []):
		var r: Variant = main.hud.anchors.get(String(co[0]), null)
		if r != null:
			overlay.add_callout(r, String(co[1]), float(b["t0"]) + float(co[2]), float(b["t0"]) + float(co[2]) + float(co[3]))
	overlay.now = t
	overlay.hud_on = main.hud.visible_hud and main.hud.visible
	var fo: float = float(b.get("fade_out", 0.0))
	overlay.black = 0.0
	if fo > 0.0:
		overlay.black = clampf((lt - (float(b["len"]) - fo)) / fo, 0.0, 1.0)
	if cut == "trailer" and plan_i == 0:
		overlay.black = clampf(1.0 - lt / 1.2, 0.0, 1.0)
	overlay.queue_redraw()
	# stills
	if b.has("shot") and not shot_taken and lt >= float(b["shot"]) and not qa:
		shot_taken = true
		main.screenshot("%s/%s.png" % [out_dir, String(b["name"])])
		print("SHOT ", b["name"])
	if qa and not shot_taken and lt >= minf(float(b["len"]) * 0.7, float(b["len"]) - 0.3):
		shot_taken = true
		main.screenshot("%s/qa_%02d_%s.png" % [out_dir, plan_i, String(b["id"])])
		print("QA ", b["id"])

func _finish() -> void:
	var f: FileAccess = FileAccess.open("%s/beats_%s.json" % [out_dir, cut], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"cut": cut, "total": t, "beats": beat_log}, "  "))
	print("FILM DONE total=", snappedf(t, 0.01), " state=", main.state)
	main.quit_app()
