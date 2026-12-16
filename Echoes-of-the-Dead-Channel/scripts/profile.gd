class_name Profile
extends RefCounted
## Permanent progress: saved to user://, and exportable as a short code so a
## PC save can continue on a phone (the concept's cross-progression).

var path := "user://echoes_save.json"
var copper := 4
var tubes := 0
var decoys := 2
var flares := 1
var packs := 0
var upg := {"sweep": 0, "cell": 0, "decoy": 0, "boots": 0}
var done := {"1": false, "2": false, "3": false}
var logs: Array = []

func reset() -> void:
	copper = 4; tubes = 0; decoys = 2; flares = 1; packs = 0
	upg = {"sweep": 0, "cell": 0, "decoy": 0, "boots": 0}
	done = {"1": false, "2": false, "3": false}
	logs = []

func decoy_cap() -> int:
	return Rules.BASE_DECOY_CAP + int(upg.decoy)

func unlocked(sector: int) -> bool:
	match sector:
		1: return true
		2: return done["1"]
		3: return done["1"] and done["2"]
	return false

func loadout() -> Dictionary:
	return {"decoys": decoys, "flares": flares, "packs": packs, "upg": upg.duplicate()}

func craft(kind: String) -> bool:
	var cost: int = Rules.RECIPES[kind]
	if copper < cost:
		return false
	if kind == "decoy":
		if decoys >= decoy_cap(): return false
		decoys += 1
	else:
		if flares >= Rules.FLARE_CAP: return false
		flares += 1
	copper -= cost
	return true

func buy_upgrade(key: String) -> bool:
	var lv := int(upg[key])
	var costs: Array = Rules.UPGRADES[key].costs
	if lv >= costs.size() or tubes < int(costs[lv]):
		return false
	tubes -= int(costs[lv])
	upg[key] = lv + 1
	return true

func buy_pack() -> bool:
	if tubes < Rules.PACK_COST or packs >= 3:
		return false
	tubes -= Rules.PACK_COST
	packs += 1
	return true

## Fold a finished run back into the profile. Dying loses what you were carrying.
func finish_run(sim: Sim) -> Dictionary:
	decoys = sim.decoys
	flares = sim.flares
	packs = sim.packs
	var gained := {"copper": 0, "tubes": 0, "logs": []}
	if sim.outcome == "extracted" or sim.outcome == "won":
		gained.copper = int(sim.carried.copper)
		gained.tubes = int(sim.carried.tapes) * Rules.TUBES_PER_TAPE
		copper += gained.copper
		tubes += gained.tubes
		for id in sim.carried.logs:
			if not logs.has(int(id)):
				logs.append(int(id))
				gained.logs.append(int(id))
		logs.sort()
		var key := str(int(sim.lvl.id))
		if (not sim.transmitter.is_empty() and sim.transmitter.done) or sim.outcome == "won":
			done[key] = true
	return gained

func to_dict() -> Dictionary:
	return {"v": 1, "copper": copper, "tubes": tubes, "decoys": decoys, "flares": flares, "packs": packs,
		"upg": upg.duplicate(), "done": done.duplicate(), "logs": logs.duplicate()}

func from_dict(d) -> bool:
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != 1:
		return false
	for k in ["copper", "tubes", "decoys", "flares", "packs"]:
		if not (typeof(d.get(k)) in [TYPE_INT, TYPE_FLOAT]) or float(d[k]) < 0 or float(d[k]) > 9999:
			return false
	if typeof(d.get("upg")) != TYPE_DICTIONARY or typeof(d.get("done")) != TYPE_DICTIONARY or typeof(d.get("logs")) != TYPE_ARRAY:
		return false
	var u := {}
	for k in upg:
		var lv = d.upg.get(k, 0)
		if not (typeof(lv) in [TYPE_INT, TYPE_FLOAT]) or int(lv) < 0 or int(lv) > 2:
			return false
		u[k] = int(lv)
	var l: Array = []
	for id in d.logs:
		if not (typeof(id) in [TYPE_INT, TYPE_FLOAT]) or not Rules.LOGS.has(int(id)):
			return false
		if not l.has(int(id)):
			l.append(int(id))
	copper = int(d.copper); tubes = int(d.tubes); decoys = int(d.decoys); flares = int(d.flares); packs = int(d.packs)
	upg = u
	for k in done:
		done[k] = bool(d.done.get(k, false))
	logs = l
	return true

func save() -> bool:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func load_file() -> bool:
	if not FileAccess.file_exists(path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return false
	return from_dict(json.data)

func export_code() -> String:
	var body := Marshalls.utf8_to_base64(JSON.stringify(to_dict()))
	return "KDCH-" + body.sha256_text().substr(0, 6) + "-" + body

func import_code(code: String) -> bool:
	code = code.strip_edges()
	if not code.begins_with("KDCH-") or code.length() < 13 or code.length() > 4000:
		return false
	var body := code.substr(12)
	if body.sha256_text().substr(0, 6) != code.substr(5, 6):
		return false
	var json := JSON.new()
	if json.parse(Marshalls.base64_to_utf8(body)) != OK:
		return false
	return from_dict(json.data)
