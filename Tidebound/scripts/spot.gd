class_name Spot
extends RefCounted
## A fixed point of interest on the sector map: salvage, wrecks, vaults, relay, pier.

enum Kind { SCRAP, ORE, WRECK, VAULT, STELE, LENS, RELAY, PIER }

var id: String
var kind: int
var pos: Vector2
var title := ""
var radius := 42.0           # how close the vessel must be
var floor_h := 0.0           # seabed height at pos
var revealed := false        # known to the player (sonar ping, or seen with the eye)
var done := false            # looted / opened
var jammed := false          # vault alarm tripped this cycle
var restored := false        # relay only
var loot: Dictionary = {}    # item -> count
var work_time := 1.4         # seconds of holding interact to excavate
var progress := 0.0


func _init(p_id: String, p_kind: int, p_pos: Vector2) -> void:
	id = p_id
	kind = p_kind
	pos = p_pos


## Things you can spot by eye as soon as they are out of the water. Ore is buried: needs a MID ping.
func visible_by_eye() -> bool:
	return kind != Kind.ORE


func is_container() -> bool:
	return kind == Kind.VAULT or kind == Kind.LENS
