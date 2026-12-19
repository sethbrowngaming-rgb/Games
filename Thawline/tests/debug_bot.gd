extends SceneTree
## godot --headless --path . --script res://tests/debug_bot.gd -- 7
const SimC = preload("res://scripts/sim.gd")
const Bot = preload("res://tests/bot.gd")


func _init() -> void:
	var ua := OS.get_cmdline_user_args()
	var sd := 7
	if ua.size() > 0:
		sd = int(ua[0])
	var s := SimC.new()
	s.setup(sd, false)
	var m := {}
	var n := 0
	while not s.finished and n < 60 * 900:
		s.step(1.0 / 60.0, Bot.think(s, m))
		s.events.clear()
		n += 1
		if n % 600 == 0:
			print("t=%3d pos=(%4d,%4d) body=%3d fuel=%3d heat=%3d res=%3d carry=%d cores=%d storm=%.1f warm=%s echoes=%d stam=%d" % [int(s.t), int(s.pos.x), int(s.pos.z), int(s.body), int(s.fuel), int(s.furnace), int(s.res), s.carry, s.stats["cores"], s.storm, str(m.get("warm", false)), s.echoes.size(), int(s.stamina)])
	print("END ", s.result, " t=", int(s.t))
	quit()
