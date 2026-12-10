extends RefCounted
## Tuning constants for the Sub-Zero Signal demo ("First 3 Days" prologue).
## Every number the simulation uses lives here so balance changes stay in one file.

const MAP_HALF := 220.0
const EYE := 1.62
const CROUCH_EYE := 1.0
const PLAYER_RADIUS := 0.4

# Movement (m/s)
const WALK := 3.2
const SPRINT := 5.2
const CROUCH_SPEED := 1.6
const CRANK_SPEED_MULT := 0.35
const STAMINA_DRAIN := 16.0
const STAMINA_REGEN := 11.0
const LOOK_SENS := 1.0
const PITCH_LIMIT := 1.35

# Day structure: CALM (day) -> STORM (dusk) -> BLIZZARD (night)
const PHASE_CALM := 0
const PHASE_STORM := 1
const PHASE_NIGHT := 2
const PHASE_NAMES := ["CALM", "STORM", "BLIZZARD"]
const PHASE_LEN_STANDARD := [200.0, 140.0, 110.0]
const PHASE_LEN_SHORT := [150.0, 105.0, 80.0]
const DEMO_DAYS := 3
const AMBIENT := [-18.0, -28.0, -42.0]
const VISIBILITY := [170.0, 70.0, 16.0]
const SIREN_LEAD := 25.0
const SLEEP_SPEED := 8.0
const SLEEP_BLANKET := 12.0

# Body temperature (deg C) and rates (deg C per second)
const CORE_START := 37.0
const CORE_MAX := 37.2
const CORE_COLLAPSE := 31.0
const COOL_OUTSIDE := [0.010, 0.018, 0.070]
const SHELTER_FACTOR := 0.4
const HEATER_WARM := 0.034
const SPRINT_WARM := 0.004
const CRANK_WARM := 0.002
const PARKA_FACTOR := 0.7
const KEROSENE_BURN := 1.0 / 90.0
const STATION_COMFORT := 8.0
const STATION_RATE := 0.003
const STATION_RATE_MIN := -0.03
const STATION_RATE_MAX := 0.06
const HALLUCINATION_COOL := 0.012

# Heat / electromagnetic signature. Frost-Wraiths are blind and deaf:
# they perceive  sig * SENSE_K / distance  and react above SENSE_THRESHOLD.
const SIG_BODY := 1.0
const SIG_HEATER := 2.5
const SIG_RADIO := 0.25
const SIG_FLASHLIGHT := 0.2
const SIG_SPRINT := 0.8
const SIG_CRANK := 0.4
const SIG_PING := 5.0
const SIG_FLARE := 14.0
const SIG_FLARE_MUZZLE := 3.0
const SIG_STILL_CROUCH := 0.45
const SIG_PARKA := 0.8
const SENSE_K := 12.0
const SENSE_THRESHOLD := 1.0
const NIGHT_STATION_PULL := 3.0

# Static Stalker
const STALKER_WANDER := 1.0
const STALKER_TRACK := 2.7
const STALKER_DECOY := 3.4
const STALKER_LUNGE_RANGE := 1.8
const LUNGE_CORE := 2.0
const LUNGE_BATTERY := 30.0
const STALKER_RESPAWN := 25.0
const BLIND_TIME := 8.0
const REVEAL_TIME := 5.0
const FIELD_STALKERS := [[0, 1], [1, 1], [1, 1]]  # stalkers added at [calm, storm] per day
const NIGHT_STALKERS := [2, 3, 3]

# Whiteout Weaver
const WEAVER_CONE := deg_to_rad(18.0)
const WEAVER_EXPOSE := 0.35
const WEAVER_RANGE := 45.0
const WEAVER_ORBIT := 26.0

# Flare gun
const FLARE_SPEED := 24.0
const FLARE_RELOAD := 1.5
const FLARE_BURN := 12.0
const FLARE_HIT_RADIUS := 2.5
const FLARE_DECOY_RADIUS := 2.5

# Radio (MHz)
const BAND_MIN := 2.0
const BAND_MAX := 12.0
const SIGNAL_BW := 0.08
const TUNE_KEY_RATE := 0.6
const TUNE_WHEEL := 0.02
const TUNE_WHEEL_FINE := 0.005
const LOCK_CLARITY := 0.8
const LOCK_STRENGTH := 0.35
const LOCK_TIME := 1.5
const DEAD_AIR_BW := 0.07
const DEAD_AIR_TIME := 1.5
const MIMIC_SKIP_PERIOD := 1.3
const MIMIC_SKIP_LEN := 0.2
const MIMIC_SPRING_RADIUS := 12.0
const PING_BOOST_TIME := 20.0
const ANTENNA_UPGRADE := 1.5

# Battery (%)
const RADIO_DRAIN := 0.10
const FLASH_DRAIN := 0.22
const PING_COST := 6.0
const CRANK_CHARGE := 2.4
const STATION_CHARGE := 2.0

# Station power
const GEN_OUTPUT := [0.0, 1500.0, 3000.0]
const DIESEL_RATE := [0.0, 0.03, 0.09]
const GEN_EFFICIENCY := 0.7
const INSULATION := 20.0
const HEATER_DEG_PER_W := 45.0 / 3000.0
const INTERIOR_RATE := 0.05
const WARD_NEED := 450.0
const WINDOW_MAX := 100.0
const WINDOW_MAX_REINFORCED := 200.0
const FROST_RATE := 9.0
const BREACH_DROP := 12.0
const BREACH_CORE := 1.0
const WINDOW_REPAIR := 60.0
const DECODE_TIME := 15.0
const TRANSMIT_TIME := 20.0
const TRIPFLARE_RADIUS := 32.0
const TRANSMIT_SIG := 6.0

# Hold-to-interact durations (s); cold hands stretch them by up to COLD_HANDS.
const COLD_HANDS := 0.8
const INTERACT_RANGE := 2.4

const RECIPES := {
	"fuse": {"name": "Replacement fuse", "cost": {"wire": 1, "coil": 1}, "desc": "Solder a fuse for the Ice Core Shed breaker."},
	"bridge": {"name": "Cable bridge kit", "cost": {"wire": 4}, "desc": "Span the narrow point of the crevasse (shortcut north-west)."},
	"flares": {"name": "Magnesium flares x2", "cost": {"wire": 1, "tube": 1}, "desc": "Thermal decoys. Blind a Frost-Wraith for 8 s."},
	"parka": {"name": "Insulated parka", "cost": {"wire": 3, "coil": 1}, "desc": "30% slower heat loss, 20% smaller heat signature."},
	"antenna": {"name": "Extended antenna", "cost": {"wire": 2, "tube": 1}, "desc": "+50% signal range on the transceiver."},
	"filter": {"name": "Frequency filter", "cost": {"tube": 1, "coil": 1}, "desc": "Blocks Dead Air hallucinations; flags modulation skips."},
	"windows": {"name": "Sheet-metal windows", "cost": {"wire": 3}, "desc": "Station windows hold twice as long against frost."},
	"generator": {"name": "Generator tune-up", "cost": {"coil": 2, "tube": 1}, "desc": "30% less diesel per hour."},
	"tripflares": {"name": "Perimeter trip-flares", "cost": {"wire": 2, "tube": 1}, "desc": "Blinds each wraith once as it nears the station at night."},
}

const ITEM_NAMES := {"wire": "scrap wire", "tube": "vacuum tube", "coil": "copper coil", "diesel": "L diesel",
	"kerosene": "kerosene can", "flare": "flare", "tape": "magnetic tape", "log": "audio log"}

const LOGS := [
	{"title": "LOG 01 - Dr. A. Halvorsen, 3 Jan 1984",
	"text": "Kestrel Station, day one of the winter rotation. Eleven of us, three relay dishes, one boiler older than me. The shortwave picked up something on the low band tonight - a carrier with nobody on it. Lindqvist says it is ionospheric skip from Murmansk. It felt closer than Murmansk."},
	{"title": "LOG 02 - T. Okafor (radio tech), 19 Jan 1984",
	"text": "Pulled the space heater out to the workshop to thaw the soldering bench and the dead-air carrier on 2-point-something got louder every time the element glowed. I switched it off. The carrier faded. I switched it on. Okay. I am not writing down what I saw in the window frost."},
	{"title": "LOG 03 - Dr. A. Halvorsen, 2 Feb 1984",
	"text": "Ice core 7 from the shed is warm in the middle. Not warmer than ice should be - warm. The things outside do not see us and do not hear us. They feel heat, and they feel us talking on the radio. Rule for the rotation: heaters off when they pass. Sit still. Let the cold make you invisible."},
	{"title": "LOG 04 - L. Lindqvist, 14 Feb 1984",
	"text": "Evacuation order came in on the relay. Four-digit cipher, split across four tapes so no single site could be spoofed by the mimic broadcasts. If you are hearing this, whoever you are: rebuild Alpha, decode the tapes, transmit the cipher, and keep the wards louder than your heater."},
]
