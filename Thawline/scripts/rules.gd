extends RefCounted
## Every tuning number and every line of story text lives here.

const VERSION := "free demo 0.1"
const FIELD := 138.0            # playable radius (m); beyond it the ice walls rise

# --- the player
const SPEED_WALK := 3.9
const SPEED_RUN := 6.3
const CARRY_MULT := 0.62
const ACCEL := 26.0
const STAMINA_RUN := 14.0
const BODY_START := 100.0

# --- cold and warmth
const COLD_BASE := 0.42         # body temperature lost per second outdoors
const COLD_RUN := 1.25
const WARM_MAX := 4.4           # body temperature gained per second beside a hot furnace

# --- noise: radius in metres that an Echo can hear, per source
const NOISE_WALK := 4.0
const NOISE_RUN := 11.0
const NOISE_DRILL := 30.0
const NOISE_THUMP := 56.0
const NOISE_THUMP_TTL := 1.4

# --- cores
const DRILL_TIME := {"small": 2.4, "medium": 3.2, "volatile": 3.8}
const CORE_BTU := {"small": 45.0, "medium": 100.0, "volatile": 90.0}
const CORE_RES := {"small": 10.0, "medium": 18.0, "volatile": 28.0}
const THAW_TIME := {"small": 5.0, "medium": 6.5, "volatile": 4.5}
const CHAIN_HEAT := 55.0        # feed a volatile core while the furnace is this hot: double BTU

# --- tools
const PROBE_RADIUS := 44.0
const PROBE_RADIUS_UP := 62.0
const THUMP_CD := 3.6
const REVEAL_TIME := 22.0
const FLARE_START := 3
const FLARE_MAX := 5
const FLARE_RADIUS := 19.0
const FLARE_TTL := 10.0
const FLARE_COST := 30.0

# --- furnace
const FUEL_START := 70.0
const FUEL_MAX := 400.0
const HATCH := Vector3(-2.2, 0.0, 3.1)    # where cores are fed in, relative to the Snowcat
const HATCH_RANGE := 2.7

# --- echoes
const STATIC_MAX := 7
const WALKER_RES := 68.0
const WALKER_KEEP := 42.0

# --- relay
const DATA_NEEDED := 2
const COSTS := {"drill": 1, "suit": 1, "probe": 1, "power": 2}

# --- weather: [start, length] in seconds. The first blizzard arrives after about two and a half minutes.
const STORMS := [[150.0, 50.0], [400.0, 60.0], [680.0, 70.0], [960.0, 80.0], [1300.0, 90.0]]

const TIPS := {
	"start": "RELAY 1 // Furnace is low. Thump the snow: [SPACE]. Cores glow blue.",
	"thump": "Walk to a glowing core. Hold [E] to drill. Drilling is loud.",
	"drilled": "Carry it back to the Snowcat hatch. Press [E] there to feed the furnace.",
	"thaw": "Warm, yes. But burning ice raises Resonance. They hear it.",
	"res40": "Resonance climbing. Press [G] near the rig to throw the shroud and go quiet.",
	"static": "A Static. It cannot see you. It hears you. Stand still, or flare it: [F].",
	"walker": "Frost-Walker. Do not step on the cold prints. Let Resonance fall.",
	"mimic": "That signal is wrong. Fire a flare [F] to check it before you walk.",
	"storm": "Blizzard front inbound. You will lose heat faster out there.",
	"data": "Archive Data decrypted. The relay terminal can use it.",
	"relay": "Terminal ready. Spend Archive Data: upgrades, or power the relay.",
	"win": "RELAY 1 ONLINE. Something answers from the Central Borehole.",
}
