class_name SaveSystem
extends RefCounted
## JSON save/load with full validation before anything touches live game state.
## Pattern follows the walker-loading-serialization reference: decode into a clean dictionary first,
## and only apply it when the whole document is valid.

const SAVE_PATH := "user://tidebound_save.json"
const VERSION := 1
const ITEMS := ["scrap", "ore", "tablet", "lens"]
const TIER_KEYS := ["hull", "legs", "sonar", "winch"]


static func _num(v: Variant, lo: float, hi: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi


static func _int_in(v: Variant, lo: int, hi: int) -> bool:
	return _num(v, float(lo), float(hi)) and float(v) == floorf(float(v))


static func _str_array(v: Variant, max_len: int = 512) -> Variant:
	if not v is Array or (v as Array).size() > max_len:
		return null
	var out: Array = []
	for x in v:
		if not x is String:
			return null
		out.append(x)
	return out


## Returns a sanitised dictionary, or {} if anything is wrong.
static func validate(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var d: Dictionary = data
	if not _int_in(d.get("version"), 1, VERSION):
		return {}
	var out := {"version": VERSION}
	for key in ["cycle_len"]:
		if not _num(d.get(key), 60.0, 3600.0):
			return {}
		out[key] = float(d[key])
	if not _num(d.get("t"), 0.0, float(out.cycle_len) + 0.001):
		return {}
	out["t"] = float(d.t)
	var ints := {"cycle_no": [1, 100000], "mode": [0, 2], "stash_scrap": [0, 100000], "shards": [0, 100000],
		"tablets_found": [0, 1000], "tablets_decoded": [0, 1000], "lens_delivered": [0, 7],
		"buoy_stock": [0, 6], "freq_idx": [0, 2], "vault_cracks": [0, 1000], "ping_count": [0, 1000000],
		"rescues": [0, 100000]}
	for k in ints.keys():
		var rng: Array = ints[k]
		if not _int_in(d.get(k), int(rng[0]), int(rng[1])):
			return {}
		out[k] = int(d[k])
	var floats := {"hull": [1.0, 100.0], "battery": [0.0, 100.0], "oxygen": [0.0, 100.0], "walk_time": [0.0, 1.0e7]}
	for k in floats.keys():
		var rng2: Array = floats[k]
		if not _num(d.get(k), float(rng2[0]), float(rng2[1])):
			return {}
		out[k] = float(d[k])
	for k in ["assist", "won", "relay_restored"]:
		if not d.get(k) is bool:
			return {}
		out[k] = bool(d[k])
	if not d.get("demand") in ["ore", "tablet"]:
		return {}
	out["demand"] = String(d.demand)
	var p: Variant = d.get("pos")
	if not p is Array or (p as Array).size() != 2:
		return {}
	if not _num(p[0], 0.0, Rules.WORLD_W) or not _num(p[1], 0.0, Rules.WORLD_H):
		return {}
	out["pos"] = [float(p[0]), float(p[1])]
	var cg: Variant = d.get("cargo")
	if not cg is Dictionary:
		return {}
	var cargo := {}
	for it in ITEMS:
		if not _int_in((cg as Dictionary).get(it), 0, 1000):
			return {}
		cargo[it] = int(cg[it])
	out["cargo"] = cargo
	var tr: Variant = d.get("tiers")
	if not tr is Dictionary:
		return {}
	var tiers := {}
	for k in TIER_KEYS:
		if not _int_in((tr as Dictionary).get(k), 1, Rules.MAX_TIER):
			return {}
		tiers[k] = int(tr[k])
	out["tiers"] = tiers
	for k in ["done_ids", "seen_ids", "holes", "silt_seen"]:
		var arr: Variant = _str_array(d.get(k))
		if arr == null:
			return {}
		out[k] = arr
	var ch: Variant = d.get("chart")
	if not ch is String or (ch as String).length() > 20000:
		return {}
	var raw := Marshalls.base64_to_raw(ch)
	if raw.size() != Sim.CHART_COLS * Sim.CHART_ROWS:
		return {}
	out["chart"] = ch
	return out


static func encode(sim: Sim) -> String:
	return JSON.stringify(sim.to_dict())


## Parse text into a validated dictionary ({} when invalid).
static func decode(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	return validate(json.data)


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func save_to_disk(sim: Sim, path: String = SAVE_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Cannot open save for writing: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(encode(sim))
	return true


## Loads into `sim` only if the file is fully valid. Returns true on success.
static func load_from_disk(sim: Sim, path: String = SAVE_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var d := decode(f.get_as_text())
	if d.is_empty():
		push_warning("Save file is invalid; ignoring it.")
		return false
	sim.apply_dict(d)
	return true
