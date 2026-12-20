extends RefCounted
## Save data and the barge economy. No scene nodes in here, so it can be unit-tested.

const R = preload("res://scripts/rules.gd")
const SAVE_PATH := "user://echo_bell_save.json"


static func fresh() -> Dictionary:
	return {
		"credits": R.START_CREDITS, "lease_paid": 0, "upgrades": {}, "hull": 100.0,
		"decoys": R.START_DECOYS, "foam": R.START_FOAM, "dives": 0, "logs": [], "ti": 0,
		"done": {}, "best": {}, "sound": true,
	}


static func load_or_new() -> Dictionary:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				var d: Dictionary = fresh()
				for k in parsed.keys():
					d[k] = parsed[k]
				return d
	return fresh()


static func save(p: Dictionary) -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(p))


static func hull_tier(p: Dictionary) -> int:
	var up: Dictionary = p["upgrades"]
	if up.get("hull2", false):
		return 2
	if up.get("hull1", false):
		return 1
	return 0


static func contract_open(p: Dictionary, c: Dictionary) -> bool:
	return hull_tier(p) >= int(c["need_hull"])


static func repair_cost(p: Dictionary) -> int:
	return int(ceil((100.0 - float(p["hull"])) * float(R.REPAIR_PRICE)))


## Returns "" on success, otherwise the reason it failed.
static func buy_upgrade(p: Dictionary, id: String, full_game: bool = false) -> String:
	var u: Dictionary = R.UPGRADES[id]
	var up: Dictionary = p["upgrades"]
	if up.get(id, false):
		return "Already installed."
	if bool(u["full"]) and not full_game:
		return "Part of the full game."
	if int(p["credits"]) < int(u["cost"]):
		return "Not enough credits."
	if int(p["ti"]) < int(u["ti"]):
		return "Needs refined titanium."
	p["credits"] = int(p["credits"]) - int(u["cost"])
	p["ti"] = int(p["ti"]) - int(u["ti"])
	up[id] = true
	if id == "drone":
		p["hull"] = 100.0
	return ""


static func buy_supply(p: Dictionary, what: String) -> String:
	match what:
		"decoy":
			if int(p["decoys"]) >= R.MAX_DECOYS:
				return "Decoy rack is full."
			if int(p["credits"]) < R.DECOY_PRICE:
				return "Not enough credits."
			p["credits"] = int(p["credits"]) - R.DECOY_PRICE
			p["decoys"] = int(p["decoys"]) + 1
		"foam":
			if int(p["foam"]) >= R.MAX_FOAM:
				return "Foam rack is full."
			if int(p["credits"]) < R.FOAM_PRICE:
				return "Not enough credits."
			p["credits"] = int(p["credits"]) - R.FOAM_PRICE
			p["foam"] = int(p["foam"]) + 1
		"repair":
			var cost := repair_cost(p)
			if cost <= 0:
				return "Hull is already sound."
			if int(p["credits"]) < cost:
				return "Not enough credits."
			p["credits"] = int(p["credits"]) - cost
			p["hull"] = 100.0
	return ""


static func pay_lease(p: Dictionary, amount: int) -> String:
	var left := R.LEASE_TOTAL - int(p["lease_paid"])
	var a := mini(amount, left)
	if a <= 0:
		return "The barge is already yours."
	if int(p["credits"]) < a:
		return "Not enough credits."
	p["credits"] = int(p["credits"]) - a
	p["lease_paid"] = int(p["lease_paid"]) + a
	return ""


## Fold a finished dive into the profile. Returns the log text unlocked (or "").
static func apply_dive(p: Dictionary, sim_summary: Dictionary, sup_decoys: int, sup_foam: int) -> Dictionary:
	var out := {"log": null}
	p["dives"] = int(p["dives"]) + 1
	p["credits"] = maxi(0, int(p["credits"]) + int(sim_summary["total"]))
	p["hull"] = clampf(float(sim_summary["hull"]), 0.0, 100.0)
	if sim_summary["result"] == "lost":
		p["hull"] = 40.0
	if (p["upgrades"] as Dictionary).get("drone", false):
		p["hull"] = 100.0
	p["decoys"] = sup_decoys
	p["foam"] = sup_foam
	p["ti"] = int(p["ti"]) + int(sim_summary["ti"])
	var cid: String = sim_summary["contract"]
	if sim_summary["done"]:
		(p["done"] as Dictionary)[cid] = true
	var logs: Array = p["logs"]
	for i in range(int(sim_summary["logs"])):
		var n := logs.size() + 1
		if n <= R.LOGS.size():
			logs.append(n)
			out["log"] = R.LOGS[n - 1]
	# keep the player from soft-locking with no money for supplies
	if int(p["credits"]) < 100:
		p["credits"] = 100
	return out
