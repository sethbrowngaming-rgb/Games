extends RefCounted
## The narrated walkthrough: 13 segments. Each scene lasts as long as its narration line (durations come from the cue file).

const SEED := 23


static func scenes(f) -> Array:
	var L: Array = []

	L.append(f.sc("w01-intro", 8.0, func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 110.0
		s.furnace = 70.0
		f.place(rig + Vector3(7, 0, 9), PI)
		f.cam_fn = f.orbit(rig, 18.0, 4.0, 0.25, 1.1, f.dur, 2.4, 56.0)
		f.at(0.6, func() -> void: f.card("THAWLINE", "Burn the ice.  Silence the dead."))
		f.at(maxf(f.dur - 2.5, 3.0), func() -> void: f.card(""))))

	L.append(f.sc("w02-rig", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 90.0
		s.furnace = 60.0
		var p: Vector3 = rig + Vector3(8, 0, 11)
		f.place(p, f.face_to(p, rig))
		f.goal = rig + Vector3(5, 0, 6)
		f.stop_at = 0.5
		f.cam_fn = f.rel(6.5, 2.8, 2.0, 6.0, 1.2, 60.0, 0.4)))

	L.append(f.sc("w03-probe", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		var c = f.core_near(rig, ["medium", "small"])
		var fc: float = f.face_to(c.pos, rig)
		var p: Vector3 = c.pos - f.dirv(fc) * 18.0
		f.place(p, fc)
		f.at(1.2, func() -> void: f.press("thump"))
		f.at(maxf(f.dur * 0.55, 4.0), func() -> void: f.goal = c.pos)))

	L.append(f.sc("w04-drill", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var c = f.core_near(s.world.rig_pos, ["medium"])
		var p: Vector3 = c.pos + Vector3(-1.5, 0, 1.5)
		f.place(p, f.face_to(p, c.pos))
		c.reveal_t = 60.0
		f.at(0.8, func() -> void: f.drill_f = true)))

	L.append(f.sc("w05-thaw", 14.0, func() -> void:
		var s = f.fresh(SEED, true)
		var c = f.core_near(s.world.rig_pos, ["medium"])
		c.state = "carried"
		s.carry = c.id
		s.fuel = 40.0
		var h: Vector3 = s.world.hatch_pos()
		var fc: float = f.face_to(c.pos, s.world.rig_pos)
		var p: Vector3 = h + f.dirv(fc + PI) * 9.0
		f.place(p, f.face_to(p, h))
		var pp: Vector3 = h + Vector3(0.6, 0, 1.4)
		f.goal = pp
		f.stop_at = 0.5
		f.at(4.2, func() -> void:
			f.cam_fn = f.orbit(h + Vector3(0, 0, 0.6), 7.5, 2.4, 1.1, 0.6, maxf(f.dur - 4.2, 2.0), 1.5, 58.0)
			f.press("use"))))

	L.append(f.sc("w06-static", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var fc := PI * 0.85
		f.place(p, fc)
		s.res = 40.0
		var e = f.spawn_static(f.ahead(p, fc, 22.0), p)
		e.state = "investigate"))

	L.append(f.sc("w07-flare", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(9, 0, 15)
		var fc := PI * 0.85
		f.place(p, fc)
		s.res = 45.0
		f.spawn_static(f.ahead(p, fc, 20.0), p)
		f.at(maxf(f.dur * 0.55, 3.5), func() -> void: f.press("flare"))))

	L.append(f.sc("w08-shroud", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 90.0
		s.furnace = 60.0
		var p: Vector3 = rig + Vector3(-2.5, 0, 6.5)
		f.place(p, f.face_to(p, rig))
		f.cam_fn = f.orbit(rig, 15.0, 3.8, 1.25, 0.85, f.dur, 2.4, 56.0)
		f.at(1.5, func() -> void: f.press("shroud"))))

	L.append(f.sc("w09-walker", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(-3, 0, 8)
		var fc: float = f.face_to(p, rig + Vector3(14, 0, 24))
		f.place(p, fc)
		s.res = 86.0
		s.body = 70.0
		f.spawn_walker(f.ahead(p, fc, 24.0), p)
		f.cam_fn = f.rel(6.0, 2.4, 1.8, 10.0, 1.8, 60.0, 0.1)
		f.at(maxf(f.dur * 0.45, 3.0), func() -> void: f.press("shroud"))))

	L.append(f.sc("w10-mimic", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rig: Vector3 = s.world.rig_pos
		var p: Vector3 = rig + Vector3(-18, 0, 26)
		var fc: float = f.face_to(p, rig + Vector3(-60, 0, 62))
		f.place(p, fc)
		s.t = 85.0
		var mp: Vector3 = f.ahead(p, fc, 24.0)
		s.mimic = {"on": true, "pos": mp, "ttl": 60.0, "beep": 1.0}
		s.mimic_cd = 60.0
		f.at(1.0, func() -> void: f.goal = f.ahead(p, fc, 9.0))
		f.at(maxf(f.dur * 0.7, 5.0), func() -> void: f.press("flare"))))

	L.append(f.sc("w11-storm", 8.0, func() -> void:
		var s = f.fresh(SEED, true)
		s.t = 165.0
		s.storm = 1.0
		s.body = 55.0
		var rig: Vector3 = s.world.rig_pos
		f.place(rig + Vector3(-6, 0, 24), PI * 0.9)
		f.goal = rig + Vector3(-4, 0, 6)
		f.run_f = true))

	L.append(f.sc("w12-relay", 10.0, func() -> void:
		var s = f.fresh(SEED, true)
		var rp: Vector3 = s.world.relay_pos
		var p: Vector3 = rp + Vector3(1.4, 0, 2.6)
		f.place(p, f.face_to(p, rp))
		s.data = 2
		s.t = 240.0
		s._use()
		f.at(f.dur * 0.45, func() -> void:
			f.press("buy_power")
			f.cam_fn = f.dolly(rp + Vector3(-10, 3.5, 13), rp + Vector3(-8, 4.5, 11), rp + Vector3(0, 6, 0), rp + Vector3(0, 9, 0), maxf(f.dur * 0.5, 2.0), 62.0))))

	L.append(f.sc("w13-outro", 8.0, func() -> void:
		var s = f.fresh(SEED, false)
		var rig: Vector3 = s.world.rig_pos
		s.fuel = 120.0
		s.furnace = 80.0
		f.place(rig + Vector3(6, 0, 9), PI)
		f.cam_fn = f.orbit(rig, 17.0, 3.4, 0.2, 0.8, f.dur, 2.6, 52.0)
		f.at(1.0, func() -> void: f.card("THAWLINE", "Free demo on itch.io  -  o2cool168.itch.io/thawline"))))
	return L
