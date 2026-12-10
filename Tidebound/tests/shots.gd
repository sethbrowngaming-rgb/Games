extends SceneTree
## Screenshot harness (needs a real renderer: xvfb-run -a godot --rendering-driver opengl3 --script res://tests/shots.gd)

const OUT := "user://shots/"
var main: Node


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size = Vector2i(1280, 720)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _grab(name: String) -> void:
	await _frames(4)
	var img := root.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name, " ", img.get_size())


func _set_time(p: int, frac: float) -> void:
	var s: Sim = main.sim
	s.t = Rules.phase_start(s.cycle_len, p) + Rules.phase_len(s.cycle_len, p) * frac


func _run() -> void:
	await _frames(60)
	await _grab("01_title")
	main.settings.touch_mode = 2
	main.start_new_game()
	var s: Sim = main.sim
	await _frames(50)
	await _grab("02_high_start")

	# a few pings for the chart, then ebb
	s.ping_cd = 0.0
	s._do_ping()
	await _frames(25)
	await _grab("03_ping_ring")
	for i in range(6):
		s.pos = WorldGen.START_POS + Vector2(float(i) * 150.0, float(i) * 70.0)
		s.ping_cd = 0.0
		s.freq_idx = i % 3
		s._do_ping()
		await _frames(2)
	_set_time(Rules.Phase.EBB, 0.6)
	s.pos = WorldGen.START_POS + Vector2(220.0, 90.0)
	await _frames(40)
	await _grab("04_ebb")

	# slack at the lens vault, walking
	var lens: Spot = s.spot("lens_1")
	_set_time(Rules.Phase.SLACK, 0.5)
	s.pos = lens.pos + Vector2(-90.0, 30.0)
	s.mode = Rules.Mode.WALKER
	s.ping_cd = 0.0
	s.freq_idx = 2
	s._do_ping()
	await _frames(50)
	await _grab("05_slack_lens")

	# vault lock overlay
	s.pos = lens.pos + Vector2(-20.0, 10.0)
	s.chart.fill(255)
	await _frames(10)
	s._interact(lens)
	await _frames(20)
	await _grab("06_lock")
	s.lock.clear()

	# flood wave
	var ft := Rules.flood_timing(s.cycle_len)
	_set_time(Rules.Phase.FLOOD, (float(ft.warn) + float(ft.sweep) * 0.45) / float(ft.len))
	s.pos = Vector2(1200.0, 850.0)
	s.mode = Rules.Mode.SKIFF
	await _frames(45)
	await _grab("07_flood_wave")
	_set_time(Rules.Phase.FLOOD, 0.1)
	await _frames(40)
	await _grab("08_flood_siren")

	# big chart
	main.hud.big_map = true
	await _frames(10)
	await _grab("09_big_map")
	main.hud.big_map = false

	# harbor
	_set_time(Rules.Phase.HIGH, 0.2)
	s.pos = WorldGen.PIER_POS + Vector2(30.0, 40.0)
	s.cargo.ore = 3
	s.cargo.tablet = 2
	s.cargo.scrap = 6
	s.stash_scrap = 20
	s.shards = 3
	s.hull = 62.0
	await _frames(20)
	main._open_harbor("Welcome to the pier.")
	await _frames(10)
	await _grab("10_harbor")
	main._on_menu_action("undock")
	await _frames(10)

	# touch UI
	main.settings.touch_mode = 1
	main._apply_settings()
	await _frames(10)
	await _grab("11_touch_ui")
	main.settings.touch_mode = 2
	main._apply_settings()

	# pause / settings / how to
	main._open_pause()
	await _frames(10)
	await _grab("12_pause")
	main.menus.show_howto()
	await _frames(10)
	await _grab("13_howto")
	main.menus.show_settings()
	await _frames(10)
	await _grab("14_settings")
	main.menus.show_win()
	await _frames(10)
	await _grab("15_win")
	quit()
