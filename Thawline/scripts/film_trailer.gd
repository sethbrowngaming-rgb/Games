extends RefCounted
## The trailer: 14 shots on a 120 bpm grid (57.5 s). No HUD, no narration. The music is made separately from the same timeline.

const SEED := 23


static func durations() -> Dictionary:
	var arr = JSON.parse_string(FileAccess.get_file_as_string("res://film/trailer_timeline.json"))
	var d := {}
	for e in arr:
		d[e["name"]] = float(e["dur"])
	return d


static func scenes(f) -> Array:
	var D := durations()
	var L: Array = []

	L.append(f.sc("t01-open", D["t01-open"], func() -> void:
		f.fade_in = 1.0
		f.fade_out = 0.0
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 110.0
		s.furnace = 70.0
		f.place(rig + Vector3(7, 0, 9), PI)
		f.cam_fn = f.dolly(rig + Vector3(-34, 20, 52), rig + Vector3(-17, 9, 28), rig + Vector3(2, 3, 2), rig + Vector3(1, 2.2, 1), f.dur, 58.0)
		f.at(0.8, func() -> void: f.card("THE ICE KEEPS EVERYTHING"))
		f.at(4.3, func() -> void: f.card(""))))

	L.append(f.sc("t02-probe", D["t02-probe"], func() -> void:
		f.fade_in = 0.0
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		var c = f.core_near(rig, ["medium", "small"])
		var fc: float = f.face_to(c.pos, rig)
		var p: Vector3 = c.pos - f.dirv(fc) * 18.0
		f.place(p, fc)
		f.cam_fn = f.rel(6.0, 2.6, 1.6, 9.0, 1.0, 64.0, 0.25)
		f.at(0.5, func() -> void: f.press("thump"))
		f.at(1.6, func() -> void: f.goal = c.pos)))

	L.append(f.sc("t03-drill", D["t03-drill"], func() -> void:
		var s = f.fresh(SEED, false)
		var c = f.core_near(s.world.rig_pos, ["medium"])
		var p: Vector3 = c.pos + Vector3(-1.5, 0, 1.5)
		f.place(p, f.face_to(p, c.pos))
		c.reveal_t = 30.0
		f.cam_fn = f.orbit(c.pos, 4.2, 1.7, 0.5, 1.5, f.dur, 1.0, 55.0)
		f.at(0.3, func() -> void: f.drill_f = true)))

	L.append(f.sc("t04-carry", D["t04-carry"], func() -> void:
		var s = f.fresh(SEED, false)
		var c = f.core_near(s.world.rig_pos, ["medium"])
		c.state = "carried"
		s.carry = c.id
		var fc: float = f.face_to(c.pos, s.world.rig_pos)
		var p: Vector3 = c.pos + f.dirv(fc) * 6.0
		f.place(p, fc)
		f.goal = s.world.hatch_pos()
		f.cam_fn = f.rel(-5.5, 1.3, 1.4, 0.0, 1.5, 58.0, 0.0)))

	L.append(f.sc("t05-furnace", D["t05-furnace"], func() -> void:
		var s = f.fresh(SEED, false)
		var c = f.core_near(s.world.rig_pos, ["medium"])
		c.state = "carried"
		s.carry = c.id
		s.fuel = 40.0
		var h: Vector3 = s.world.hatch_pos()
		var pp: Vector3 = h + Vector3(0.6, 0, 1.4)
		f.place(pp, f.face_to(pp, h))
		f.cam_fn = f.orbit(h + Vector3(0, 0, 0.6), 7.0, 2.2, 1.2, 0.65, f.dur, 1.6, 56.0)
		f.at(0.2, func() -> void: f.press("use"))
		f.at(0.9, func() -> void: f.card("BURN IT TO SURVIVE"))
		f.at(4.0, func() -> void: f.card(""))))

	L.append(f.sc("t06-static", D["t06-static"], func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var fc := PI * 0.85
		f.place(p, fc)
		s.res = 55.0
		var e = f.spawn_static(f.ahead(p, fc, 17.0), p)
		e.state = "investigate"
		f.cam_fn = f.rel(5.5, 2.2, 1.2, 8.0, 1.2, 60.0, 0.2)
		f.at(0.4, func() -> void: f.card("EVERY FLAME WAKES THEM"))
		f.at(3.6, func() -> void: f.card(""))))

	L.append(f.sc("t07-flare", D["t07-flare"], func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var fc := PI * 0.85
		f.place(p, fc)
		s.res = 55.0
		f.spawn_static(f.ahead(p, fc, 12.0), p)
		f.cam_fn = f.rel(4.5, 1.8, 2.4, 7.0, 1.3, 56.0, 0.0)
		f.at(0.7, func() -> void: f.press("flare"))))

	L.append(f.sc("t08-shroud", D["t08-shroud"], func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 90.0
		s.furnace = 60.0
		var p: Vector3 = rig + Vector3(-2.5, 0, 6.5)
		f.place(p, f.face_to(p, rig))
		f.cam_fn = f.orbit(rig, 15.0, 3.6, 1.25, 0.9, f.dur, 2.4, 56.0)
		f.at(0.5, func() -> void: f.press("shroud"))))

	L.append(f.sc("t09-mimic", D["t09-mimic"], func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(-18, 0, 26)
		var fc: float = f.face_to(p, rig + Vector3(-60, 0, 62))
		f.place(p, fc)
		s.t = 85.0
		var mp: Vector3 = f.ahead(p, fc, 24.0)
		s.mimic = {"on": true, "pos": mp, "ttl": 30.0, "beep": 1.0}
		s.mimic_cd = 60.0
		f.cam_fn = f.rel(5.0, 2.0, 1.0, 12.0, 1.4, 60.0, 0.15)
		f.at(0.2, func() -> void: f.goal = f.ahead(p, fc, 9.0))
		f.at(2.3, func() -> void: f.press("flare"))))

	L.append(f.sc("t10-walker", D["t10-walker"], func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(-3, 0, 8)
		var fc: float = f.face_to(p, rig + Vector3(14, 0, 24))
		f.place(p, fc)
		s.res = 86.0
		s.body = 70.0
		f.spawn_walker(f.ahead(p, fc, 22.0), p)
		f.cam_fn = f.rel(6.0, 2.4, 1.8, 10.0, 1.8, 60.0, 0.1)
		f.at(2.4, func() -> void: f.press("shroud"))))

	L.append(f.sc("t11-storm", D["t11-storm"], func() -> void:
		var s = f.fresh(SEED, false)
		s.t = 165.0
		s.storm = 1.0
		s.body = 55.0
		var rig: Vector3 = s.world.rig_pos
		f.place(rig + Vector3(-6, 0, 22), PI * 0.9)
		f.goal = rig + Vector3(-4, 0, 6)
		f.run_f = true))

	L.append(f.sc("t12-relay", D["t12-relay"], func() -> void:
		var s = f.fresh(SEED, false)
		var rp: Vector3 = s.world.relay_pos
		var p: Vector3 = rp + Vector3(1.4, 0, 2.6)
		f.place(p, f.face_to(p, rp))
		s.data = 2
		s.t = 240.0
		s._use()
		f.cam_fn = f.dolly(rp + Vector3(-10, 3.0, 13), rp + Vector3(-7, 6.0, 10), rp + Vector3(0, 6, 0), rp + Vector3(0, 10, 0), f.dur, 62.0)
		f.at(0.5, func() -> void: f.press("buy_power"))))

	L.append(f.sc("t13-title", D["t13-title"], func() -> void:
		f.fade_out = 0.6
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 120.0
		s.furnace = 80.0
		f.place(rig + Vector3(6, 0, 9), PI)
		f.cam_fn = f.orbit(rig, 17.0, 3.4, 0.2, 0.75, f.dur, 2.6, 52.0)
		f.at(0.4, func() -> void: f.card("THAWLINE", "Burn the ice.  Silence the dead."))))

	L.append(f.sc("t14-end", D["t14-end"], func() -> void:
		f.fade_out = 1.2
		f.fresh(SEED, false)
		f.black = true
		f.at(0.5, func() -> void: f.card("FREE DEMO ON ITCH.IO", "o2cool168.itch.io/thawline"))))
	return L
