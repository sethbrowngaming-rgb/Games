extends RefCounted
## Every tuning number in one place. Change these and re-run tests/run_tests.gd to see what breaks.

const LINES := 4
const JACKS := 5                 # four towers, then your own station
const NIGHTS := 2                # nights in this demo

const NIGHT_LEN := {1: 330.0, 2: 420.0}      # seconds from midnight to 6 AM
const FAST_FORWARD := 9.0                    # clock speed once every caller is dealt with
const RING_PATIENCE := {1: 34.0, 2: 28.0}
const TALK_PATIENCE := 80.0                  # seconds after first pick-up before a caller fades

# power and heat
const FUEL_BASE := 0.085
const FUEL_HEATER := 0.075
const FUEL_DISH := 0.085
const OUTSIDE := {1: -8.0, 2: -14.0}         # where the cabin settles with no heat at all
const HEAT_GAIN := 30.0
const HEAT_WITH_DISH := 0.42                 # share of the heater left while the dish is on
const HEAT_WITH_DISH_THERMO := 0.68
const INSULATION := 5.0
const TEMP_TAU := 48.0
const SHIVER_AT := 8.0
const COLD_AT := 2.0
const COLD_RATE := 0.24
const START_TEMP := 17.0

# patching
const SEAT_TIME := 0.35
const SEAT_PER_DEG := 0.16
const SEAT_MAX := 2.6
const STATIC_NO_DISH := 0.75
const STATIC_FILTER := 0.42

# the thing outside
const P_TOWER := 30.0
const P_CABIN := 55.0
const P_IGNORED := 11.0
const P_CLEAN := -7.0
const P_LOST := 4.0
const P_CHOIR := 0.32
const P_DECAY := 0.12
const P_FLARE := -40.0
const FLARE_HEAT := 9.0
const BAD_PATCH_FUEL := 8.0

const DRIFT_FREEZE := 15.0
const FROZEN_FOR := 45.0
const CHIPS := 5
const CRAWLER_TIME := 20.0
const BODGE_TAPS := 3

const REC_TIME := 2.2
const REC_TIME_FAST := 0.9

const LOG_TOLERANCE := 0.9
const LOG_HOLD := 1.6

const PAY := {"saved": 45, "clean": 20, "misroute": -30, "lost": -15, "fuse": -10}
const SHOP := [
	{"id": "diesel", "name": "Diesel, one can", "note": "+35 fuel", "cost": 35, "stock": true},
	{"id": "fuse", "name": "Spare fuse", "note": "for blown breakers", "cost": 10, "stock": true},
	{"id": "flare", "name": "Emergency flare", "note": "heat, and it hates light", "cost": 25, "stock": true},
	{"id": "gloves", "name": "Wool gloves", "note": "cold hands patch faster", "cost": 60, "stock": false},
	{"id": "insulation", "name": "Wall insulation", "note": "+5 degrees all night", "cost": 90, "stock": false},
	{"id": "filter", "name": "Line filter", "note": "less static with the dish off", "cost": 70, "stock": false},
	{"id": "tape", "name": "Fast tape motor", "note": "records in half the time", "cost": 50, "stock": false},
	{"id": "thermo", "name": "Heater thermostat", "note": "more heat while the dish runs", "cost": 80, "stock": false},
]

## Fixed slots; "?real" and "?phantom" are filled from the pools below, so no two shifts match.
const SCHEDULE := {
	1: [[11.0, "call", "june"], [54.0, "call", "dale"], [92.0, "call", "cole"], [128.0, "call", "?a"],
		[150.0, "crawler", ""], [172.0, "call", "ruth"], [206.0, "call", "drift"], [238.0, "surge", ""],
		[258.0, "call", "echo_dale"]],
	2: [[5.0, "call", "marcus"], [36.0, "call", "elsie"], [62.0, "call", "finch"], [92.0, "call", "drift"],
		[110.0, "call", "teddy"], [130.0, "crawler", ""], [146.0, "call", "?b"], [172.0, "call", "?c"],
		[200.0, "surge", ""], [216.0, "call", "echo_june"], [252.0, "call", "choir"], [253.5, "call", "choir"],
		[255.0, "call", "choir"], [257.0, "call", "sam"], [298.0, "crawler", ""], [318.0, "call", "hal"]],
}
const POOL_A := ["gus", "carol"]
const POOL_PHANTOM := ["nora", "peter"]
