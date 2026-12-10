extends RefCounted
## Dawn snapshots (JSON) and settings (ConfigFile). Saves are written to a temp file and swapped in, and
## every snapshot is fully validated by Sim.validate_save before any live state changes.

const Sim = preload("res://scripts/sim.gd")
const SAVE_PATH := "user://subzero_save.json"
const SETTINGS_PATH := "user://subzero_settings.cfg"
const DEFAULT_SETTINGS := {
	"mode": "guided", "day_length": "standard", "mouse_sens": 1.0, "invert_y": false, "volume": 0.8,
	"touch": "auto", "frost_fx": 1.0, "fine_tune": false,
}


static func save_game(sim: Sim, path: String = SAVE_PATH) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(sim.to_save(), "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


static func read_save(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {}
	return parsed


static func has_valid_save(path: String = SAVE_PATH) -> bool:
	var d := read_save(path)
	return not d.is_empty() and Sim.validate_save(d) == ""


static func delete_save(path: String = SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func load_settings(path: String = SETTINGS_PATH) -> Dictionary:
	var out := DEFAULT_SETTINGS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return out
	for k in DEFAULT_SETTINGS:
		var v = cfg.get_value("settings", k, DEFAULT_SETTINGS[k])
		if typeof(v) == typeof(DEFAULT_SETTINGS[k]) or (v is float and DEFAULT_SETTINGS[k] is float):
			out[k] = v
	if not (out.mode in ["guided", "expert"]):
		out.mode = "guided"
	if not (out.day_length in ["standard", "short"]):
		out.day_length = "standard"
	if not (out.touch in ["auto", "on", "off"]):
		out.touch = "auto"
	out.mouse_sens = clampf(float(out.mouse_sens), 0.2, 3.0)
	out.volume = clampf(float(out.volume), 0.0, 1.0)
	out.frost_fx = clampf(float(out.frost_fx), 0.0, 1.0)
	return out


static func save_settings(s: Dictionary, path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	for k in DEFAULT_SETTINGS:
		cfg.set_value("settings", k, s.get(k, DEFAULT_SETTINGS[k]))
	cfg.save(path)
