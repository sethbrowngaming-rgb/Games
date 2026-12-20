extends SceneTree
const Sim = preload("res://scripts/sim.gd")
const Bot = preload("res://scripts/bot.gd")

func _init() -> void:
	var sd: int = int(OS.get_environment("TRACE_SEED")) if OS.get_environment("TRACE_SEED") != "" else 1
	var sim = Sim.new(sd)
	sim.accept_offer(0)
	sim.accept_offer(0)
	sim.depart()
	sim.assist = false
	var bot = Bot.new()
	var dest: String = bot.dest_for(sim)
	var berth: Vector2 = sim.world["ports"][dest]["berth"]
	print("dest=%s berth=%s wind_dir=%.2f spd=%.1f squalls=%d" % [dest, str(berth), sim.wind_dir_now, sim.wind_spd_now, sim.squalls.size()])
	for i in range(30 * 240):
		var inp: Dictionary = bot.think(sim)
		sim.step(inp)
		if i % 150 == 0:
			print("t=%5.1f pos=(%6.1f,%6.1f) hdg=%5.2f steer=%5.2f spd=%4.2f ob=%5.1f boom=%5.1f opt=%4.1f eff=%.2f %s heel=%5.1f d=%5.1f ph=%d mode=%s" % [sim.t, sim.pos.x, sim.pos.y, sim.hdg, bot.steer_h, sim.speed, sim.off_bow, sim.boom, sim.opt, sim.eff, sim.sail_state, sim.heel, sim.pos.distance_to(berth), bot.phase, sim.mode])
		if sim.mode != "voyage":
			break
	print("end mode=%s t=%.1f" % [sim.mode, sim.t])
	quit()
