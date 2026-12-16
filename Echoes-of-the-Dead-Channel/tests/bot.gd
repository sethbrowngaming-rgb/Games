class_name Bot
extends RefCounted
## Plays a sector through the same input dictionary a human produces.
## Used by the headless tests to prove every sector can be finished.

var goals: Array = []
var gi := 0
var stuck := 0.0
var want_extract := false

func setup(s: Sim) -> void:
	goals.clear()
	gi = 0
	for it in s.items:
		if it.kind == "keycard":
			goals.append({"kind": "item", "ref": it})
	if not s.fusebox.is_empty():
		goals.append({"kind": "fuse"})
	for d in s.doors:
		goals.append({"kind": "door", "ref": d})
	for it in s.items:
		if it.kind in ["log", "tape"]:
			goals.append({"kind": "item", "ref": it})
	if not s.transmitter.is_empty():
		goals.append({"kind": "tx"})
	if not s.console.is_empty():
		goals.append({"kind": "console"})
	goals.append({"kind": "exit"})

func decide(s: Sim) -> Dictionary:
	var inp := {"move": Vector2.ZERO, "yaw": s.yaw}
	if gi >= goals.size():
		return inp
	var g: Dictionary = goals[gi]
	var target := Vector2.ZERO
	var freq := 107.9
	var reach := 1.6
	match g.kind:
		"item":
			if g.ref.taken:
				gi += 1
				return inp
			target = g.ref.pos
			if g.ref.freq > 0:
				freq = g.ref.freq
		"door":
			if g.ref.open:
				gi += 1
				return inp
			var side := _beside(s, g.ref.cell)
			target = side + (g.ref.pos - side).limit_length(0.9)
			freq = g.ref.freq
			reach = 0.3
		"fuse":
			if s.fusebox.done:
				gi += 1
				return inp
			target = s.fusebox.pos
			freq = s.fusebox.hint_freq
		"tx":
			if s.transmitter.done:
				gi += 1
				return inp
			target = s.transmitter.pos
			freq = s.transmitter.freq
		"console":
			if s.console.done:
				gi += 1
				return inp
			target = s.console.pos
			freq = s.console.carriers[s.console.idx]
		"exit":
			target = s.cell_center(s.elevator)
	inp.dial_set = freq
	# Survival first: go silent while anything is hunting, and break locks early.
	var threatened := false
	for st in s.statics:
		if st.state == "hunt" or st.lock > 0.55:
			threatened = true
	if threatened and not s.muted:
		inp.detune = true
	elif not threatened and s.muted:
		inp.detune = true
	var to := target - s.pos
	if to.length() > reach:
		var nxt := s.route_step(s.pos, target)
		var dir := nxt - s.pos
		if dir.length() > 0.01:
			inp.yaw = atan2(-dir.x, -dir.y)
			inp.move = Vector2(0, 1)
			if _wait_for_junction(s, dir.normalized()):
				inp.move = Vector2.ZERO
	else:
		if to.length() > 0.05:
			inp.yaw = atan2(-to.x, -to.y)
		match g.kind:
			"door":
				var dt_: Vector2 = g.ref.pos - s.pos
				inp.yaw = atan2(-dt_.x, -dt_.y)
				inp.use_held = true
			"fuse":
				if int(s.t * 60) % 30 == 0:
					inp.switch = s.fusebox.order[s.fusebox.entered.size()]
			"tx", "console":
				inp.use_held = true
			_:
				inp.use = int(s.t * 60) % 20 == 0
	return inp

func _wait_for_junction(s: Sim, dir: Vector2) -> bool:
	if s.upg.boots >= 2:
		return false
	var ahead := s.pos + dir * 0.9
	for j in s.junctions:
		if s.pos.distance_to(j.pos) >= j.radius and ahead.distance_to(j.pos) < j.radius and s.is_water(s.cell_of(ahead)):
			var ph := fmod(s.t + j.phase, Rules.ZAP_PERIOD)
			if j.on or Rules.ZAP_PERIOD - Rules.ZAP_ON - ph < 4.2:
				return true
	return false

func _beside(s: Sim, c: Vector2i) -> Vector2:
	var best := s.cell_center(c)
	var bd := 1 << 30
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = c + d
		if s.solid(n):
			continue
		var v: int = s.elev_dist[n.y * s.W + n.x]
		if v >= 0 and v < bd:
			bd = v
			best = s.cell_center(n)
	return best
