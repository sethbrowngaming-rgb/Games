class_name Rules
extends RefCounted
## Every tuning number in the demo lives here. Change a value, press F5.

const CELL := 3.0              # metres per map cell
const WALL_H := 3.4
const DIAL_MIN := 88.0
const DIAL_MAX := 108.0
# Low band = threats and hazards. High band = loot, keycards, carriers.
const THREAT_BAND_TOP := 97.0

# Player
const WALK := 3.5
const SPRINT := 5.3
const CROUCH := 2.0
const WATER_SLOW := [0.62, 0.78, 0.92]   # by boots level
const RADIUS := 0.34
const MAX_HP := 3
const INVULN := 1.6

# Tuner
const SWEEP := [4.0, 6.0, 8.5]           # MHz per second on keys, by upgrade level
const RANGE := 11.0
const RANGE_GAIN := 17.0
const DRAIN_BASE := 0.26
const DRAIN_GAIN := 1.25
const DRAIN_LIGHT := 0.08
const DRAIN_MUTED := 0.04
const CELL_EFFICIENCY := [1.0, 0.82, 0.66]
const BATTERY_PICKUP := 38.0
const PACK_CHARGE := 60.0
const BAND_FULL := 0.25                  # fully revealed within this many MHz
const BAND_FADE := 1.0                   # invisible past BAND_FULL + BAND_FADE

# Noise radii (metres)
const NOISE_WALK := 3.5
const NOISE_WALK_WATER := 6.5
const NOISE_SPRINT := 10.0
const NOISE_SPRINT_WATER := 15.0
const NOISE_GAIN := 15.0
const NOISE_WORK := 20.0

# The Static
const LOCK_BAND := 0.6
const LOSE_BAND := 1.5
const LOSE_TIME := 0.9
const PATROL_SPEED := 1.25
const INVESTIGATE_SPEED := 2.1
const SEARCH_TIME := 4.0
const HIT_RANGE := 0.95
const HIT_STUN := 3.2

# The Repeater
const EXPOSE_TIME := 1.8
const EXPOSE_RANGE := 12.0
const SPRING_RANGE := 2.3
const DISSOLVE_TIME := 30.0

# Tools
const DECOY_LIFE := 10.0
const DECOY_RANGE := 34.0
const DECOY_THROW := 8.0
const EMP_RANGE := 17.0
const EMP_STUN := 5.0
const BREAKER_RANGE := 13.0
const BREAKER_STUN := 7.0

# Work
const DOOR_TIME := 1.8
const TRANSMITTER_TIME := 5.0
const CARRIER_TIME := 4.5
const TUNE_TOLERANCE := 0.45
const FUSE_WINDOW := 12.0

# Dead Air
const SURGE_WARNING := 30.0
const FOG_SPEED := 1.55
const FOG_HIT_EVERY := 3.5
const FOG_DRAIN := 2.5
const FLOOD_RISE_TIME := 25.0

# Junction boxes
const ZAP_PERIOD := 6.6
const ZAP_ON := 1.5

# Economy
const RECIPES := {"decoy": 2, "flare": 3}
const TUBES_PER_TAPE := 2
const PACK_COST := 1
const UPGRADES := {
	"sweep": {"name": "Sweep speed", "costs": [2, 4], "desc": "The dial turns faster."},
	"cell": {"name": "Battery efficiency", "costs": [2, 4], "desc": "The rig draws less power."},
	"decoy": {"name": "Decoy capacity", "costs": [2, 3], "desc": "Carry one more tape decoy."},
	"boots": {"name": "Waterproof boots", "costs": [3, 5], "desc": "Wade faster. Level 2 ignores live water."},
}
const BASE_DECOY_CAP := 3
const FLARE_CAP := 3

const LOGS := {
	1: "June Halloway, night engineer, KDCH. The dam siren started at eleven forty. I'm keeping us on the air. If people can hear a voice, they'll walk toward it. Toward high ground.",
	2: "Water's in the lobby now. Callers keep telling me they can hear somebody under my broadcast. Saying my words. About half a second late.",
	3: "I swept the band. There's a man on ninety three point six. I can't see him in the hallway. I can see him on the scope. When I hold the dial on him, he turns around.",
	4: "Ray went down to the vault for the backup tapes. An hour later the payphone rang. It was Ray. He said come on down, June, the water's warm. Ray drowned before midnight.",
	5: "Rule one. If it looks at you, turn the dial. It can only find what's listening to it. Rule two. Do not run in the water.",
	6: "They're made out of the broadcast. Every hour we stayed on the air, we gave them more of our voices to wear.",
	7: "The spire still has line of sight to the valley. One beacon, three carriers, in order. If somebody can hold all three, the boats will know there are people here.",
	8: "If you're hearing this, I didn't make it to the roof. You will. When it answers you in my voice, don't reply.",
}
const TOTAL_LOGS_FULL_GAME := 12
