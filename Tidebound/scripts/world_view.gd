class_name WorldView
extends Node2D
## Draws every entity on top of the ocean shader: salvage, wrecks, creatures, the vessel in its three
## forms, buoys, lightning, particles. Everything is procedural (no external art assets).

const BRASS := Color(0.86, 0.66, 0.30)
const BRASS_DARK := Color(0.50, 0.36, 0.16)
const TEAL := Color(0.16, 0.62, 0.62)
const RUST := Color(0.55, 0.32, 0.2)
const STEEL := Color(0.45, 0.52, 0.58)
const AMBER := Color(1.0, 0.72, 0.25)
const CYAN := Color(0.4, 0.95, 1.0)
const GHOST := Color(0.4, 0.9, 1.0, 0.5)

var sim: Sim
var anim := 0.0
var particles: Array[Dictionary] = []
var corals: Array[Dictionary] = []
var font: Font
var _wake_acc := 0.0
var _ghost := false
var _mod := 1.0
var show_labels := true


func bind(s: Sim) -> void:
	sim = s
	font = ThemeDB.fallback_font
	_make_corals()
	particles.clear()


func _make_corals() -> void:
	corals.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var tries := 0
	while corals.size() < 70 and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(60.0, Rules.WORLD_W - 60.0), rng.randf_range(60.0, Rules.WORLD_H - 60.0))
		var h := sim.terrain.height_at(p)
		if h > -27.0 and h < -6.0 and sim.terrain.gradient_at(p).length() < 0.05:
			corals.append({"pos": p, "seed": rng.randf() * 100.0, "hue": rng.randi() % 3})


func _process(dt: float) -> void:
	if sim == null:
		return
	anim += dt
	_update_particles(dt)
	queue_redraw()


# ------------------------------------------------------------------------------------------------
#  particles
# ------------------------------------------------------------------------------------------------

func spawn(p: Vector2, v: Vector2, life: float, size: float, col: Color) -> void:
	if particles.size() > 320:
		return
	particles.append({"p": p, "v": v, "life": life, "max": life, "size": size, "col": col})


func _update_particles(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for q in particles:
		q.life = float(q.life) - dt
		if float(q.life) > 0.0:
			q.p = (q.p as Vector2) + (q.v as Vector2) * dt
			keep.append(q)
	particles = keep
	var speed := sim.vel.length()
	_wake_acc += dt
	if _wake_acc > 0.05 and speed > 30.0 and not sim.docked:
		_wake_acc = 0.0
		var back := -Vector2.from_angle(sim.angle)
		var d := sim.depth_here()
		match sim.mode:
			Rules.Mode.SKIFF:
				spawn(sim.pos + back * 16.0 + Vector2(randf_range(-4, 4), randf_range(-4, 4)), back * 22.0, 1.1, randf_range(3.0, 5.5), Color(1, 1, 1, 0.55))
			Rules.Mode.WALKER:
				if d > -0.5:
					spawn(sim.pos + Vector2(randf_range(-10, 10), randf_range(-8, 8)), Vector2(randf_range(-10, 10), randf_range(-14, -4)), 0.6, randf_range(2.0, 3.5), Color(0.8, 0.95, 1.0, 0.6))
				else:
					spawn(sim.pos + Vector2(randf_range(-10, 10), randf_range(-8, 8)), Vector2(randf_range(-6, 6), randf_range(-6, 6)), 0.7, randf_range(2.0, 3.5), Color(0.55, 0.5, 0.45, 0.5))
			_:
				if d > 1.0:
					spawn(sim.pos + Vector2(randf_range(-8, 8), -10.0), Vector2(randf_range(-6, 6), -26.0), 1.0, randf_range(2.0, 4.0), Color(0.75, 0.95, 1.0, 0.6))
	if sim.mode == Rules.Mode.POD and sim.depth_here() > 1.0 and randf() < dt * 6.0:
		spawn(sim.pos + Vector2(randf_range(-9, 9), -8.0), Vector2(randf_range(-4, 4), -30.0), 1.2, randf_range(2.0, 4.0), Color(0.8, 0.97, 1.0, 0.7))
	if sim.ascending > 0.0:
		spawn(sim.pos + Vector2(randf_range(-10, 10), randf_range(-10, 10)), Vector2(0, -40), 0.9, randf_range(3.0, 5.0), Color(0.9, 1, 1, 0.8))


# ------------------------------------------------------------------------------------------------
#  helpers
# ------------------------------------------------------------------------------------------------

func _c(col: Color) -> Color:
	if _ghost:
		return Color(GHOST.r, GHOST.g, GHOST.b, GHOST.a * col.a * _mod)
	return Color(col.r, col.g, col.b, col.a * _mod)


func _poly(pts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(pts, _c(col))


func _circ(p: Vector2, r: float, col: Color) -> void:
	draw_circle(p, r, _c(col))


func _line(a: Vector2, b: Vector2, col: Color, w: float = 2.0) -> void:
	draw_line(a, b, _c(col), w)


func _ellipse(center: Vector2, rx: float, ry: float, rot: float, col: Color, n: int = 20) -> void:
	var pts := PackedVector2Array()
	for i in range(n):
		var a := TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	_poly(pts, col)


func _text(p: Vector2, s: String, size: int, col: Color, width: float = 200.0) -> void:
	if font == null:
		return
	draw_string(font, p + Vector2(-width * 0.5 + 1.0, 1.0), s, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(0, 0, 0, 0.7))
	draw_string(font, p + Vector2(-width * 0.5, 0.0), s, HORIZONTAL_ALIGNMENT_CENTER, width, size, col)


func _hash_angle(id: String) -> float:
	return float(id.hash() % 628) / 100.0


# ------------------------------------------------------------------------------------------------
#  main draw
# ------------------------------------------------------------------------------------------------

func _draw() -> void:
	if sim == null:
		return
	_draw_corals()
	_draw_hazards()
	for s in sim.spots:
		_draw_spot(s)
	for c in sim.creatures:
		_draw_creature(c)
	for b in sim.buoys:
		_draw_buoy(b)
	_draw_vessel()
	for q in particles:
		var a := float(q.life) / float(q.max)
		var col: Color = q.col
		draw_circle(q.p, float(q.size) * (0.6 + 0.6 * (1.0 - a)), Color(col.r, col.g, col.b, col.a * a))
	for st in sim.strikes:
		_draw_strike(st)
	if sim.has_waypoint:
		var wp := sim.waypoint
		var r := 10.0 + 3.0 * sin(anim * 6.0)
		draw_arc(wp, r, 0.0, TAU, 24, Color(1, 1, 1, 0.85), 2.0)
		draw_circle(wp, 3.0, Color(1, 1, 1, 0.9))
	var f := sim.focus_spot
	if f != null:
		draw_arc(f.pos, f.radius, 0.0, TAU, 40, Color(1, 0.9, 0.5, 0.35 + 0.2 * sin(anim * 4.0)), 1.5)
		if sim.work_progress > 0.0:
			draw_arc(f.pos, f.radius + 8.0, -PI * 0.5, -PI * 0.5 + TAU * sim.work_progress, 40, Color(0.5, 1.0, 0.7, 0.95), 4.0)
	if sim.torch_t < 0.5:
		var dir := Vector2.from_angle(sim.angle)
		var k := 1.0 - sim.torch_t / 0.5
		for i in range(6):
			var o := dir * (24.0 + float(i) * 8.0) + Vector2(0, sin(anim * 40.0 + float(i)) * 3.0)
			draw_circle(sim.pos + o, (7.0 - float(i)) * k + 1.0, Color(1.0, 0.6 + 0.06 * float(i), 0.2, 0.75 * k))


func _draw_corals() -> void:
	for cr in corals:
		var p: Vector2 = cr.pos
		if sim.depth_at(p) > 6.0:
			continue
		var base_col: Color = [Color(0.95, 0.55, 0.45), Color(0.65, 0.4, 0.8), Color(0.3, 0.8, 0.7)][int(cr.hue)]
		var sd: float = cr.seed
		_ghost = false
		_mod = clampf(1.0 - maxf(0.0, sim.depth_at(p)) / 7.0, 0.0, 1.0)
		for i in range(7):
			var a := sd + float(i) * 0.9
			var len := 9.0 + 5.0 * sin(sd * 3.0 + float(i))
			var sway := sin(anim * 1.6 + sd + float(i)) * 1.6
			var tip := p + Vector2(cos(a), sin(a)) * len + Vector2(sway, 0)
			_line(p, tip, base_col.darkened(0.2), 2.0)
			_circ(tip, 2.4, base_col)
		_circ(p, 3.5, base_col.darkened(0.35))
	_mod = 1.0


func _draw_hazards() -> void:
	_ghost = false
	for hz in sim.hazards:
		var p: Vector2 = hz.pos
		var r: float = hz.r
		if hz.kind == "brine":
			if not sim.exposed(p):
				continue
			var pts := PackedVector2Array()
			for i in range(24):
				var a := TAU * float(i) / 24.0
				pts.append(p + Vector2(cos(a), sin(a)) * r * (0.82 + 0.18 * sin(a * 3.0 + float(str(hz.id).hash() % 7))))
			draw_colored_polygon(pts, Color(0.2, 0.8, 0.45, 0.62))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.7, 1.0, 0.55, 0.9), 2.0)
			for i in range(4):
				var bp := p + Vector2(cos(anim * 0.7 + float(i) * 1.7), sin(anim * 0.9 + float(i) * 2.3)) * r * 0.5
				draw_circle(bp, 2.0 + 1.5 * sin(anim * 3.0 + float(i)), Color(0.9, 1.0, 0.7, 0.7))
		else:
			if hz.hole:
				draw_circle(p, r * 0.8, Color(0.02, 0.03, 0.05, 0.95))
				draw_arc(p, r * 0.8, 0.0, TAU, 28, Color(0.35, 0.28, 0.2), 3.0)
			elif hz.revealed and sim.exposed(p):
				var wob := 1.0 + 0.04 * sin(anim * 10.0) * clampf(float(hz.timer), 0.0, 1.0)
				draw_arc(p, r * wob, 0.0, TAU, 30, Color(1.0, 0.75, 0.3, 0.6), 2.0)
				for i in range(6):
					var a2 := float(i) * 1.05 + 0.3
					draw_line(p + Vector2.from_angle(a2) * r * 0.2, p + Vector2.from_angle(a2 + 0.25) * r * 0.9, Color(0.1, 0.07, 0.05, 0.85), 2.0)


# ------------------------------------------------------------------------------------------------
#  spots
# ------------------------------------------------------------------------------------------------

func _draw_spot(s: Spot) -> void:
	if not sim.is_spot_known(s):
		return
	if s.kind == Spot.Kind.ORE and not s.revealed:
		return
	if s.done and s.kind != Spot.Kind.VAULT and s.kind != Spot.Kind.LENS:
		return
	var depth := sim.depth_at(s.pos)
	var dry := depth <= Rules.EXPOSED_DEPTH
	_ghost = not dry and s.kind != Spot.Kind.PIER and s.kind != Spot.Kind.RELAY
	_mod = 1.0
	if _ghost:
		_mod = 0.7 + 0.3 * sin(anim * 3.0 + s.pos.x * 0.01)
	elif not dry:
		_mod = 0.8
	draw_set_transform(s.pos, 0.0, Vector2.ONE)
	match s.kind:
		Spot.Kind.SCRAP:
			_art_scrap()
		Spot.Kind.ORE:
			_art_ore()
		Spot.Kind.WRECK:
			_art_wreck(s, false)
		Spot.Kind.VAULT:
			_art_wreck(s, true)
		Spot.Kind.STELE:
			_art_stele()
		Spot.Kind.LENS:
			_art_lens(s)
		Spot.Kind.RELAY:
			_art_relay(s)
		Spot.Kind.PIER:
			_art_pier()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _ghost:
		draw_arc(s.pos, 18.0 + 8.0 * fmod(anim, 1.5), 0.0, TAU, 24, Color(0.4, 0.95, 1.0, 0.5 * (1.0 - fmod(anim, 1.5) / 1.5)), 2.0)
	if show_labels and sim.pos.distance_to(s.pos) < 230.0 and s.kind != Spot.Kind.SCRAP and s.kind != Spot.Kind.ORE:
		var tag := s.title
		if s.kind == Spot.Kind.VAULT or s.kind == Spot.Kind.LENS:
			tag += "  [done]" if s.done else ("  [JAMMED]" if s.jammed else "")
		_ghost = false
		_mod = 1.0
		_text(s.pos + Vector2(0, -s.radius - 14.0), tag, 14, Color(1, 0.95, 0.8, 0.95), 260.0)
	_ghost = false
	_mod = 1.0


func _art_scrap() -> void:
	_poly(PackedVector2Array([Vector2(-14, 4), Vector2(-4, -8), Vector2(6, -3), Vector2(2, 8)]), RUST)
	_poly(PackedVector2Array([Vector2(2, -2), Vector2(14, -6), Vector2(16, 5), Vector2(6, 8)]), STEEL)
	_poly(PackedVector2Array([Vector2(-8, 6), Vector2(2, 2), Vector2(4, 10), Vector2(-6, 11)]), TEAL.darkened(0.2))
	_line(Vector2(-12, 3), Vector2(-2, -6), Color(0.85, 0.6, 0.35), 1.5)
	_circ(Vector2(10, 0), 2.0, BRASS)


func _art_ore() -> void:
	var glow := 0.5 + 0.5 * sin(anim * 3.0)
	_circ(Vector2.ZERO, 16.0, Color(1.0, 0.7, 0.2, 0.12 + 0.1 * glow))
	_poly(PackedVector2Array([Vector2(-10, 6), Vector2(-6, -12), Vector2(-1, 6)]), AMBER)
	_poly(PackedVector2Array([Vector2(-2, 7), Vector2(3, -16), Vector2(9, 7)]), Color(1.0, 0.85, 0.4))
	_poly(PackedVector2Array([Vector2(7, 7), Vector2(12, -7), Vector2(16, 7)]), Color(0.9, 0.55, 0.15))
	_line(Vector2(3, -14), Vector2(3, 2), Color(1, 1, 0.8, 0.7), 1.5)


func _art_wreck(s: Spot, vault: bool) -> void:
	var ang := _hash_angle(s.id)
	draw_set_transform(s.pos, ang, Vector2.ONE)
	var hull := PackedVector2Array([Vector2(-52, -2), Vector2(-40, -17), Vector2(30, -19), Vector2(54, -4), Vector2(46, 12), Vector2(-30, 17), Vector2(-50, 9)])
	_poly(hull, Color(0.30, 0.22, 0.17))
	_poly(PackedVector2Array([Vector2(-44, -3), Vector2(-34, -12), Vector2(26, -13), Vector2(44, -3), Vector2(38, 7), Vector2(-28, 11), Vector2(-42, 5)]), Color(0.20, 0.15, 0.12))
	for i in range(-4, 5):
		_line(Vector2(float(i) * 9.0, -12), Vector2(float(i) * 9.0 + 3.0, 10), Color(0.42, 0.3, 0.2), 2.0)
	_line(Vector2(-52, -2), Vector2(-40, -17), Color(0.5, 0.52, 0.5), 2.0)
	_line(Vector2(-22, -18), Vector2(-30, -42), Color(0.4, 0.3, 0.2), 3.0)       # broken mast
	for i in range(8):
		var bp := Vector2(-40.0 + float(i) * 11.0, -15.0 + 29.0 * fmod(float(i) * 0.37, 1.0))
		_circ(bp, 2.2, Color(0.62, 0.66, 0.6))
	if vault:
		var open := s.done
		var door := Color(1.0, 0.72, 0.25) if not s.jammed else Color(1.0, 0.25, 0.2)
		if open:
			door = Color(0.1, 0.1, 0.12)
		var gl := 0.6 + 0.4 * sin(anim * 3.5)
		if not open:
			_circ(Vector2(8, 0), 20.0, Color(door.r, door.g, door.b, 0.14 * gl))
		_circ(Vector2(8, 0), 11.0, Color(0.12, 0.1, 0.1))
		draw_arc(Vector2(8, 0), 11.0, 0.0, TAU, 24, _c(door), 3.0)
		for i in range(4):
			var a := float(i) * PI * 0.5 + anim * 0.3
			_line(Vector2(8, 0) + Vector2.from_angle(a) * 3.0, Vector2(8, 0) + Vector2.from_angle(a) * 10.0, door, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_set_transform(s.pos, 0.0, Vector2.ONE)


func _art_stele() -> void:
	_poly(PackedVector2Array([Vector2(-10, 20), Vector2(-9, -14), Vector2(0, -22), Vector2(9, -14), Vector2(10, 20)]), Color(0.26, 0.3, 0.34))
	var gl := 0.55 + 0.45 * sin(anim * 2.4 + 1.0)
	for i in range(4):
		_line(Vector2(-5, -10.0 + float(i) * 7.0), Vector2(5, -10.0 + float(i) * 7.0 + (3.0 if i % 2 == 0 else -2.0)), Color(0.4, 1.0, 0.9, 0.5 + 0.5 * gl), 2.0)
	_circ(Vector2(0, -2), 14.0, Color(0.3, 1.0, 0.9, 0.08 * gl))


func _art_lens(s: Spot) -> void:
	var open := s.done
	_poly(PackedVector2Array([Vector2(-30, 14), Vector2(-22, -14), Vector2(22, -14), Vector2(30, 14)]), Color(0.18, 0.2, 0.24))
	draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 30, _c(BRASS), 3.0)
	var gl := 0.6 + 0.4 * sin(anim * 3.0)
	if not open:
		_circ(Vector2.ZERO, 30.0, Color(0.3, 0.95, 1.0, 0.10 * gl))
		_circ(Vector2.ZERO, 13.0, Color(0.35, 0.95, 1.0, 0.7 + 0.3 * gl))
		_circ(Vector2(-4, -4), 4.0, Color(1, 1, 1, 0.9))
		for i in range(6):
			var a := float(i) * TAU / 6.0 - anim * 0.6
			_circ(Vector2.from_angle(a) * 24.0, 2.5, Color(0.5, 1.0, 1.0, 0.9))
	else:
		_circ(Vector2.ZERO, 12.0, Color(0.08, 0.08, 0.1))
	if s.jammed:
		draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 30, Color(1, 0.2, 0.2, 0.9), 3.0)


func _art_relay(s: Spot) -> void:
	_poly(PackedVector2Array([Vector2(-14, 20), Vector2(-8, -34), Vector2(8, -34), Vector2(14, 20)]), Color(0.9, 0.88, 0.82))
	_poly(PackedVector2Array([Vector2(-12, 2), Vector2(-10, -8), Vector2(10, -8), Vector2(12, 2)]), Color(0.75, 0.2, 0.18))
	_poly(PackedVector2Array([Vector2(-11, -16), Vector2(-9, -24), Vector2(9, -24), Vector2(11, -16)]), Color(0.75, 0.2, 0.18))
	_poly(PackedVector2Array([Vector2(-10, -34), Vector2(0, -46), Vector2(10, -34)]), Color(0.3, 0.3, 0.35))
	if s.restored:
		var gl := 0.7 + 0.3 * sin(anim * 4.0)
		_circ(Vector2(0, -38), 16.0, Color(1.0, 0.9, 0.5, 0.25 * gl))
		_circ(Vector2(0, -38), 5.0, Color(1.0, 0.95, 0.7))
		var a := anim * 1.4
		var beam := PackedVector2Array([Vector2(0, -38), Vector2(0, -38) + Vector2.from_angle(a - 0.12) * 190.0, Vector2(0, -38) + Vector2.from_angle(a + 0.12) * 190.0])
		draw_colored_polygon(beam, Color(1.0, 0.95, 0.6, 0.16))
		draw_arc(Vector2.ZERO, s.radius * 0.8, 0.0, TAU, 40, Color(1.0, 0.9, 0.5, 0.25), 2.0)
	else:
		_circ(Vector2(0, -38), 4.0, Color(0.15, 0.15, 0.18))
		_line(Vector2(-6, -30), Vector2(4, -12), Color(0.2, 0.2, 0.2, 0.8), 1.5)


func _art_pier() -> void:
	# floating sanctuary pier: planks, posts, lanterns, a little crane
	_poly(PackedVector2Array([Vector2(-56, -14), Vector2(56, -14), Vector2(62, 14), Vector2(-62, 14)]), Color(0.38, 0.26, 0.16))
	for i in range(-5, 6):
		_line(Vector2(float(i) * 10.5, -14), Vector2(float(i) * 11.2, 14), Color(0.25, 0.17, 0.1), 1.5)
	_line(Vector2(-56, -14), Vector2(56, -14), BRASS, 2.0)
	for px in [-50.0, 0.0, 50.0]:
		_circ(Vector2(px, -14), 4.0, BRASS_DARK)
		var gl := 0.6 + 0.4 * sin(anim * 2.5 + px)
		_circ(Vector2(px, -22), 9.0, Color(1.0, 0.8, 0.4, 0.2 * gl))
		_circ(Vector2(px, -22), 3.5, Color(1.0, 0.9, 0.55))
		_line(Vector2(px, -14), Vector2(px, -22), BRASS_DARK, 2.0)
	_line(Vector2(36, -14), Vector2(36, -44), Color(0.5, 0.4, 0.3), 3.0)
	_line(Vector2(36, -44), Vector2(10, -34), Color(0.5, 0.4, 0.3), 3.0)
	_line(Vector2(10, -34), Vector2(10, -22), Color(0.8, 0.8, 0.8, 0.8), 1.0)
	_poly(PackedVector2Array([Vector2(-44, 14), Vector2(-40, 26), Vector2(-26, 26), Vector2(-22, 14)]), Color(0.3, 0.2, 0.12))
	_ghost = false
	_mod = 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if sim.pos.distance_to(WorldGen.PIER_POS) > 230.0:
		_text(Vector2(WorldGen.PIER_POS.x, WorldGen.PIER_POS.y - 44.0), "Sanctuary Pier", 15, Color(1.0, 0.92, 0.7), 220.0)
	draw_set_transform(WorldGen.PIER_POS, 0.0, Vector2.ONE)


# ------------------------------------------------------------------------------------------------
#  creatures
# ------------------------------------------------------------------------------------------------

func _draw_creature(c: Creature) -> void:
	_ghost = false
	_mod = 1.0
	match c.kind:
		Creature.Kind.HUSK:
			if c.state == Creature.State.ATTACHED:
				return
			if not sim.exposed(c.pos):
				return
			_art_husk(c.pos, c.heading, c.phase, c.state == Creature.State.STUNNED, c.state == Creature.State.HUNT)
		Creature.Kind.EEL:
			if sim.is_creature_visible(c):
				_art_eel(c)
			elif sim.pos.distance_to(c.pos) < 420.0 and c.state == Creature.State.WANDER:
				var wob := fmod(anim * 0.8 + c.phase, 2.0)
				draw_arc(c.pos, 8.0 + wob * 14.0, 0.0, TAU, 20, Color(0.8, 0.95, 1.0, 0.25 * (1.0 - wob * 0.5)), 1.5)
		Creature.Kind.ANEMONE:
			_art_anemone(c)


func _art_husk(p: Vector2, heading: float, ph: float, stunned: bool, hunting: bool) -> void:
	draw_set_transform(p, heading, Vector2.ONE)
	var shell := Color(0.50, 0.46, 0.42) if not stunned else Color(0.36, 0.34, 0.34)
	for i in range(3):
		var sd := -1.0 if i % 2 == 0 else 1.0
		var wig := sin(ph * 7.0 + float(i)) * 2.5
		_line(Vector2(-4.0 + float(i) * 5.0, sd * 6.0), Vector2(-6.0 + float(i) * 6.0, sd * (14.0 + wig)), Color(0.35, 0.3, 0.28), 2.0)
	_ellipse(Vector2.ZERO, 14.0, 10.0, 0.0, shell)
	_ellipse(Vector2(1, 0), 10.0, 7.0, 0.0, shell.lightened(0.12))
	for i in range(7):
		var a := float(i) * 0.9 + 0.2
		_circ(Vector2(cos(a) * 7.0, sin(a) * 5.0), 1.8, Color(0.82, 0.8, 0.74))
	_line(Vector2(12, -4), Vector2(21, -9.0 + sin(ph * 6.0) * 2.0), Color(0.6, 0.35, 0.28), 3.0)
	_line(Vector2(12, 4), Vector2(21, 9.0 - sin(ph * 6.0) * 2.0), Color(0.6, 0.35, 0.28), 3.0)
	_circ(Vector2(11, -2), 1.5, Color(1.0, 0.3, 0.2) if hunting else Color(0.9, 0.9, 0.7))
	_circ(Vector2(11, 2), 1.5, Color(1.0, 0.3, 0.2) if hunting else Color(0.9, 0.9, 0.7))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _art_eel(c: Creature) -> void:
	var hunting := c.state == Creature.State.HUNT
	var dir := Vector2.from_angle(c.heading)
	var perp := Vector2(-dir.y, dir.x)
	var pts: Array[Vector2] = []
	for i in range(14):
		var wig := sin(c.phase * (9.0 if hunting else 4.0) - float(i) * 0.65) * (3.0 + float(i) * 0.5)
		pts.append(c.pos - dir * float(i) * 11.0 + perp * wig)
	for i in range(pts.size() - 1, -1, -1):
		var r := lerpf(9.0, 2.5, float(i) / float(pts.size()))
		var col := Color(0.62, 0.7, 0.78).darkened(float(i) * 0.02)
		draw_circle(pts[i], r, col)
		if i % 3 == 0:
			draw_circle(pts[i] + perp * 1.5, r * 0.4, Color(0.8, 0.9, 1.0, 0.5))
	draw_circle(pts[0] + dir * 3.0, 3.0, Color(1.0, 0.35, 0.3) if hunting else Color(0.8, 0.85, 0.9))
	_text(c.pos + Vector2(0, -26.0), "ECHO EEL", 12, Color(1.0, 0.6, 0.55), 120.0)
	if hunting:
		var w := fmod(anim * 1.5, 1.0)
		draw_arc(c.pos, 20.0 + w * 60.0, 0.0, TAU, 28, Color(1.0, 0.5, 0.4, 0.5 * (1.0 - w)), 2.0)


func _art_anemone(c: Creature) -> void:
	var p := c.pos
	var burned := sim.clock < c.disabled_until
	if not sim.exposed(p) and not (sim.clock < c.seen_until):
		return
	var dim := 0.3 if not sim.exposed(p) else 1.0
	var col := Color(0.95, 0.5, 0.5, dim) if not burned else Color(0.3, 0.28, 0.28, dim)
	var snared := sim.snared == c
	for i in range(11):
		var a := float(i) * TAU / 11.0 + c.phase * 0.1
		var reach := 12.0 + 5.0 * sin(anim * 2.0 + float(i) * 1.3)
		if snared:
			reach = 24.0 + 6.0 * sin(anim * 8.0 + float(i))
		var tip := p + Vector2(cos(a), sin(a)) * reach
		draw_line(p, tip, Color(col.r * 0.8, col.g * 0.8, col.b * 0.8, col.a), 2.0)
		draw_circle(tip, 2.6, col)
	draw_circle(p, 4.5, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6, col.a))
	if sim.clock < c.seen_until and not burned:
		draw_arc(p, 24.0, 0.0, TAU, 28, Color(1.0, 0.25, 0.2, 0.7 + 0.3 * sin(anim * 6.0)), 2.0)
		_text(p + Vector2(0, -30.0), "SIPHON ANEMONE", 12, Color(1.0, 0.6, 0.55), 160.0)
	if snared:
		draw_arc(p, 20.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(c.burn, 0.0, 1.0), 24, Color(1.0, 0.7, 0.2), 4.0)


func _draw_buoy(b: Dictionary) -> void:
	var p: Vector2 = b.pos
	var t := float(b.t)
	_ghost = false
	_mod = 1.0
	for k in range(3):
		var w := fmod(t * 0.9 + float(k) * 0.33, 1.0)
		draw_arc(p, 10.0 + w * 90.0, 0.0, TAU, 28, Color(1.0, 0.85, 0.3, 0.45 * (1.0 - w)), 2.0)
	draw_circle(p, 7.0, Color(0.9, 0.25, 0.2))
	draw_arc(p, 7.0, 0.0, TAU, 14, Color(1, 1, 1, 0.8), 2.0)
	draw_line(p, p + Vector2(0, -14), Color(0.9, 0.9, 0.9), 2.0)
	draw_circle(p + Vector2(0, -15), 2.5, Color(1.0, 0.9, 0.3, 0.7 + 0.3 * sin(anim * 12.0)))


func _draw_strike(st: Dictionary) -> void:
	var p: Vector2 = st.pos
	var t := float(st.t)
	if t < 0.9:
		var k := t / 0.9
		draw_arc(p, 46.0, 0.0, TAU, 30, Color(1.0, 1.0, 0.6, 0.25 + 0.5 * k), 2.0)
		draw_arc(p, 46.0 * (1.0 - k) + 4.0, 0.0, TAU, 24, Color(1.0, 1.0, 0.8, 0.5), 1.5)
	else:
		var pts := PackedVector2Array()
		var q := p + Vector2(0, -320)
		var seed_i := int(p.x * 7.0 + p.y * 3.0)
		for i in range(15):
			var u := float(i) / 14.0
			var jig := 0.0 if i == 0 or i == 14 else float((seed_i + i * 7919) % 41 - 20)
			pts.append(q.lerp(p, u) + Vector2(jig, 0))
		draw_polyline(pts, Color(1.0, 1.0, 0.85, 0.95), 3.0)
		draw_polyline(pts, Color(0.7, 0.85, 1.0, 0.35), 8.0)
		draw_circle(p, 30.0 * (1.4 - t), Color(1, 1, 0.9, 0.5))


# ------------------------------------------------------------------------------------------------
#  the vessel
# ------------------------------------------------------------------------------------------------

func _draw_vessel() -> void:
	_ghost = false
	_mod = 1.0
	var p := sim.pos
	var d := sim.depth_here()
	var under := sim.mode == Rules.Mode.POD and d > 1.0
	draw_set_transform(p, sim.angle, Vector2.ONE)
	match sim.mode:
		Rules.Mode.SKIFF:
			_art_skiff()
		Rules.Mode.WALKER:
			_art_walker()
		_:
			_art_pod(under)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if sim.stun > 0.0:
		for i in range(4):
			var a := anim * 14.0 + float(i) * 1.6
			draw_circle(p + Vector2(cos(a), sin(a)) * 18.0, 2.0, Color(1.0, 1.0, 0.5, 0.9))
	if sim.husk != null:
		_art_husk(p + Vector2(8, -10).rotated(sim.angle), sim.angle, anim, false, true)
	if sim.silent:
		draw_arc(p, 28.0, 0.0, TAU, 30, Color(0.5, 0.8, 1.0, 0.45), 2.0)
	if sim.snared != null:
		for i in range(5):
			var a2 := float(i) * TAU / 5.0 + anim
			draw_line(sim.snared.pos, p + Vector2.from_angle(a2) * 12.0, Color(0.95, 0.4, 0.5, 0.9), 3.0)
	# soft shadow / lantern glow in the dark
	var mood := smoothstep(-2.0, -24.0, sim.level_here)
	if mood > 0.05:
		draw_circle(p, 90.0, Color(1.0, 0.85, 0.5, 0.05 * mood))
		draw_circle(p, 44.0, Color(1.0, 0.85, 0.5, 0.05 * mood))


func _art_skiff() -> void:
	var hull := PackedVector2Array([Vector2(26, 0), Vector2(14, -10), Vector2(-14, -11), Vector2(-22, -6), Vector2(-22, 6), Vector2(-14, 11), Vector2(14, 10)])
	draw_colored_polygon(PackedVector2Array([Vector2(26, 0), Vector2(14, -12), Vector2(-14, -13), Vector2(-24, -7), Vector2(-24, 7), Vector2(-14, 13), Vector2(14, 12)]), Color(0, 0, 0, 0.18))
	draw_colored_polygon(hull, TEAL.darkened(0.15))
	draw_polyline(hull + PackedVector2Array([hull[0]]), BRASS, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(16, 0), Vector2(8, -6), Vector2(-12, -6), Vector2(-16, 0), Vector2(-12, 6), Vector2(8, 6)]), Color(0.36, 0.26, 0.17))
	for i in range(-2, 3):
		draw_line(Vector2(float(i) * 5.0, -5), Vector2(float(i) * 5.0, 5), Color(0.25, 0.17, 0.11), 1.0)
	# cog + mast with wind sail
	draw_circle(Vector2(-6, 0), 5.0, BRASS_DARK)
	draw_arc(Vector2(-6, 0), 5.0, anim * 2.0, anim * 2.0 + TAU, 8, BRASS, 2.0)
	var wind_rel := sim.wind.angle() - sim.angle
	var sail := Vector2.from_angle(wind_rel) * 10.0
	draw_line(Vector2(2, 0), Vector2(2, 0) + sail, Color(0.95, 0.9, 0.8), 3.0)
	draw_circle(Vector2(2, 0), 2.5, BRASS)
	draw_circle(Vector2(18, 0), 2.5, Color(1.0, 0.9, 0.55))
	draw_circle(Vector2(18, 0), 7.0, Color(1.0, 0.85, 0.45, 0.18))


func _art_walker() -> void:
	var ph := sim.walk_phase
	var moving := sim.vel.length() > 8.0
	# six legs: hip -> knee -> foot with an alternating gait
	for i in range(6):
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := float(i / 2)
		var hip := Vector2(10.0 - row * 10.0, side * 7.0)
		var gait := sin(ph * 2.2 + float(i) * PI) if moving else 0.0
		var lift := maxf(0.0, gait)
		var foot := Vector2(10.0 - row * 10.0 + gait * 7.0, side * (20.0 + lift * 3.0))
		var knee := Vector2(hip.x + gait * 3.0, side * (17.0 + lift * 6.0))
		draw_line(hip, knee, BRASS_DARK, 3.0)
		draw_line(knee, foot, BRASS, 2.5)
		draw_circle(foot, 2.2, Color(0.25, 0.18, 0.1))
	var hull := PackedVector2Array([Vector2(20, 0), Vector2(11, -9), Vector2(-12, -10), Vector2(-18, -4), Vector2(-18, 4), Vector2(-12, 10), Vector2(11, 9)])
	draw_colored_polygon(hull, TEAL.darkened(0.25))
	draw_polyline(hull + PackedVector2Array([hull[0]]), BRASS, 2.0)
	draw_circle(Vector2(0, 0), 7.0, Color(0.12, 0.2, 0.24))
	draw_arc(Vector2(0, 0), 7.0, 0.0, TAU, 14, BRASS, 2.0)
	draw_circle(Vector2(2, -1), 3.0, Color(0.6, 0.95, 1.0, 0.85))
	draw_circle(Vector2(15, 0), 2.5, Color(1.0, 0.9, 0.55))
	draw_circle(Vector2(15, 0), 7.0, Color(1.0, 0.85, 0.45, 0.2))


func _art_pod(under: bool) -> void:
	var a := 0.82 if under else 1.0
	draw_circle(Vector2.ZERO, 17.0, Color(0, 0, 0, 0.18))
	draw_circle(Vector2.ZERO, 15.0, Color(0.55, 0.4, 0.2, a))
	draw_circle(Vector2.ZERO, 13.0, Color(0.75, 0.55, 0.28, a))
	draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 24, BRASS, 2.5)
	for i in range(8):
		var an := float(i) * TAU / 8.0
		draw_circle(Vector2.from_angle(an) * 11.0, 1.2, BRASS_DARK)
	draw_circle(Vector2(5, 0), 5.5, Color(0.1, 0.18, 0.22))
	draw_circle(Vector2(5, 0), 4.0, Color(0.5, 0.95, 1.0, 0.9))
	draw_circle(Vector2(6, -1), 1.3, Color(1, 1, 1, 0.9))
	var seal := 0.5 + 0.5 * sin(anim * 5.0)
	draw_circle(Vector2(-9, 0), 2.0, Color(1.0, 0.3 + 0.4 * seal, 0.2, 0.95))
