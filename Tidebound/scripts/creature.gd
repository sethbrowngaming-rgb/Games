class_name Creature
extends RefCounted
## Sea creatures. Pure data + a little state; the AI lives in Sim.

enum Kind { HUSK, EEL, ANEMONE }
enum State { IDLE, WANDER, HUNT, ATTACHED, STUNNED, COOLDOWN }

var id: String
var kind: int
var pos: Vector2
var home: Vector2
var roam: float = 90.0       # wander radius around home
var state: int = State.IDLE
var timer := 0.0
var target := Vector2.ZERO
var heading := 0.0
var seen_until := -1.0       # sim time until which a HIGH ping keeps it revealed
var burn := 0.0              # anemone: torch progress
var disabled_until := -1.0   # anemone burned away until
var phase := 0.0             # animation phase


func _init(p_id: String, p_kind: int, p_pos: Vector2) -> void:
	id = p_id
	kind = p_kind
	pos = p_pos
	home = p_pos
