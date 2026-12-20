extends SceneTree

const Sim = preload("res://scripts/sim.gd")

func _init() -> void:
	var s = Sim.new(1)
	for id in s.world["ports"]:
		var p: Dictionary = s.world["ports"][id]
		print("PORT ", id, " island=", p["island"], " r=", p["r"], " berth=", p["berth"], " approach=", p["approach"], " tip=", p["tip"], " dir=", p["dir"], " perp=", p["perp"], " shallow_r=", p["shallow_r"])
	var i: int = 0
	for w in s.world["wrecks"]:
		print("WRECK ", i, " pos=", w["pos"], " reef_r=", w["reef_r"], " scrap=", w["scrap"], " crabs=", w["crabs"].size())
		i += 1
	for isl in s.world["islands"]:
		print("ISLAND ", isl["pos"], " r=", isl["r"], " kind=", isl["kind"])
	for st in s.world["stacks"]:
		print("STACK ", st["pos"], " r=", st["r"])
	for wp in s.world["whirlpools"]:
		print("WHIRL ", wp["pos"], " r=", wp["r"])
	print("FLOATS ", s.world["floats"].size())
	print("OFFERS ", s.offers.size())
	for o in s.offers:
		print(" offer ", o)
	quit()
