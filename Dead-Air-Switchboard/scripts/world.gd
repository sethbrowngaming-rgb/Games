extends RefCounted
## The night's facts: who is out there, where the storm is, and who calls when. Loaded from data/, shuffled by seed.

const Rules = preload("res://scripts/rules.gd")

var data: Dictionary = {}
var voices: Dictionary = {}
var by_id: Dictionary = {}

func _init() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/calls.json"))
	voices = JSON.parse_string(FileAccess.get_file_as_string("res://data/voices.json"))
	for c in data.calls:
		by_id[c.id] = c
	by_id["drift"] = {"id": "drift", "kind": "drift", "ledger": "", "marker": "", "bpm": 0, "tells": ["pulse", "compass"], "wind": 0.0}
	by_id["choir"] = {"id": "choir", "kind": "choir", "ledger": "", "marker": "", "bpm": 0, "tells": ["pulse", "compass"], "wind": 0.6}

func clip_len(clip: String) -> float:
	return float(voices[clip].len) if voices.has(clip) else 0.0

func clip_text(clip: String) -> String:
	return String(voices[clip].text) if voices.has(clip) else ""

func clip_level(clip: String, at: float) -> float:
	if not voices.has(clip):
		return 0.0
	var env: Array = voices[clip].env
	var i := int(at * 30.0)
	return float(env[i]) if i >= 0 and i < env.size() else 0.0

func sector_of(marker: String) -> String:
	return String(data.markers.get(marker, ""))

## The jack a call really belongs to, or -1 when no tower should ever get it.
func tower_of(call: Dictionary) -> int:
	if call.kind != "real":
		return -1
	return int(data.regions[sector_of(call.marker)])

## The jack a call is asking for (what a careless operator would do).
func claimed_tower(call: Dictionary) -> int:
	if call.marker == "station":
		return 4
	var s := sector_of(call.marker)
	return int(data.regions[s]) if s != "" else 0

func storm_at(night: int, marker: String) -> bool:
	return (data.storm[str(night)] as Array).has(sector_of(marker))

## Wind you should hear on this line: 0 calm .. 1 storm.
func wind_of(call: Dictionary, night: int) -> float:
	if call.has("wind"):
		return float(call.wind)
	return 1.0 if storm_at(night, call.marker) else 0.12

func schedule(night: int, rng: RandomNumberGenerator, used_a: String) -> Array:
	var a: String = Rules.POOL_A[rng.randi() % 2] if used_a == "" else used_a
	var other: String = Rules.POOL_A[1 - Rules.POOL_A.find(a)]
	var real: String = other if rng.randf() < 0.5 else "iris"
	var ph: String = Rules.POOL_PHANTOM[rng.randi() % 2]
	var flip := rng.randf() < 0.5
	var fill := {"?a": a, "?b": ph if flip else real, "?c": real if flip else ph}
	var out: Array = []
	for e in Rules.SCHEDULE[night]:
		var jitter := rng.randf_range(-3.0, 3.0) if e[0] > 60.0 and e[2] != "choir" and e[2] != "sam" else 0.0
		out.append({"t": e[0] + jitter, "type": e[1], "id": fill.get(e[2], e[2])})
	return out
