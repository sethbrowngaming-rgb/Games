extends RefCounted
## Tidebreak Courier - every tuning number, table and text line lives here.

const STEP := 1.0 / 30.0
const HALF := Vector2(620.0, 470.0)

# ---- sailing ----
const MAX_BOOM := 80.0
const BOOM_RATE := 75.0        # deg/s while Q/E is held
const NO_GO := 38.0            # deg off the bow where the sail cannot draw
const SPEED_K := 1.04          # top speed = wind * K * polar * efficiency
const HEEL_K := 0.28
const HEEL_WARN := 34.0
const HEEL_SHIFT := 40.0
const HEEL_CAPSIZE := 62.0
const CAPSIZE_TIME := 1.1
const RUDDER_RATE := 3.4
const TURN_MAX := 52.0         # deg/s at full rudder
const BOAT_R := 2.3

# ---- docking, salvage, repairs ----
const DOCK_R := 9.0
const DOCK_SPEED := 1.4
const DOCK_TIME := 0.9
const WINCH_R := 22.0
const WINCH_TIME := 7.0
const CRAB_R := 15.0
const PUMP_HAND := 2.6
const PUMP_ELEC := 4.8
const LEAK_RATE := 0.9
const PATCH_TIME := 2.2
const FLARE_TIME := 14.0
const FLARE_BASE := 3
const SHELL_PER_REPAIR := 0.8

const SEASONS := [
	{"id": "calm", "name": "Calm Trades", "dir": 0.50, "spd": 5.2, "gust": 0.22, "squalls": 1, "sq_r": 62.0, "sq_str": 0.55, "sq_spd": 1.3, "fogs": 1, "logs": 4, "slam": 0.55},
	{"id": "squall", "name": "Squall Season", "dir": 1.85, "spd": 6.6, "gust": 0.40, "squalls": 2, "sq_r": 92.0, "sq_str": 0.95, "sq_spd": 2.0, "fogs": 2, "logs": 6, "slam": 0.8},
	{"id": "gale", "name": "Gale Surge", "dir": -2.2, "spd": 8.6, "gust": 0.62, "squalls": 3, "sq_r": 110.0, "sq_str": 1.2, "sq_spd": 2.6, "fogs": 2, "logs": 7, "slam": 1.0},
]
const SEASON_ORDER := [0, 1, 1, 2, 0]

const PORTS := {
	"gulls_crest": {"name": "Gull's Crest", "island": Vector2(-470.0, 90.0), "r": 34.0, "pier_dir": 0.08, "tag": "Floating harbor"},
	"kettle_cove": {"name": "Kettle Cove", "island": Vector2(-60.0, -300.0), "r": 30.0, "pier_dir": 2.0, "tag": "Copper-roof fishing cove"},
	"highspire": {"name": "Highspire Lighthouse", "island": Vector2(420.0, 150.0), "r": 27.0, "pier_dir": -2.5, "tag": "Beacon island"},
}

const CARGO := {
	"medicine": {"name": "Fresh Medicine", "mass": 10.0, "frag": 0.85, "perish": true, "pay": 1.55, "color": Color(0.92, 0.97, 0.98)},
	"glass": {"name": "Volatile Glasswork", "mass": 16.0, "frag": 1.0, "perish": false, "pay": 1.75, "color": Color(0.62, 0.86, 0.9)},
	"gears": {"name": "Clockwork Parts", "mass": 38.0, "frag": 0.35, "perish": false, "pay": 1.2, "color": Color(0.78, 0.55, 0.22)},
	"lenses": {"name": "Beacon Lenses", "mass": 22.0, "frag": 0.9, "perish": false, "pay": 2.0, "color": Color(0.95, 0.85, 0.45)},
	"oil": {"name": "Lantern Oil", "mass": 28.0, "frag": 0.5, "perish": false, "pay": 1.3, "color": Color(0.55, 0.32, 0.18)},
	"scrap": {"name": "Salvage Scrap", "mass": 30.0, "frag": 0.0, "perish": false, "pay": 0.0, "color": Color(0.45, 0.47, 0.5)},
}

# 6 low slots, then 6 upper slots stacked on top of them (need Larger Cargo Bay).
const SLOTS := [
	{"long": 0.8, "lat": -0.5, "lvl": 0}, {"long": 0.8, "lat": 0.5, "lvl": 0},
	{"long": 0.0, "lat": -0.5, "lvl": 0}, {"long": 0.0, "lat": 0.5, "lvl": 0},
	{"long": -0.8, "lat": -0.5, "lvl": 0}, {"long": -0.8, "lat": 0.5, "lvl": 0},
	{"long": 0.8, "lat": -0.5, "lvl": 1}, {"long": 0.8, "lat": 0.5, "lvl": 1},
	{"long": 0.0, "lat": -0.5, "lvl": 1}, {"long": 0.0, "lat": 0.5, "lvl": 1},
	{"long": -0.8, "lat": -0.5, "lvl": 1}, {"long": -0.8, "lat": 0.5, "lvl": 1},
]
const STOW_ORDER := [2, 3, 4, 5, 0, 1, 8, 9, 10, 11, 6, 7]
const SLOT_NAMES := ["Bow P", "Bow S", "Mid P", "Mid S", "Stern P", "Stern S", "Bow P+", "Bow S+", "Mid P+", "Mid S+", "Stern P+", "Stern S+"]

const UPGRADES := {
	"storm_sail": {"name": "Storm-Canvas Sail", "brass": 150, "scrap": 3, "desc": "Heels 20% less in gusts, a touch faster."},
	"keel_weights": {"name": "Reinforced Keel Weights", "brass": 110, "scrap": 4, "desc": "Heels 25% less. Adds hull weight."},
	"hull_plates": {"name": "Bolted Hull Plates", "brass": 90, "scrap": 5, "desc": "Ghost-logs and crabs rarely leak the hull."},
	"electric_pump": {"name": "Electric Bilge Pump", "brass": 120, "scrap": 2, "desc": "Drains water on its own, faster than the hand crank."},
	"big_bay": {"name": "Larger Cargo Bay", "brass": 140, "scrap": 3, "desc": "Six more stacking slots. Stacking raises the center of gravity."},
	"long_winch": {"name": "Long-Reach Winch", "brass": 100, "scrap": 4, "desc": "Winch from 8 m farther out, beyond the crabs' snap range."},
	"flare_rack": {"name": "Flare Rack", "brass": 60, "scrap": 0, "desc": "Carry two extra flares."},
	"lanterns": {"name": "Hanging Lanterns", "brass": 40, "scrap": 0, "desc": "Cosmetic: a string of warm lanterns on the rigging."},
}

const RANKS := [["S", 0.90], ["A", 0.78], ["B", 0.62], ["C", 0.0]]

const TIPS := [
	"Match the sail to the wind ribbon. The green arc on the trim dial is the sweet spot.",
	"Heavy crates low and in the middle. High stacks make every gust a capsize risk.",
	"Easing the sail dumps a gust. Over-trimming in a gust is how skiffs go over.",
	"The barometer falls before a Siren Squall. Watch the needle, not the sky.",
	"Fragile crates hate fast docking. Come in under 1.4 m/s and let the fenders do the work.",
	"A flare parts fog and lights the pier beacon. Save one for the approach.",
	"Crabs snap within 15 m of the wreck. Long-Reach Winch lets you work from outside it.",
]

static func polar(off_bow_deg: float) -> float:
	var a: float = absf(off_bow_deg)
	if a < NO_GO:
		return 0.0
	if a < 60.0:
		return lerpf(0.0, 0.62, (a - NO_GO) / (60.0 - NO_GO))
	if a < 90.0:
		return lerpf(0.62, 0.88, (a - 60.0) / 30.0)
	if a < 130.0:
		return lerpf(0.88, 1.0, (a - 90.0) / 40.0)
	return lerpf(1.0, 0.8, (a - 130.0) / 50.0)

static func opt_boom(off_bow_deg: float) -> float:
	return clampf(lerpf(8.0, MAX_BOOM, (absf(off_bow_deg) - 40.0) / 140.0), 8.0, MAX_BOOM)

static func rank_for(score: float) -> String:
	for r in RANKS:
		if score >= float(r[1]):
			return String(r[0])
	return "C"

static func port_ids() -> Array:
	return ["gulls_crest", "kettle_cove", "highspire"]
