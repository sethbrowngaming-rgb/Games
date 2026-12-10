class_name Rules
extends RefCounted
## Pure tuning + rules for Tidebound. No scene-tree access, so tests can call it directly.
## Units: metres for water level / terrain height, pixels for map distance, seconds for time.

const WORLD_W := 2400.0
const WORLD_H := 1680.0
const LEVEL_HIGH := 0.0
const LEVEL_LOW := -27.5
const SLACK_WOBBLE := 0.15
const RAMP := 150.0            # px width of the flood wave's rising wall

const MIN_SKIFF_DEPTH := 0.8   # skiff and pod need at least this much water
const MAX_WALK_DEPTH := 1.2    # legs can wade this deep
const EXPOSED_DEPTH := 0.35    # below this, a spot counts as "dry enough to work"

enum Phase { HIGH, EBB, SLACK, FLOOD }
enum Mode { SKIFF, WALKER, POD }

const PHASE_NAMES: Array[String] = ["HIGH TIDE", "EBB TIDE", "SLACK WATER", "FLOOD TIDE"]
const PHASE_SHORT: Array[String] = ["High", "Ebb", "Slack", "Flood"]
const PHASE_FRAC: Array[float] = [0.15, 0.30, 0.27, 0.28]
const PHASE_HINT: Array[String] = [
	"Prep and navigate. Ping the water for submerged anomalies [SPACE].",
	"The sea is draining. Switch to legs [2] when you run aground.",
	"Deepest trenches are open. Work fast, stay quiet near eels.",
	"Sirens! Retreat to an anchorage or seal the hull [3].",
]
const MODE_NAMES: Array[String] = ["SKIFF", "WALKER", "POD"]

const CYCLE_LABELS: Array[String] = ["Quick (2.5 min)", "Demo (5 min)", "Standard (15 min)"]
const CYCLE_SECONDS: Array[float] = [150.0, 300.0, 900.0]

# ---- sonar frequencies -------------------------------------------------------------------
# range = multiplier on Sonar Array range, loud = how far the ping is heard (0..1), cost = battery
const FREQ_NAMES: Array[String] = ["LOW", "MID", "HIGH"]
const FREQ_HZ: Array[float] = [80.0, 420.0, 2400.0]
const FREQ_RANGE: Array[float] = [1.3, 1.0, 0.8]
const FREQ_LOUD: Array[float] = [0.45, 0.7, 1.0]
const FREQ_COST: Array[float] = [1.5, 2.0, 3.0]
const FREQ_REVEALS: Array[String] = ["floor collapses", "ore + scrap", "sea creatures"]
const HEAR_RADIUS := 560.0     # px an eel can hear a loudness-1.0 source

# ---- upgrades (index = tier - 1) -------------------------------------------------------------
const UPGRADE_KEYS: Array[String] = ["hull", "legs", "sonar", "winch"]
const UPGRADE_NAME := {
	"hull": "Hull Pressure Rating",
	"legs": "Hydraulic Legs",
	"sonar": "Sonar Array",
	"winch": "Cargo Winch",
}
const UPGRADE_TEXT := {
	"hull": "Pod survives deeper water when a flood catches you.",
	"legs": "Faster seabed walking and steeper incline climbing.",
	"sonar": "Longer range pings.",
	"winch": "Haul more cargo per trip.",
}
const PRESSURE_RATING: Array[float] = [18.0, 26.0, 36.0]
const WALK_SPEED: Array[float] = [118.0, 140.0, 164.0]
const SLOPE_LIMIT: Array[float] = [0.055, 0.085, 0.12]
const SONAR_RANGE: Array[float] = [280.0, 380.0, 500.0]
const CARGO_CAP: Array[int] = [14, 20, 28]
const UP_COST_SCRAP: Array[int] = [14, 26]    # cost to reach tier 2, tier 3
const UP_COST_SHARDS: Array[int] = [0, 3]
const UP_RANK_REQ: Array[int] = [1, 2]
const MAX_TIER := 3

const RANK_AT: Array[int] = [0, 2, 5, 8]
const RANK_NAMES: Array[String] = ["Apprentice", "Surveyor", "Archivist", "Master Archivist"]

const ITEM_WEIGHT := {"scrap": 1, "ore": 2, "tablet": 3, "lens": 5}
const ITEM_NAME := {"scrap": "Scrap Alloy", "ore": "Raw Ore", "tablet": "Salt-Glass Tablet", "lens": "Astrolabe Lens"}

const SKIFF_SPEED := 250.0
const POD_SPEED := 85.0
const SILENT_FACTOR := 0.4
const WINCH_BUOY_COST := 4
const MAX_BUOYS := 6


# ---- tide clock ---------------------------------------------------------------------------------

static func phase_len(c: float, p: int) -> float:
	return c * PHASE_FRAC[p]


static func phase_start(c: float, p: int) -> float:
	var s := 0.0
	for i in range(p):
		s += c * PHASE_FRAC[i]
	return s


static func wrap_t(c: float, t: float) -> float:
	return fposmod(t, c)


static func phase_at(c: float, t: float) -> int:
	var tt := wrap_t(c, t)
	var acc := 0.0
	for p in range(4):
		acc += c * PHASE_FRAC[p]
		if tt < acc:
			return p
	return Phase.FLOOD


static func phase_remaining(c: float, t: float) -> float:
	var p := phase_at(c, t)
	return phase_start(c, p) + phase_len(c, p) - wrap_t(c, t)


static func phase_progress(c: float, t: float) -> float:
	var p := phase_at(c, t)
	return clampf((wrap_t(c, t) - phase_start(c, p)) / phase_len(c, p), 0.0, 1.0)


## Flood phase layout: [warning (sirens)] [wave sweeps east -> west] [settle]
static func flood_timing(c: float) -> Dictionary:
	var f := phase_len(c, Phase.FLOOD)
	var warn := clampf(0.30 * f, 14.0, 30.0)
	var sweep := clampf(0.28 * f, 14.0, 22.0)
	if warn + sweep > f:
		sweep = maxf(6.0, f - warn)
	return {"len": f, "warn": warn, "sweep": sweep}


## Seconds into the flood phase (0 outside the flood phase)
static func flood_time(c: float, t: float) -> float:
	if phase_at(c, t) != Phase.FLOOD:
		return 0.0
	return wrap_t(c, t) - phase_start(c, Phase.FLOOD)


static func wave_progress(c: float, t: float) -> float:
	## 0 before the wave starts, 1 once it has fully crossed the sector
	var p := phase_at(c, t)
	if p == Phase.HIGH:
		return 1.0
	if p != Phase.FLOOD:
		return 0.0
	var ft := flood_timing(c)
	return clampf((flood_time(c, t) - float(ft.warn)) / float(ft.sweep), 0.0, 1.0)


static func wave_active(c: float, t: float) -> bool:
	if phase_at(c, t) != Phase.FLOOD:
		return false
	var wp := wave_progress(c, t)
	return wp > 0.0 and wp < 1.0


static func siren_active(c: float, t: float) -> bool:
	if phase_at(c, t) != Phase.FLOOD:
		return false
	return wave_progress(c, t) < 1.0


## x position of the leading edge of the wave. The wall rises over [front, front + RAMP].
static func front_x(c: float, t: float) -> float:
	var p := phase_at(c, t)
	if p == Phase.FLOOD:
		return lerpf(WORLD_W, -RAMP, wave_progress(c, t))
	if p == Phase.HIGH:
		return -RAMP - 1.0
	return WORLD_W + 1.0


## Level of the sea at the clock time, ignoring the wave (EBB/SLACK curve).
static func base_level(c: float, t: float) -> float:
	var p := phase_at(c, t)
	match p:
		Phase.HIGH:
			return LEVEL_HIGH
		Phase.EBB:
			var k := phase_progress(c, t)
			k = k * k * (3.0 - 2.0 * k)
			return lerpf(LEVEL_HIGH, LEVEL_LOW, k)
		Phase.SLACK:
			return LEVEL_LOW + SLACK_WOBBLE * sin(wrap_t(c, t) * 0.7)
		_:
			return LEVEL_LOW + SLACK_WOBBLE * sin(wrap_t(c, t) * 0.7)


## Sea level at a given world x (the wave makes the level depend on x during the flood).
static func level_at(c: float, t: float, x: float) -> float:
	if phase_at(c, t) == Phase.FLOOD:
		var fx := front_x(c, t)
		var b := smoothstep(fx, fx + RAMP, x)
		return lerpf(LEVEL_LOW + SLACK_WOBBLE * sin(wrap_t(c, t) * 0.7), LEVEL_HIGH, b)
	return base_level(c, t)


## Strength 0..1 of the surge current at x (strongest inside the wall).
static func surge_strength(c: float, t: float, x: float) -> float:
	if not wave_active(c, t):
		return 0.0
	var fx := front_x(c, t)
	var u := (x - fx) / (RAMP * 1.4)
	if u < 0.0 or u > 1.0:
		return 0.0
	return sin(u * PI)


## Speed of the wave front in px/s.
static func wave_speed(c: float) -> float:
	return (WORLD_W + RAMP) / float(flood_timing(c).sweep)


## The surge pushes things west a bit slower than the wave itself moves, so the wall always overtakes you.
static func current_at(c: float, t: float, x: float) -> Vector2:
	return Vector2(-1.0, 0.0) * 0.8 * wave_speed(c) * surge_strength(c, t, x)


## Seconds until the wave's leading edge reaches x in this cycle (0 once it has).
static func wave_eta(c: float, t: float, x: float) -> float:
	var p := phase_at(c, t)
	var ft := flood_timing(c)
	var reach := float(ft.warn) + float(ft.sweep) * clampf((WORLD_W - x) / (WORLD_W + RAMP), 0.0, 1.0)
	if p == Phase.FLOOD:
		return maxf(0.0, reach - flood_time(c, t))
	var to_flood := phase_start(c, Phase.FLOOD) - wrap_t(c, t)
	return to_flood + reach


# ---- vessel numbers ---------------------------------------------------------------------------

static func tier_val(arr: Array, tier: int) -> Variant:
	return arr[clampi(tier - 1, 0, arr.size() - 1)]


static func rank_for(tablets_decoded: int) -> int:
	var r := 0
	for i in range(RANK_AT.size()):
		if tablets_decoded >= RANK_AT[i]:
			r = i
	return r


static func cargo_weight(cargo: Dictionary) -> int:
	var w := 0
	for k in cargo.keys():
		w += int(cargo[k]) * int(ITEM_WEIGHT.get(k, 1))
	return w


static func pod_stress(depth: float, rating: float) -> float:
	## Hull damage per second from water pressure beyond the pressure rating.
	return maxf(0.0, depth - rating) * 0.75


static func smelt_yield(demand: String) -> int:
	return 4 if demand == "ore" else 2


static func decode_yield(demand: String) -> int:
	return 3 if demand == "tablet" else 2


static func repair_cost(missing_hull: float) -> int:
	return int(ceil(maxf(0.0, missing_hull) / 5.0))


static func upgrade_cost(tier_now: int) -> Dictionary:
	## Cost to go from tier_now to tier_now + 1 (empty if maxed)
	if tier_now >= MAX_TIER:
		return {}
	return {
		"scrap": UP_COST_SCRAP[tier_now - 1],
		"shards": UP_COST_SHARDS[tier_now - 1],
		"rank": UP_RANK_REQ[tier_now - 1],
	}


static func fmt_time(sec: float) -> String:
	var s := int(ceil(maxf(0.0, sec)))
	return "%02d:%02d" % [s / 60, s % 60]
