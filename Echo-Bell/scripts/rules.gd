extends RefCounted
## Every tuning number, table and piece of story text for Echo Bell.
## Pure data: no nodes, no state.

# ---------------------------------------------------------------- terrain grid
const CELL := 4.0
const GX := 120
const GZ := 132
const X0 := -240.0
const Z0 := -48.0
const X1 := 240.0
const Z1 := 480.0
const CANYON_LEN := 440.0

# ---------------------------------------------------------------- zones
const ZONES := [
	{"name": "SUNLIGHT ZONE", "top": 0.0, "bot": 60.0},
	{"name": "TWILIGHT ZONE", "top": 60.0, "bot": 150.0},
	{"name": "MIDNIGHT ZONE", "top": 150.0, "bot": 230.0},
	{"name": "THE TRENCH", "top": 230.0, "bot": 9999.0},
]
const HULL_RATING := [80.0, 160.0, 235.0, 330.0]   # by hull tier

static func zone_index(depth: float) -> int:
	for i in range(ZONES.size()):
		if depth < float(ZONES[i]["bot"]):
			return i
	return ZONES.size() - 1

# ---------------------------------------------------------------- bell physics
const BELL_R := 1.75
const MAX_SPEED := 6.5
const THRUST_ACC := 5.2
const REVERSE_FACTOR := 0.55
const TURN_RATE := 0.9
const DRAG_H := 0.8
const DRAG_V := 0.9
const BALLAST_RATE := 0.32
const BALLAST_ACC := 2.2
const CARGO_ACC := 0.011
const BLOW_ACC := 3.6
const BLOW_TIME := 5.0
const BLOW_CHARGES := 2
const MAX_CARGO := 8
const AIM_YAW_MAX := 0.62
const AIM_PITCH_MAX := 0.42

# ---------------------------------------------------------------- power & air
const BATT_CAP := 220.0
const DRAW_PROP := 0.10
const DRAW_LIGHTS := 0.075
const DRAW_SONAR := 0.02
const DRAW_SCRUB := 0.03
const O2_SECONDS := 780.0
const O2_NO_SCRUB_MULT := 3.0
const PING_COST_WIDE := 1.8
const PING_COST_NARROW := 0.5
const WIDE_RANGE := 125.0
const WIDE_DUR := 6.0
const WIDE_CD := 3.6
const NARROW_RANGE := 95.0
const NARROW_DUR := 3.5
const NARROW_CD := 0.9
const NARROW_COS := 0.92          # ~23 degree half-angle
const LIGHT_RANGE := 40.0

# ---------------------------------------------------------------- noise
const NOISE_PING_WIDE := 100.0
const NOISE_PING_NARROW := 9.0
const NOISE_THRUST := 22.0
const NOISE_SCRAPE := 58.0
const NOISE_CLAW := 24.0
const NOISE_CHAIN := 38.0
const NOISE_PRY := 50.0
const NOISE_BLOW := 150.0
const NOISE_DECOY := 70.0
const NOISE_FOAM := 14.0
const NOISE_SCRUB := 3.0
const NOISE_TREMOR := 60.0
const NOISE_DECAY := 55.0
const NOISE_ATTEN := 0.55
const NOISE_HEAR := 6.0
const DECOY_TIME := 26.0
const DECOY_RANGE := 34.0

# ---------------------------------------------------------------- creatures
const EEL_SPEED_ROAM := 3.2
const EEL_SPEED_HUNT := 10.0
const EEL_BITE_RANGE := 7.5
const EEL_BITE_DMG := 17.0
const EEL_RETREAT_TIME := 9.0
const EEL_LINGER_TIME := 9.0
const JELLY_EMP_RANGE := 7.5
const EMP_TIME := 10.0
const EMP_COOLDOWN := 20.0
const STALKER_SPEED := 2.3
const STALKER_CHASE := 4.2
const STALKER_SNAP_RANGE := 13.0
const STALKER_SNAP_DMG := 34.0
const STALKER_HEAT_RANGE := 18.0
const STALKER_COLD := 0.6  ## heat at or below this (scrubber only) cannot be tracked

# ---------------------------------------------------------------- items
const ITEMS := {
	"scrap": {"name": "SCRAP", "value": 15, "weight": 7},
	"copper": {"name": "COPPER WIRE", "value": 70, "weight": 6},
	"safe": {"name": "RUSTED SAFE", "value": 400, "weight": 38},
	"box": {"name": "BLACK BOX", "value": 300, "weight": 14},
	"helmet": {"name": "VINTAGE DIVE HELMET", "value": 240, "weight": 11},
	"crate": {"name": "RELIC CRATE", "value": 180, "weight": 24},
	"log": {"name": "USS CALDERA LOG", "value": 0, "weight": 4},
	"ti": {"name": "REFINED TITANIUM", "value": 0, "weight": 28},
}

# ---------------------------------------------------------------- contracts
const CONTRACTS := [
	{
		"id": "shallow", "name": "SHALLOW SCRAP RUN", "zone": 0, "pay": 120, "need_hull": 0, "seed": 11,
		"brief": "A chained safe sits on the Sunlight shelf, with scrap scattered along the canyon floor. An Echo-Eater is sleeping nearby, so keep your pings narrow.",
		"targets": [{"type": "safe", "n": 1}, {"type": "scrap", "n": 3}],
		"mod": "none",
	},
	{
		"id": "boxes", "name": "TWILIGHT BLACK BOXES", "zone": 1, "pay": 450, "need_hull": 1, "seed": 23,
		"brief": "Two flight recorders are sealed in the hatches of the sunken freighter Marigold, deep in the Twilight Zone. Siren Jellies are drifting through the approach. Their glow looks like a recorder's beacon.",
		"targets": [{"type": "box", "n": 2}],
		"mod": "current",
	},
	{
		"id": "caldera1", "name": "USS CALDERA: LOG I", "zone": 1, "pay": 900, "need_hull": 1, "seed": 37,
		"brief": "The research vessel Caldera vanished 40 years ago. Her first log is in the stern lab. A Trench Stalker patrols her wreck. It hunts heat and light.",
		"targets": [{"type": "log", "n": 1}],
		"mod": "vents",
	},
]

# ---------------------------------------------------------------- upgrades
const UPGRADES := {
	"hull1": {"name": "HULL REINFORCEMENT I", "cost": 800, "ti": 0, "desc": "Rated to 160 m. Opens the Twilight Zone.", "full": false},
	"battery1": {"name": "BATTERY BANK I", "cost": 500, "ti": 0, "desc": "+40% battery capacity.", "full": false},
	"thruster1": {"name": "MAGNETIC THRUSTERS", "cost": 650, "ti": 0, "desc": "Thruster noise cut in half.", "full": false},
	"claw1": {"name": "HYDRAULIC CLAW II", "cost": 450, "ti": 0, "desc": "Grabs, cuts and pries about 40% faster.", "full": false},
	"tank1": {"name": "RESERVE AIR TANK", "cost": 400, "ti": 0, "desc": "+25% oxygen supply.", "full": false},
	"drone": {"name": "REPAIR DRONE", "cost": 900, "ti": 0, "desc": "Barge drone fixes all hull damage between dives for free.", "full": false},
	"hull2": {"name": "HULL REINFORCEMENT II", "cost": 2200, "ti": 2, "desc": "Rated to 235 m. Midnight Zone. Full game.", "full": true},
	"buoy": {"name": "AUTOMATED SONAR BUOY", "cost": 1500, "ti": 1, "desc": "Maps the dive site before you drop. Full game.", "full": true},
}
const DECOY_PRICE := 60
const FOAM_PRICE := 40
const REPAIR_PRICE := 3        # per hull point
const MAX_DECOYS := 5
const MAX_FOAM := 6
const START_CREDITS := 350
const START_DECOYS := 2
const START_FOAM := 3
const LEASE_TOTAL := 6000
const FEE_RESCUE := 250

# ---------------------------------------------------------------- story
const LOGS := [
	{"n": 1, "title": "LOG I - THE SHELF", "text": "Day 1. Sonar tech Reyes reporting. The shelf is exactly where the old charts said. Odd thing, though: the canyon answers back a half second after every ping. The captain says it is only the walls. It is not only the walls."},
	{"n": 2, "title": "LOG II - QUIET RUNNING", "text": "Day 4. We stopped pinging and the answers stopped too. Whatever is down there listens harder than we ever did."},
	{"n": 3, "title": "LOG III - THE LIGHTS", "text": "Day 9. The big one doesn't care about sound at all. It follows our lamps and our heat. Cutting power is the only thing that works."},
	{"n": 4, "title": "LOG IV - BELOW THE GLASS", "text": "Day 15. Something beautiful is glowing in the trench. Three of us rowed out to see it. Two came back."},
	{"n": 5, "title": "LOG V - LAST ECHO", "text": "Day 21. If you are hearing this, do not ping. Let it pass. Drift. Wait. Please just wait."},
]

const TIPS := [
	"Wide pings map the whole canyon. They also call every Echo-Eater in range.",
	"Narrow pings are almost silent. Use them to creep.",
	"Echo-Eaters ignore your lights. Trench Stalkers follow them. Know which one you are hiding from.",
	"Cut all power and drift. Let the thing pass.",
	"Every piece on the rack makes the bell heavier. Drop the scrap first.",
	"Blue glow in the dark is not always a recorder.",
	"Blow ballast saves your life and tells the whole canyon where you are.",
	"Read the noise gauge. It is the only honest thing in the cockpit.",
]
