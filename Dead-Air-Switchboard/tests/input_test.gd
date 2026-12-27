extends SceneTree
## Real mouse events through the real scene: menu, pick up, drag, tap, lever, pause, shop, retry, continue.
## godot --path . --resolution 960x540 --script res://tests/input_test.gd
var main
var bad := 0

func ok(c: bool, what: String) -> void:
	print("  ", "ok   " if c else "FAIL ", what)
	if not c: bad += 1

func mouse(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	root.push_input(e, true)

func move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e, true)

func click(p: Vector2) -> void:
	move(p)
	mouse(p, true)
	await wait(2)
	mouse(p, false)
	await wait(2)

func wait(n: int) -> void:
	for i in n:
		await process_frame

func button(text: String) -> void:
	for b in main.hud.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			await click(b.get_global_rect().get_center())
			return
	ok(false, "button on screen: " + text)

func at(n: String) -> Vector2:
	return main.view.pick_center(n)

func ring(id: String, line: int) -> void:
	main.sim.lines[line] = {"call": main.sim.world.by_id[id], "state": "ring", "age": 0.0, "ring": 0.0, "heard": true,
		"asked": false, "jack": -1, "seat": 0.0, "left": 0.0, "freeze": 0.0}

func _init() -> void:
	var save := ProjectSettings.globalize_path("user://dead_air_save.json")
	var keep := FileAccess.get_file_as_string(save) if FileAccess.file_exists(save) else ""
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(5)
	await button("HOW TO PLAY")
	ok(main.hud.screen_name == "help", "help opens")
	await button("GOT IT")
	await button("START THE SHIFT")
	ok(main.sim.phase == "night", "the shift starts")
	main.sim.todo = [{"t": 9999.0, "type": "call", "id": "gus"}]
	main.sim.bev_queue.clear()
	main.view.snap("desk")
	await wait(3)
	ring("dale", 1)
	await click(at("line1"))
	ok(main.sim.active == 1, "click picks up a line")
	var a := at("line1")
	move(a)
	mouse(a, true)
	for k in 12:
		move(a.lerp(at("jack0"), (k + 1) / 12.0))
		await wait(1)
	ok(main.view.drag_line == 1, "the plug follows the pointer")
	mouse(at("jack0"), false)
	await create_timer(1.0).timeout
	ok(main.sim.stats.saved == 1, "drag to a jack patches the call")
	main.sim._clear_board()
	ring("june", 2)
	await click(at("line2"))
	await click(at("jack1"))
	await create_timer(1.0).timeout
	ok(main.sim.stats.saved == 2, "tap line, tap jack also patches")
	main.sim._clear_board()
	ring("cole", 0)
	await click(at("line0"))
	await click(at("again"))
	ok(main.sim.speech.clip == "cole_open", "say again works by mouse")
	await click(at("rec"))
	ok(main.sim.tape.state == "rec", "record works by mouse")
	await click(at("lever"))
	ok(main.sim.stats.clean == 1, "the lever cuts the line")
	var d: bool = main.sim.dish
	await click(at("dish"))
	ok(main.sim.dish != d, "dish switch")
	await click(at("ledger"))
	ok(main.view.view == "ledger", "ledger zooms in")
	await button("BACK TO DESK")
	ok(main.view.view == "desk", "back to the desk")
	await button("<")
	main.view.snap("left")
	await wait(3)
	await click(at("br_lights"))
	ok(not main.sim.breaker.lights, "breakers flip by mouse")
	await button("BACK TO DESK")
	await button("II")
	var t0: float = main.sim.t
	await wait(10)
	ok(main.paused and main.sim.t == t0, "pause stops the clock")
	await button("BACK TO THE BOARD")
	ok(not main.paused, "resume")
	main.sim._dawn()
	await wait(4)
	ok(main.hud.screen_name == "dawn", "pay slip opens at dawn")
	var m: int = main.sim.money
	await button("Spare fuse")
	ok(main.sim.money == m - 10, "the store takes your money")
	await button("START NIGHT 2")
	ok(main.sim.night == 2 and main.sim.phase == "night", "night two starts")
	main.sim._over("frozen")
	await wait(4)
	await button("TRY THE NIGHT AGAIN")
	ok(main.sim.night == 2 and main.sim.phase == "night" and main.sim.money == m - 10, "retry keeps what you bought")
	await button("II")
	await button("LEAVE THE SHIFT")
	await button("CONTINUE")
	ok(main.sim.night == 2 and main.sim.phase == "night" and main.sim.status_of("dale").begins_with("HOME"), "continue restores the save")
	main.sim._dawn()
	await wait(4)
	await button("SIGN OFF")
	ok(main.hud.screen_name == "over" and main.sim.phase == "end", "the demo ends properly")
	await button("MAIN MENU")
	ok(main.hud.screen_name == "title", "back at the title")
	if keep != "":
		FileAccess.open(save, FileAccess.WRITE).store_string(keep)
	elif FileAccess.file_exists(save):
		DirAccess.remove_absolute(save)
	print("INPUT TEST failures: ", bad)
	quit(1 if bad else 0)
