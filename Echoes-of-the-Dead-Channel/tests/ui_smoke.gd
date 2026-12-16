extends Node
## Drives the real UI: menus, keyboard, pause, touch, results.
## Run:  godot --path . --fixed-fps 30 res://tests/ui_smoke.tscn
var m
var fails := 0
func ok(c: bool, what: String) -> void:
	print("  ", "ok   " if c else "FAIL ", what)
	if not c: fails += 1
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
func tap(code: int) -> void:
	key(code, true)
	await frames(4)
	key(code, false)
	await frames(4)
func touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i; e.position = at; e.pressed = down
	get_viewport().push_input(e, true)
func drag(i: int, at: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i; e.position = at; e.relative = rel
	get_viewport().push_input(e, true)
func button(text: String) -> Button:
	var stack: Array = [m.menus]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and not n.is_queued_for_deletion() and n.text.contains(text):
			return n
		if not n.is_queued_for_deletion():
			stack.append_array(n.get_children())
	return null
func click(text: String) -> void:
	var b := button(text)
	ok(b != null and not b.disabled, "button '%s' exists" % text)
	if b: b.pressed.emit()
	await frames(6)
func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	m.profile.path = "user://echoes_smoke.json"
	m.profile.reset()
	m.audio.enabled = false
	await frames(6)
	ok(m.state == "title", "starts on the title screen")
	await click("HOW TO PLAY")
	await click("BACK")
	await click("ENTER THE STATION")
	ok(m.state == "booth" and m.booth_view != null, "title leads to the Safe Booth")
	for t in ["WORKBENCH", "RIG", "REELS", "TRANSFER", "SECTORS"]:
		await click(t)
	await click("WORKBENCH")
	m.profile.copper = 9
	await click("Magnetic tape decoy")
	ok(m.profile.decoys == 3 and m.profile.copper == 7, "crafting a decoy from the menu")
	await click("SECTORS")
	await click("SECTOR 1")
	ok(m.state == "play" and m.sim != null and m.view != null and m.booth_view == null, "sector 1 starts")
	for s in m.sim.statics:
		s.state = "stunned"; s.timer = 9999.0
	var p0: Vector2 = m.sim.pos
	m.yaw = -PI / 2
	key(KEY_W, true)
	await frames(40)
	key(KEY_W, false)
	ok(m.sim.pos.distance_to(p0) > 0.8, "W walks")
	var d0: float = m.sim.dial
	key(KEY_C, true)
	await frames(30)
	key(KEY_C, false)
	ok(m.sim.dial > d0 + 1.0, "C tunes up")
	await tap(KEY_SPACE)
	ok(m.sim.muted, "Space de-tunes")
	await tap(KEY_SPACE)
	ok(not m.sim.muted, "Space re-tunes")
	await tap(KEY_F)
	ok(m.sim.flashlight, "F turns on the flashlight")
	await tap(KEY_G)
	ok(m.sim.decoys == 2 and m.sim.live_decoys.size() == 1, "G throws a decoy")
	await tap(KEY_Q)
	ok(m.sim.flares == 0, "Q fires the EMP flare")
	await tap(KEY_ESCAPE)
	ok(m.state == "pause", "Esc pauses")
	var tp: float = m.sim.t
	await frames(20)
	ok(is_equal_approx(m.sim.t, tp), "the sim is frozen while paused")
	await click("RESUME")
	ok(m.state == "play", "resume returns to play")
	# touch
	touch(0, Vector2(1000, 120), true)
	await frames(3)
	touch(0, Vector2(1000, 120), false)
	await frames(6)
	ok(m.hud.touch and m.touch.visible, "a touch switches on the touch layout")
	p0 = m.sim.pos
	touch(1, Vector2(150, m.touch.size.y - 150), true)
	drag(1, Vector2(150, m.touch.size.y - 260), Vector2(0, -110))
	await frames(40)
	touch(1, Vector2(150, m.touch.size.y - 260), false)
	ok(m.sim.pos.distance_to(p0) > 0.5, "touch stick walks")
	d0 = m.sim.dial
	var c: Vector2 = m.touch.dial_center()
	touch(2, c + Vector2(100, 0), true)
	for i in range(1, 9):
		drag(2, c + Vector2.from_angle(-i * 0.2) * 100, Vector2.ZERO)
		await frames(2)
	touch(2, c + Vector2(100, 0), false)
	await frames(6)
	ok(m.sim.dial < d0 - 1.0, "spinning the touch dial tunes")
	for b in m.touch.buttons():
		if b.id == "detune":
			touch(3, b.at, true)
			await frames(5)
			touch(3, b.at, false)
	await frames(5)
	ok(m.sim.muted, "touch de-tune button works")
	# a full extraction through the real loop
	m.sim.muted = false
	m.sim.carried.copper = 5
	m.sim.carried.tapes = 1
	m.sim.transmitter.done = true
	m.sim.outcome = "extracted"
	await frames(120)
	ok(m.state == "result", "extracting shows the result screen")
	ok(m.profile.copper == 12 and m.profile.tubes == 2 and m.profile.unlocked(2), "the haul is banked and sector 2 unlocks")
	await click("BACK TO THE SAFE BOOTH")
	await click("SECTOR 2")
	ok(m.state == "play" and int(m.sim.lvl.id) == 2, "sector 2 starts")
	m.sim.hp = 1
	m.sim.invuln = 0.0
	m.sim.damage("test")
	await frames(140)
	ok(m.state == "result" and m.sim.outcome == "dead", "running out of health ends the run")
	await click("BACK TO THE SAFE BOOTH")
	m.profile.done["2"] = true
	m.menus.booth()
	await frames(4)
	await click("SECTOR 3")
	ok(m.state == "play" and int(m.sim.lvl.id) == 3, "sector 3 starts")
	m._pause()
	await frames(4)
	await click("ABANDON")
	ok(m.state == "result", "abandoning ends the run")
	DirAccess.remove_absolute("user://echoes_smoke.json")
	print("UI smoke: %d failures" % fails)
	get_tree().quit()
