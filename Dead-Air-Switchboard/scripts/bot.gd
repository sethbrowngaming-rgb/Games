extends RefCounted
## Plays the sim. "careful" judges callers only by the tells a player can see; "careless" patches everyone; "idle" does nothing.

var sim
var style := "careful"
var wait := 0.0

func _init(s, st := "careful") -> void:
	sim = s
	style = st

func tick(dt: float) -> void:
	if style == "idle" or sim.phase != "night":
		return
	wait -= dt
	if wait > 0.0:
		return
	wait = 0.6
	if style == "careful":
		if sim.crawler > 0.0 and sim.crawler < 16.0:
			sim.flip("heater")
			wait = 1.5
			return
		for w in ["main", "heater"]:
			if not sim.breaker[w] or sim.blown[w]:
				sim.flip(w)
				wait = 1.5
				return
		for j in 5:
			if sim.frozen[j] > 0.0:
				sim.chip(j)
				wait = 0.25
				return
		var want_dish: bool = sim.active >= 0
		if sim.dish != want_dish:
			sim.toggle_dish()
			return
		if sim.presence > 70.0 or sim.cold > 60.0:
			sim.use_flare()
	if sim.active < 0:
		var best := -1
		for i in 4:
			if sim.lines[i] != null and sim.lines[i].state in ["ring", "open"] and (best < 0 or sim.lines[i].age > sim.lines[best].age):
				best = i
		if best >= 0:
			sim.answer(best)
			wait = 1.2
		return
	var l = sim.lines[sim.active]
	if l == null or l.state != "open" or sim.speaking():
		return
	var c: Dictionary = l.call
	if style == "careless":
		sim.patch(sim.active, sim.world.claimed_tower(c))
		return
	if not c.has("open"):
		sim.cut()
		return
	if not l.asked:
		sim.say_again()
		return
	# Two independent tells are enough; a single one can be an iron hill or a quiet car.
	if (c.tells as Array).size() >= 2:
		sim.cut()
	else:
		sim.patch(sim.active, sim.world.claimed_tower(c))

func shop() -> void:
	while sim.fuel < 70.0 and sim.buy("diesel"):
		pass
	for id in ["insulation", "gloves", "thermo", "tape", "fuse"]:
		sim.buy(id)
