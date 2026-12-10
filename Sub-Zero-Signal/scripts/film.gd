extends Node
## Film director: plays scripted shots through the real game (same Sim, view, HUD, panels and audio) so
## Godot's Movie Maker can record them. Used to make the walkthrough and the trailer.
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film walkthrough cues.json log.json
##   godot --path . --write-movie out.avi --fixed-fps 30 -- --film trailer cues.json log.json
## cues.json maps segment ids to a minimum length in seconds (e.g. narration length); log.json receives the
## frame range of every segment so the edit can line up sound with picture.

const R = preload("res://scripts/rules.gd")
const Sim = preload("res://scripts/sim.gd")
const SaveSystem = preload("res://scripts/save_system.gd")

const FPS := 30.0
const SEED := 1984

var main: Node
var sim: Sim
var film_name := ""
var cues: Dictionary = {}
var log_path := ""
var frame_n := 0
var segs: Array = []
var seg_id := ""
var seg_start := 0
var inp := {"move": Vector2.ZERO, "look": Vector2.ZERO, "tune": 0.0, "sprint": false, "interact": false, "crank": false}
var stills_dir := ""
var drift := 0.0            # slow idle yaw drift while padding a segment (radians per second)

var overlay: CanvasLayer
var black: ColorRect
var card: Label
var card_sub: Label


func setup(m: Node, p_name: String, cues_path: String, p_log: String) -> void:
	main = m
	sim = m.sim
	film_name = p_name
	log_path = p_log
	stills_dir = cues_path
	if cues_path != "" and FileAccess.file_exists(cues_path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(cues_path))
		if d is Dictionary:
			cues = d
	var vp := m.get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X if p_name == "stills" else Viewport.MSAA_DISABLED
	overlay = CanvasLayer.new()
	overlay.layer = 50
	add_child(overlay)
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = _make_label(64, Color(0.86, 0.92, 1.0))
	card_sub = _make_label(28, Color(1.0, 0.68, 0.26))


func _make_label(sz: int, c: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	overlay.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return l


func on_event(e: Dictionary) -> void:
	if String(e.type) in ["msg", "step"]:
		if String(e.type) == "msg":
			print("  f%05d [%s] msg: %s" % [frame_n, seg_id, String(e.get("text", ""))])
		return
	print("  f%05d [%s] %s" % [frame_n, seg_id, str(e)])


func take_input() -> Dictionary:
	var d := inp.duplicate()
	inp.look = Vector2.ZERO
	return d


func run() -> void:
	SaveSystem.delete_save()
	if film_name == "trailer":
		await _trailer()
	elif film_name == "stills":
		await _stills()
	else:
		await _walkthrough()
	_close_seg()
	var f := FileAccess.open(log_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"fps": FPS, "frames": frame_n, "segments": segs}, "  "))
		f.close()
	print("FILM DONE ", film_name, " frames=", frame_n)
	get_tree().quit()


# ======================================================================== timing primitives

func frame() -> void:
	await get_tree().process_frame
	frame_n += 1
	if drift != 0.0:
		sim.yaw = wrapf(sim.yaw + drift / FPS, -PI, PI)


func wait(sec: float) -> void:
	for i in maxi(1, int(round(sec * FPS))):
		await frame()


func seg(id: String) -> void:
	_close_seg()
	seg_id = id
	seg_start = frame_n


func _close_seg() -> void:
	if seg_id != "":
		segs.append({"id": seg_id, "start": seg_start, "end": frame_n})
		seg_id = ""


## Hold the current segment until it is at least as long as its cue (narration) plus a tail.
func pad(tail: float = 0.6) -> void:
	var need := int(ceil((float(cues.get(seg_id, 0.0)) + tail) * FPS))
	while frame_n - seg_start < need:
		await frame()


func fade(to_black: bool, sec: float = 0.3) -> void:
	var n := maxi(1, int(round(sec * FPS)))
	for i in n:
		var t := float(i + 1) / n
		black.color.a = t if to_black else 1.0 - t
		await frame()


func show_card(title: String, sub: String = "") -> void:
	card.text = title
	card_sub.text = sub
	card.position.y = -30.0 if sub != "" else 0.0
	card_sub.position.y = 60.0
	card.modulate.a = 1.0
	card_sub.modulate.a = 1.0 if sub != "" else 0.0


func hide_card() -> void:
	card.modulate.a = 0.0
	card_sub.modulate.a = 0.0


# ======================================================================== game-state helpers

func start(day: int = 1) -> void:
	sim.new_game(SEED, "guided", "standard")
	main.view.reset()
	main.hud.reset()
	sim.pop_events()
	main._enter_play()
	sim.day = day


## Cut to a place and time. Clears wraiths, messages and held input so each shot starts clean.
func place(p: Vector2, look_at: Vector2, phase: int, frac: float, pitch: float = 0.0, keep_stalkers: bool = false) -> void:
	sim.phase = phase
	sim.phase_time = float(sim.phase_len[phase]) * frac
	sim.siren_sent = phase == R.PHASE_NIGHT or frac > 0.8
	sim.pos = p
	sim.yaw = Sim.bearing_to(p, look_at)
	sim.pitch = pitch
	sim.sleeping = false
	sim.target = {}
	sim.hold = 0.0
	if not keep_stalkers:
		sim.stalkers.clear()
	sim.flare_list.clear()
	sim.inside = sim.world.building_at(p)
	main.view.indoor_blend = 1.0 if sim.inside != "" else 0.0
	main.view.film_weaver_vis = -1.0
	main.acc = 0.0
	main.hud.lines.clear()
	main.hud.banner_t = 0.0
	inp.move = Vector2.ZERO
	inp.interact = false
	inp.sprint = false
	inp.crank = false
	drift = 0.0


func press(key: String) -> void:
	main.pending[key] = true


func face(target: Vector2, sec: float, pitch_to: float = 0.0) -> void:
	var y0 := sim.yaw
	var y1 := Sim.bearing_to(sim.pos, target)
	var p0 := sim.pitch
	var n := maxi(1, int(round(sec * FPS)))
	for i in n:
		var t := smoothstep(0.0, 1.0, float(i + 1) / n)
		sim.yaw = lerp_angle(y0, y1, t)
		sim.pitch = lerpf(p0, pitch_to, t)
		await frame()



# Keep the Weaver where it is and pin how visible it is, so a shot can hold on it.
# Battery 0 stops the look-exposure drain (the Weaver would otherwise vanish behind you).
func weaver_hold(vis: float) -> void:
	sim.battery = 0.0
	sim.weaver.slide = 99.0
	sim.weaver.goal = sim.weaver.angle
	main.view.film_weaver_vis = vis


# Runs alongside other moves (call without await); does not advance frame_n.
func weaver_ramp(from: float, to: float, sec: float) -> void:
	var n := maxi(1, int(round(sec * FPS)))
	for i in n:
		main.view.film_weaver_vis = lerpf(from, to, smoothstep(0.0, 1.0, float(i + 1) / n))
		await get_tree().process_frame

func walk_to(p: Vector2, max_sec: float, run: bool = false, stop_dist: float = 0.6) -> void:
	var path := PackedVector2Array()
	if sim.world.segment_blocked(sim.pos, p):
		path = sim.world.find_path(sim.pos, p)
	var i := 0
	var t := 0.0
	while t < max_sec and sim.pos.distance_to(p) > stop_dist:
		var wp: Vector2 = path[i] if i < path.size() else p
		if i < path.size() and sim.pos.distance_to(wp) < 1.2:
			i += 1
			continue
		sim.yaw = lerp_angle(sim.yaw, Sim.bearing_to(sim.pos, wp), 0.12)
		sim.pitch = lerpf(sim.pitch, 0.0, 0.1)
		inp.move = Vector2(0, 1)
		inp.sprint = run
		await frame()
		t += 1.0 / FPS
	inp.move = Vector2.ZERO
	inp.sprint = false


func tune_to(f: float, sec: float) -> void:
	var n := maxi(1, int(round(sec * FPS)))
	var f0 := sim.freq
	for i in n:
		var t := smoothstep(0.0, 1.0, float(i + 1) / n)
		inp.tune = lerpf(f0, f, t) - sim.freq
		await frame()
		inp.tune = 0.0


func hold_interact(sec: float) -> void:
	inp.interact = true
	await wait(sec)
	inp.interact = false


func open_panel(id: String) -> void:
	main._open_panel(id)
	await wait(0.1)


func click(prefix: String) -> bool:
	for b in main.panels.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.visible and not btn.disabled and btn.text.begins_with(prefix):
			btn.grab_focus()
			await wait(0.45)
			btn.pressed.emit()
			return true
	return false


func slide(to: float, sec: float) -> void:
	var sliders: Array = main.panels.find_children("*", "HSlider", true, false)
	if sliders.is_empty():
		return
	var s := sliders[0] as HSlider
	s.grab_focus()
	var v0 := s.value
	var n := maxi(1, int(round(sec * FPS)))
	for i in n:
		s.value = lerpf(v0, to, smoothstep(0.0, 1.0, float(i + 1) / n))
		await frame()


func close_panel() -> void:
	main.panels.close()
	await frame()


func stalker(p: Vector2, night: bool, state: String = "wander") -> Dictionary:
	var s := sim._add_stalker(p, night)
	s.state = state
	return s


# A wraith pressed against the lit north window, seen from outside at night.
# (From inside, the wall hides it.) Stunned so the window wards don't repel it.
func window_wraith() -> Dictionary:
	sim.window_state[1].integrity = sim.window_max() * 0.75
	place(Vector2(0.8, -14.0), Vector2(-3.5, -5.2), R.PHASE_NIGHT, 0.5, 0.05)
	sim.flashlight = false
	var s := stalker((sim.world.windows[1].outside as Vector2) + Vector2(-0.35, 0.5), true, "window")
	s.window = 1
	s.stun = 99.0
	s.heading = PI * 0.5   # facing the glass
	return s


# ======================================================================== free camera (trailer)

func cam(from: Vector3, to: Vector3, look_from: Vector3, look_to: Vector3, sec: float, fov: float = 60.0) -> void:
	var v = main.view
	v.film_cam_active = true
	v.film_fov = fov
	var n := maxi(1, int(round(sec * FPS)))
	for i in n:
		var t := smoothstep(0.0, 1.0, float(i) / maxf(1.0, n - 1.0)) * 0.6 + float(i) / maxf(1.0, n - 1.0) * 0.4
		v.film_cam_pos = from.lerp(to, t)
		v.film_cam_look = look_from.lerp(look_to, t)
		var gp := Vector2(v.film_cam_pos.x, v.film_cam_pos.z)
		sim.pos = gp
		await frame()


func gy(p: Vector2) -> float:
	return sim.world.height(p.x, p.y)


func g3(p: Vector2, up: float) -> Vector3:
	return Vector3(p.x, gy(p) + up, p.y)


# ======================================================================== walkthrough (narrated)

func _walkthrough() -> void:
	# 1. title
	seg("title")
	main._to_title()
	await pad(0.4)
	# 2. inside the station
	await fade(true, 0.25)
	main.menus.hide_menus()
	start(1)
	place(Vector2(1.0, 2.6), Vector2(0.0, -4.1), R.PHASE_CALM, 0.04)
	sim.flashlight = false
	main.hud.lines.clear()
	seg("interior")
	await fade(false, 0.35)
	await wait(0.8)
	await face(Vector2(4.2, -4.4), 2.4, 0.05)
	await wait(0.5)
	await face(Vector2(-6.6, -2.0), 3.0, -0.15)
	await wait(0.4)
	await face(Vector2(6.6, -2.5), 3.4, -0.1)
	drift = -0.05
	await pad()
	drift = 0.0
	# 3. out the door, watch + radio
	seg("hud")
	place(Vector2(0.0, 1.5), Vector2(0.0, 20.0), R.PHASE_CALM, 0.06)
	await walk_to(Vector2(0.0, 13.0), 4.5)
	await face(Vector2(-12.0, 30.0), 2.0)
	drift = 0.04
	await pad()
	drift = 0.0
	# 4. tune to the Ice Core Shed and lock
	seg("tune")
	var shed: Vector2 = sim.world.buildings["iceshed"].center
	var shed_f := float(sim._signal("iceshed").freq)
	sim.discovered.erase("iceshed")
	sim.bearings = sim.bearings.filter(func(b: Dictionary) -> bool: return String(b.sig) == "home")
	await face(shed, 1.5)
	await tune_to(shed_f - 0.9, 3.0)
	await tune_to(shed_f, 2.5)
	await wait(2.5)
	await pad()
	# 5. field map with two bearings crossing
	seg("map")
	var p2 := Vector2(40, 30)
	if not sim.bearings.any(func(b: Dictionary) -> bool: return String(b.sig) == "iceshed"):
		sim.bearings.append({"sig": "iceshed", "from": sim.pos, "ang": Sim.bearing_to(sim.pos, shed), "name": "ICE CORE SHED - EMERG XMTR", "kind": "site"})
	sim.bearings.append({"sig": "iceshed", "from": p2, "ang": Sim.bearing_to(p2, shed), "name": "ICE CORE SHED - EMERG XMTR", "kind": "site"})
	await open_panel("map")
	await pad(0.8)
	await close_panel()
	# 6. scavenge the workshop
	seg("loot")
	var ws: Vector2 = sim.world.door_outside("workshop", 4.0)
	place(ws, Vector2(36.4, 24.3), R.PHASE_CALM, 0.35)
	await walk_to(Vector2(35.3, 24.6), 4.0, false, 0.3)
	await face(Vector2(36.4, 24.3), 0.5, -0.35)
	await hold_interact(2.4)
	await face(Vector2(36.4, 27.7), 0.9, -0.35)
	await hold_interact(2.4)
	await pad()
	# 7. workbench: craft the fuse
	seg("craft")
	place(Vector2(-5.2, -2.0), Vector2(-6.6, -2.0), R.PHASE_CALM, 0.5, -0.2)
	sim.inv.wire = maxi(int(sim.inv.wire), 4)
	sim.inv.coil = maxi(int(sim.inv.coil), 2)
	sim.inv.tube = maxi(int(sim.inv.tube), 2)
	await wait(0.8)
	await open_panel("workbench")
	await wait(2.0)
	await click("Craft")
	await pad(1.0)
	await close_panel()
	# 8. ice core shed breaker -> tape 1
	seg("breaker")
	place(sim.world.door_outside("iceshed", 2.0), Vector2(74.6, -120.3), R.PHASE_CALM, 0.85)
	if sim.fuses < 1:
		sim.fuses = 1
	await walk_to(Vector2(74.4, -118.6), 4.0, false, 0.3)
	await face(Vector2(74.6, -120.3), 0.5, -0.1)
	await hold_interact(3.6)
	await pad()
	# 9. storm: a wraith hunts heat; flare decoy, then go cold and slip aside
	seg("storm")
	place(Vector2(-30, 60), Vector2(-30, 40), R.PHASE_STORM, 0.55)
	sim.heater_on = true
	var st := stalker(Vector2(-30, 44), false, "track")
	await wait(3.0)
	await face(st.pos, 0.6, 0.02)
	press("fire_flare")
	await wait(0.8)
	press("heater_toggle")
	await wait(0.7)
	press("radio_toggle")
	while frame_n - seg_start < int(11.0 * FPS):
		await frame()
	inp.move = Vector2(1, 0)
	await wait(3.8)
	inp.move = Vector2.ZERO
	press("crouch_toggle")
	await face(st.pos, 0.8, 0.0)
	await pad()
	sim.crouch = false
	sim.heater_on = false
	sim.radio_on = true
	# 10. night: generator split, a wraith at the window
	seg("night")
	sim.window_state[1].integrity = sim.window_max() * 0.62
	place(Vector2(5.4, -2.2), Vector2(6.6, -2.5), R.PHASE_NIGHT, 0.25)
	var w := stalker(sim.world.windows[1].outside + Vector2(0, -10), true)
	w.state = "wander"
	sim.set_gen_mode(2)
	await wait(0.6)
	await open_panel("generator")
	await wait(1.2)
	await slide(0.35, 2.0)
	await wait(1.6)
	await close_panel()
	place(Vector2(-3.5, -1.6), Vector2(-3.5, -5.0), R.PHASE_NIGHT, 0.3, 0.05, true)
	await pad()
	# 11. sleep to dawn
	seg("sleep")
	place(Vector2(-5.4, 3.0), Vector2(-6.4, 3.0), R.PHASE_NIGHT, 0.86, -0.25)
	await wait(0.5)
	inp.interact = true
	await wait(1.3)
	inp.interact = false
	await pad(1.2)
	# 12. decode a tape at the console
	seg("decode")
	sim.day = 2
	place(Vector2(0.0, -2.6), Vector2(0.0, -4.1), R.PHASE_CALM, 0.1, -0.1)
	sim.tapes = [0, 1]
	sim.decoded = [0]
	sim.decode_slot = -1
	await open_panel("console")
	await wait(1.5)
	await click("Decode")
	await pad(0.8)
	await close_panel()
	# 13. relay alpha
	seg("relay")
	sim.inv.coil = 2
	sim.inv.tube = 1
	sim.dish_searched = true
	place(Vector2(-124.5, -96.0), Vector2(-127.6, -99.6), R.PHASE_STORM, 0.2)
	await wait(0.6)
	await walk_to(Vector2(-126.4, -98.3), 2.0, false, 0.3)
	await face(Vector2(-127.6, -99.6), 0.4, -0.2)
	await hold_interact(6.2)
	await face(Vector2(-132.0, -104.0), 1.6, 0.25)
	await pad()
	# 14. the whiteout weaver
	seg("weaver")
	sim.day = 3
	place(Vector2(-20, 70), Vector2(-20, 50), R.PHASE_NIGHT, 0.35)
	sim.flashlight = true
	sim.battery = 80.0
	await wait(2.0)
	if not sim.weaver.is_empty() and sim.weaver.active:
		await face(sim.weaver.pos, 1.6, 0.12)
		await wait(2.2)
		await face(sim.pos + Vector2(0, -30), 1.2, -0.05)
	await pad()
	# 15. transmit
	seg("transmit")
	sim.tapes = [0, 1, 2, 3]
	sim.decoded = [0, 1, 2, 3]
	sim.dish_repaired = true
	sim.set_gen_mode(2)
	place(Vector2(0.0, -2.6), Vector2(0.0, -4.1), R.PHASE_NIGHT, 0.2, -0.1)
	await open_panel("console")
	await wait(1.8)
	await click("TRANSMIT")
	await wait(1.0)
	await close_panel()
	await face(Vector2(-3.5, -5.0), 1.5, 0.05)
	sim.transmit_progress = maxf(sim.transmit_progress, 0.55)
	await pad()
	# 16. evacuation confirmed
	seg("end")
	sim.transmit_progress = 0.995
	var guard := 0
	while sim.outcome == "" and guard < 300:
		await frame()
		guard += 1
	await pad(1.5)
	await fade(true, 0.6)


# ======================================================================== trailer (no narration)

const BEAT := 0.8   # 75 bpm: one beat is exactly 24 frames, so every cut lands on the score's grid


## Hold until this segment is exactly n beats long.
func beats(n: float) -> void:
	var need := int(round(n * BEAT * FPS))
	while frame_n - seg_start < need:
		await frame()


func _trailer() -> void:
	var B := BEAT
	main.hud.cinematic = true
	main.hud.hints = false   # no key-binding strip in marketing footage
	start(1)
	sim.flashlight = false
	sim.radio_on = true
	black.color.a = 1.0
	# opening cards on black (6 beats)
	seg("t_cold_open")
	show_card("1984", "KESTREL POLAR STATION")
	await wait(B * 5)
	hide_card()
	await beats(6)
	# drone push-in on the station, calm (8)
	seg("t_station")
	place(Vector2(30, 40), Vector2.ZERO, R.PHASE_CALM, 0.3)
	black.color.a = 0.0
	await cam(g3(Vector2(34, 52), 9.0), g3(Vector2(16, 26), 4.0), g3(Vector2(0, 0), 2.0), g3(Vector2(0, 0), 2.0), B * 8, 55.0)
	await beats(8)
	# interior pan: amber + CRT (6)
	seg("t_interior")
	place(Vector2(3, 3), Vector2(0, -4), R.PHASE_CALM, 0.1)
	main.view.indoor_blend = 1.0
	sim.inside = "station"
	await cam(g3(Vector2(5.5, 3.5), 1.7), g3(Vector2(2.0, 2.8), 1.6), g3(Vector2(-6.6, -2), 1.0), g3(Vector2(0, -4.1), 1.2), B * 6, 62.0)
	main.view.film_cam_active = false
	await beats(6)
	# the radio, first person with the transceiver (6)
	seg("t_radio")
	main.hud.cinematic = false
	main.hud.hide_watch = true
	place(Vector2(0, 14), sim.world.buildings["iceshed"].center, R.PHASE_CALM, 0.7)
	sim.freq = 3.0
	await tune_to(float(sim._signal("iceshed").freq), B * 4.5)
	await beats(6)
	main.hud.cinematic = true
	main.hud.hide_watch = false
	# card (2)
	seg("t_card_listen")
	black.color.a = 1.0
	show_card("LISTEN.", "")
	await beats(2)
	hide_card()
	# storm wide over Mast 9 (6)
	seg("t_storm_mast")
	black.color.a = 0.0
	place(Vector2(95, 80), Vector2(124, 58), R.PHASE_STORM, 0.6)
	await cam(g3(Vector2(92, 86), 3.0), g3(Vector2(100, 78), 3.5), g3(Vector2(128, 54), 8.0), g3(Vector2(128, 54), 6.0), B * 6, 58.0)
	main.view.film_cam_active = false
	await beats(6)
	# card: blind (2)
	seg("t_card_blind")
	black.color.a = 1.0
	show_card("THEY ARE BLIND.", "")
	await beats(2)
	hide_card()
	# wraith in the fog, first person (4)
	seg("t_wraith_fog")
	black.color.a = 0.0
	place(Vector2(-40, 80), Vector2(-40, 60), R.PHASE_STORM, 0.7, 0.03)
	stalker(Vector2(-40, 63), false, "track")
	sim.heater_on = true
	await beats(4)
	sim.heater_on = false
	# card: deaf (2)
	seg("t_card_deaf")
	black.color.a = 1.0
	sim.stalkers.clear()
	show_card("THEY ARE DEAF.", "")
	await beats(2)
	hide_card()
	# relay dish in the storm (4)
	seg("t_dish")
	black.color.a = 0.0
	place(Vector2(-110, -88), Vector2(-132, -104), R.PHASE_STORM, 0.4)
	await cam(g3(Vector2(-108, -84), 2.0), g3(Vector2(-116, -90), 3.0), g3(Vector2(-132, -104), 4.0), g3(Vector2(-132, -104), 5.0), B * 4, 55.0)
	main.view.film_cam_active = false
	await beats(4)
	# card: heat (2)
	seg("t_card_heat")
	black.color.a = 1.0
	show_card("THEY HUNT HEAT.", "")
	await beats(2)
	hide_card()
	# flare against a wraith at night (6)
	seg("t_flare")
	black.color.a = 0.0
	place(Vector2(30, 70), Vector2(30, 50), R.PHASE_NIGHT, 0.4, 0.02)
	sim.flashlight = true
	stalker(Vector2(30, 54), true, "track")
	await wait(B * 1.5)
	press("fire_flare")
	await beats(6)
	sim.flashlight = false
	# station at night from outside, wraiths circling (6)
	seg("t_station_night")
	place(Vector2(10, 30), Vector2.ZERO, R.PHASE_NIGHT, 0.3)
	for a in [0.3, 1.4, 2.6]:
		stalker(Vector2.from_angle(a) * 16.0, true, "wander")
	await cam(g3(Vector2(16, 34), 4.0), g3(Vector2(10, 24), 3.0), g3(Vector2(0, 0), 1.5), g3(Vector2(0, 0), 2.0), B * 6, 60.0)
	main.view.film_cam_active = false
	await beats(6)
	# wraith at the window, from outside (4)
	seg("t_window")
	window_wraith()
	await cam(g3(Vector2(0.8, -14.0), 1.9), g3(Vector2(-1.0, -11.0), 1.75), g3(Vector2(-3.5, -5.2), 1.55), g3(Vector2(-3.5, -5.2), 1.65), B * 4, 50.0)
	main.view.film_cam_active = false
	# the weaver (6)
	seg("t_weaver")
	place(Vector2(-20, 70), Vector2(-20, 50), R.PHASE_NIGHT, 0.4)
	await wait(0.2)
	if not sim.weaver.is_empty() and sim.weaver.active:
		weaver_hold(0.1)
		sim.yaw = Sim.bearing_to(sim.pos, sim.weaver.pos) + 0.6
		weaver_ramp(0.1, 1.15, B * 4)
		await face(sim.weaver.pos, B * 3, 0.15)
	await beats(6)
	main.view.film_weaver_vis = -1.0
	# quick cuts, one beat each (4)
	seg("t_quick")
	sim.core = 32.6
	sim.hallucination = 0.6
	place(Vector2(60, 40), Vector2(70, 30), R.PHASE_NIGHT, 0.6)
	await beats(1)
	sim.core = 37.0
	sim.hallucination = 0.0
	var pod: Dictionary = sim.pods[0]
	place((pod.pos as Vector2) + Vector2(0, 7), pod.pos, R.PHASE_STORM, 0.3)
	await beats(2)
	place(Vector2(104, 80), Vector2(112, 68), R.PHASE_STORM, 0.8)
	await beats(3)
	place(Vector2(0.0, -2.4), Vector2(0, -4.1), R.PHASE_NIGHT, 0.5, -0.12)
	sim.transmitting = true
	await beats(4)
	sim.transmitting = false
	# title (4) and end card (8)
	seg("t_title")
	black.color.a = 1.0
	show_card("SUB-ZERO SIGNAL", "")
	await beats(4)
	seg("t_end")
	show_card("SUB-ZERO SIGNAL", "FIRST 3 DAYS  -  PC & MOBILE")
	await beats(6)
	hide_card()
	await beats(8)


# ======================================================================== stills (marketing screenshots)

func snap(name: String, settle: float = 1.2) -> void:
	await wait(settle)
	var img := get_viewport().get_texture().get_image()
	img.save_png(stills_dir.path_join(name + ".png"))
	print("still ", name, " ", img.get_size())


func _stills() -> void:
	DirAccess.make_dir_recursive_absolute(stills_dir)
	main._to_title()
	await snap("01_title_screen", 3.0)
	main.menus.hide_menus()
	start(1)
	main.hud.hints = false
	main.hud.cinematic = true
	# clean, cinematic frames (no HUD)
	place(Vector2(30, 40), Vector2.ZERO, R.PHASE_CALM, 0.3)
	main.view.film_cam_active = true
	main.view.film_fov = 55.0
	main.view.film_cam_pos = g3(Vector2(26, 38), 5.5)
	main.view.film_cam_look = g3(Vector2(0, 0), 2.2)
	sim.pos = Vector2(26, 38)
	await snap("02_kestrel_station_calm")
	place(Vector2(3, 3), Vector2(0, -4), R.PHASE_CALM, 0.1)
	sim.inside = "station"
	main.view.indoor_blend = 1.0
	main.view.film_cam_active = true
	main.view.film_fov = 62.0
	main.view.film_cam_pos = g3(Vector2(4.6, 3.6), 1.65)
	main.view.film_cam_look = g3(Vector2(-1.5, -4.1), 1.1)
	sim.pos = Vector2(4.6, 3.6)
	await snap("03_station_interior")
	place(Vector2(95, 80), Vector2(124, 58), R.PHASE_STORM, 0.6)
	main.view.film_cam_active = true
	main.view.film_fov = 58.0
	main.view.film_cam_pos = g3(Vector2(98, 80), 3.2)
	main.view.film_cam_look = g3(Vector2(128, 54), 7.0)
	sim.pos = Vector2(98, 80)
	await snap("04_storm_mast9_snowcat")
	place(Vector2(-112, -86), Vector2(-132, -104), R.PHASE_STORM, 0.4)
	main.view.film_cam_active = true
	main.view.film_cam_pos = g3(Vector2(-112, -86), 2.6)
	main.view.film_cam_look = g3(Vector2(-132, -104), 4.5)
	sim.pos = Vector2(-112, -86)
	await snap("05_relay_alpha_storm")
	place(Vector2(12, 28), Vector2.ZERO, R.PHASE_NIGHT, 0.3)
	for a in [0.4, 1.5, 2.5]:
		stalker(Vector2.from_angle(a) * 15.0, true, "wander")
	main.view.film_cam_active = true
	main.view.film_fov = 60.0
	main.view.film_cam_pos = g3(Vector2(12, 28), 3.5)
	main.view.film_cam_look = g3(Vector2(0, 0), 1.8)
	sim.pos = Vector2(12, 28)
	await snap("06_station_night_wraiths", 2.0)
	main.view.film_cam_active = false
	window_wraith()
	main.view.film_cam_active = true
	main.view.film_fov = 50.0
	main.view.film_cam_pos = g3(Vector2(-0.6, -11.8), 1.8)
	main.view.film_cam_look = g3(Vector2(-3.5, -5.2), 1.6)
	await snap("07_wraith_at_the_window", 1.2)
	main.view.film_cam_active = false
	place(Vector2(-40, 80), Vector2(-40, 60), R.PHASE_STORM, 0.7, 0.03)
	stalker(Vector2(-40, 66), false, "track")
	sim.heater_on = true
	await snap("08_frost_wraith_in_the_storm", 1.0)
	sim.heater_on = false
	place(Vector2(-20, 70), Vector2(-20, 50), R.PHASE_NIGHT, 0.4)
	await wait(0.3)
	if not sim.weaver.is_empty() and sim.weaver.active:
		weaver_hold(1.1)
		sim.yaw = Sim.bearing_to(sim.pos, sim.weaver.pos)
		sim.pitch = 0.15
	await snap("09_whiteout_weaver", 0.8)
	main.view.film_weaver_vis = -1.0
	# gameplay frames with the diegetic HUD
	main.hud.cinematic = false
	sim.battery = 100.0
	place(Vector2(0, 14), sim.world.buildings["iceshed"].center, R.PHASE_CALM, 0.7)
	sim.freq = float(sim._signal("iceshed").freq) - 0.04
	await tune_to(float(sim._signal("iceshed").freq), 1.0)
	await snap("10_radio_lock_calm", 2.2)
	place(Vector2(30, 70), Vector2(30, 50), R.PHASE_NIGHT, 0.4, 0.02)
	sim.flashlight = true
	stalker(Vector2(30, 56), true, "track")
	await wait(0.6)
	press("fire_flare")
	await snap("11_flare_blinds_a_wraith", 1.1)
	sim.flashlight = false
	place(Vector2(-5.2, -2.0), Vector2(-6.6, -2.0), R.PHASE_CALM, 0.5, -0.2)
	sim.inv.wire = 4
	sim.inv.coil = 2
	sim.inv.tube = 2
	await open_panel("workbench")
	await snap("12_workbench", 0.6)
	await close_panel()
	var shed: Vector2 = sim.world.buildings["iceshed"].center
	for fp in [Vector2(0, 14), Vector2(40, 30)]:
		sim.bearings.append({"sig": "iceshed", "from": fp, "ang": Sim.bearing_to(fp, shed), "name": "ICE CORE SHED - EMERG XMTR", "kind": "site"})
	await open_panel("map")
	await snap("13_field_map_triangulation", 0.6)
	await close_panel()
	sim.tapes = [0, 1, 2]
	sim.decoded = [0, 1]
	place(Vector2(0.0, -2.6), Vector2(0.0, -4.1), R.PHASE_NIGHT, 0.2, -0.1)
	await open_panel("console")
	await snap("14_mainframe_console", 0.6)
	await close_panel()
	main.touch_active = true
	main.touch.visible = true
	place(Vector2(10, 40), Vector2(-20, 10), R.PHASE_STORM, 0.8)
	await snap("15_mobile_touch_layout", 1.2)
