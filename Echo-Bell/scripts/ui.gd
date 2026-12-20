extends Control
## Menu screens in immediate mode: title, barge, briefing, debrief, pause, help.

const R = preload("res://scripts/rules.gd")
const P = preload("res://scripts/profile.gd")

const BRASS := Color(0.74, 0.52, 0.2)
const BRASS_D := Color(0.42, 0.28, 0.11)
const IRON := Color(0.06, 0.075, 0.085)
const IRON2 := Color(0.11, 0.13, 0.145)
const AMBER := Color(1.0, 0.72, 0.28)
const GREEN := Color(0.4, 0.95, 0.5)
const RED := Color(1.0, 0.3, 0.24)
const CREAM := Color(0.92, 0.86, 0.7)
const CYAN := Color(0.5, 0.9, 1.0)

var screen := "none"
var profile: Dictionary = {}
var buttons: Array = []
var selected := 0
var toast := ""
var toast_t := 0.0
var summary: Dictionary = {}
var found_log: Variant = null
var read_log := 0
var font: Font
var time_s := 0.0
var hover_id := ""
var tip_i := 0
var brief_seen := false
var full_game := false
var last_screen := "title"
var has_save := false
var hide_footer := false
var _prev_screen := "none"


func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(dt: float) -> void:
	time_s += dt
	toast_t = maxf(0.0, toast_t - dt)
	if screen != "none" or _prev_screen != "none":
		queue_redraw()
	_prev_screen = screen


func show_toast(s: String) -> void:
	toast = s
	toast_t = 3.0


func hit_test(p: Vector2) -> String:
	for i in range(buttons.size() - 1, -1, -1):
		var b: Dictionary = buttons[i]
		if (b["rect"] as Rect2).has_point(p):
			return String(b["id"])
	return ""


# ===================================================================== helpers
func _t(s: String, pos: Vector2, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(font, pos, s, align, width, size, col)


func _para(s: String, pos: Vector2, width: float, size: int, col: Color) -> void:
	draw_multiline_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, size, -1, col)


func _box(r: Rect2, fill: Color = IRON2, edge: Color = BRASS_D) -> void:
	draw_rect(r, fill, true)
	draw_rect(r, edge, false, 2.0)


func _btn(r: Rect2, id: String, label: String, enabled: bool = true, accent: Color = AMBER, size: int = 18) -> void:
	buttons.append({"rect": r, "id": id})
	var hov := hover_id == id and enabled
	var fill := IRON2
	if hov:
		fill = fill.lerp(accent, 0.28)
	draw_rect(r, fill, true)
	draw_rect(r, accent if enabled else Color(0.3, 0.27, 0.2), false, 2.0)
	var col := CREAM if enabled else Color(0.45, 0.42, 0.36)
	_t(label, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + float(size) * 0.35), size, col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _dim(a: float) -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.0, 0.015, 0.03, a), true)


func _grad(y0: float, y1: float, c0: Color, c1: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(1280, y0), Vector2(1280, y1), Vector2(0, y1)]), PackedColorArray([c0, c0, c1, c1]))


# ===================================================================== draw
func _draw() -> void:
	buttons.clear()
	match screen:
		"title":
			_draw_title()
		"barge":
			_draw_barge()
		"brief":
			_draw_brief()
		"debrief":
			_draw_debrief()
		"pause":
			_draw_pause()
		"help":
			_draw_help()
	if toast_t > 0.0 and screen != "none":
		var a := clampf(toast_t, 0.0, 1.0)
		var w := float(toast.length()) * 9.5 + 40.0
		draw_rect(Rect2(640.0 - w * 0.5, 654, w, 38), Color(0.0, 0.0, 0.0, 0.75 * a), true)
		draw_rect(Rect2(640.0 - w * 0.5, 654, w, 38), Color(AMBER.r, AMBER.g, AMBER.b, a), false, 2.0)
		_t(toast, Vector2(640.0 - w * 0.5, 679), 18, Color(AMBER.r, AMBER.g, AMBER.b, a), HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw_title() -> void:
	_grad(0, 260, Color(0, 0.01, 0.02, 0.62), Color(0, 0.01, 0.02, 0.0))
	_grad(360, 720, Color(0, 0.01, 0.02, 0.0), Color(0, 0.01, 0.02, 0.8))
	var pulse := 0.5 + 0.5 * sin(time_s * 1.4)
	_t("ECHO BELL", Vector2(0, 240), 112, Color(0.95, 0.82, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)
	_t("ECHO BELL", Vector2(2, 242), 112, Color(0.0, 0.0, 0.0, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)
	_t("DEEP OCEAN SALVAGE", Vector2(0, 292), 34, Color(0.5, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)
	_t("Ping to see.  Be silent to survive.", Vector2(0, 336), 22, Color(CREAM.r, CREAM.g, CREAM.b, 0.6 + 0.4 * pulse), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)
	for i in range(3):
		var rr := 40.0 + float(i) * 34.0 + fmod(time_s * 22.0, 34.0)
		draw_arc(Vector2(640, 168), rr, 0, TAU, 60, Color(0.5, 0.9, 1.0, 0.25 * (1.0 - rr / 150.0)), 2.0, true)
	draw_circle(Vector2(640, 168), 5.0, Color(0.5, 0.9, 1.0))
	var y := 400.0
	_btn(Rect2(500, y, 280, 56), "title:dive", "CONTINUE" if has_save else "START SALVAGE", true, AMBER, 24)
	_btn(Rect2(500, y + 68, 280, 46), "title:help", "HOW TO PLAY", true, CYAN, 18)
	if has_save:
		_btn(Rect2(500, y + 124, 280, 40), "title:new", "NEW GAME", true, Color(0.6, 0.4, 0.3), 16)
	_t("O2cool168", Vector2(0, 690), 18, Color(0.8, 0.7, 0.5, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)
	_t("PC + Mobile demo   |   free: Sunlight and Twilight   |   full game: $3.99", Vector2(0, 666), 14, Color(0.6, 0.55, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 1280.0)


func _draw_barge() -> void:
	_dim(0.8)
	draw_rect(Rect2(0, 0, 1280, 62), IRON, true)
	draw_line(Vector2(0, 62), Vector2(1280, 62), BRASS, 3.0)
	_t("SALVAGE BARGE  HALCYON", Vector2(30, 40), 26, BRASS)
	var lease_left: int = R.LEASE_TOTAL - int(profile["lease_paid"])
	_t("CREDITS  " + str(profile["credits"]), Vector2(700, 40), 26, GREEN)
	_t("LEASE OWED  " + str(lease_left), Vector2(930, 40), 22, RED if lease_left > 0 else GREEN)
	_t("TI  " + str(profile["ti"]), Vector2(1170, 40), 22, CYAN)
	# --- contracts
	_t("CONTRACTS", Vector2(30, 96), 20, AMBER)
	for i in range(R.CONTRACTS.size()):
		var c: Dictionary = R.CONTRACTS[i]
		var r := Rect2(30, 108.0 + float(i) * 118.0, 380, 110)
		var open := P.contract_open(profile, c)
		buttons.append({"rect": r, "id": "barge:c" + str(i)})
		_box(r, Color(0.12, 0.14, 0.16) if i != selected else Color(0.2, 0.17, 0.1), AMBER if i == selected else BRASS_D)
		var col := CREAM if open else Color(0.45, 0.42, 0.36)
		_t(c["name"], r.position + Vector2(12, 28), 19, col)
		_t(R.ZONES[c["zone"]]["name"], r.position + Vector2(12, 52), 14, CYAN if open else col)
		var tgt := ""
		for tg in c["targets"]:
			tgt += str(tg["n"]) + " x " + String(R.ITEMS[tg["type"]]["name"]) + "   "
		_t(tgt, r.position + Vector2(12, 74), 14, col)
		_t("PAY " + str(c["pay"]), r.position + Vector2(12, 98), 16, GREEN if open else col)
		if (profile["done"] as Dictionary).has(c["id"]):
			_t("DONE", r.end - Vector2(66, 82), 16, GREEN)
		if not open:
			_t("NEEDS HULL I", r.end - Vector2(140, 10), 14, RED)
	var sc: Dictionary = R.CONTRACTS[selected]
	var can := P.contract_open(profile, sc)
	_btn(Rect2(30, 470, 380, 56), "barge:brief", "BRIEFING AND LAUNCH", can, GREEN, 22)
	_t("Hull rating " + str(int(R.HULL_RATING[P.hull_tier(profile)])) + " m   Hull " + str(int(profile["hull"])) + "%", Vector2(30, 556), 16, CREAM)
	_t("Decoys " + str(profile["decoys"]) + "   Patch foam " + str(profile["foam"]), Vector2(30, 580), 16, CREAM)
	# --- upgrades
	_t("UPGRADES", Vector2(440, 96), 20, AMBER)
	var order := ["hull1", "battery1", "thruster1", "claw1", "tank1", "drone", "hull2", "buoy"]
	var up: Dictionary = profile["upgrades"]
	for i in range(order.size()):
		var id: String = order[i]
		var u: Dictionary = R.UPGRADES[id]
		var r2 := Rect2(440, 108.0 + float(i) * 62.0, 430, 56)
		var owned: bool = up.get(id, false)
		var locked: bool = bool(u["full"]) and not full_game
		_box(r2, Color(0.1, 0.12, 0.13))
		var col2 := CREAM
		if owned:
			col2 = GREEN
		elif locked:
			col2 = Color(0.5, 0.46, 0.38)
		_t(u["name"], r2.position + Vector2(10, 22), 16, col2)
		_t(u["desc"], r2.position + Vector2(10, 44), 12, col2.darkened(0.2))
		var label := "OWNED"
		var enabled := false
		if not owned:
			if locked:
				label = "FULL GAME"
			else:
				label = str(u["cost"]) + (" +" + str(u["ti"]) + "TI" if int(u["ti"]) > 0 else "")
				enabled = int(profile["credits"]) >= int(u["cost"])
		_btn(Rect2(r2.end.x - 118, r2.position.y + 10, 108, 36), "buy:" + id, label, enabled, GREEN if enabled else Color(0.4, 0.35, 0.25), 14)
	# --- supplies
	_t("SUPPLIES", Vector2(900, 96), 20, AMBER)
	var rows := [
		["sup:decoy", "DECOY BUOY   " + str(R.DECOY_PRICE), int(profile["credits"]) >= R.DECOY_PRICE and int(profile["decoys"]) < R.MAX_DECOYS],
		["sup:foam", "PATCH FOAM   " + str(R.FOAM_PRICE), int(profile["credits"]) >= R.FOAM_PRICE and int(profile["foam"]) < R.MAX_FOAM],
		["sup:repair", "REPAIR HULL   " + str(P.repair_cost(profile)), P.repair_cost(profile) > 0 and int(profile["credits"]) >= P.repair_cost(profile)],
		["lease:500", "PAY LEASE   500", lease_left > 0 and int(profile["credits"]) >= mini(500, lease_left)],
	]
	for i in range(rows.size()):
		_btn(Rect2(900, 108.0 + float(i) * 50.0, 350, 42), String(rows[i][0]), String(rows[i][1]), bool(rows[i][2]), CYAN, 16)
	# --- logs
	_t("USS CALDERA LOGS  " + str((profile["logs"] as Array).size()) + "/5", Vector2(900, 346), 18, AMBER)
	for i in range(5):
		var have: bool = (profile["logs"] as Array).has(i + 1)
		_btn(Rect2(900.0 + float(i) * 72.0, 358, 62, 34), "log:" + str(i + 1), str(i + 1), have, AMBER if read_log == i + 1 else CYAN, 16)
	var lr := Rect2(900, 400, 350, 150)
	_box(lr, Color(0.09, 0.1, 0.11))
	if read_log >= 1 and read_log <= 5:
		var lg: Dictionary = R.LOGS[read_log - 1]
		_t(lg["title"], lr.position + Vector2(10, 24), 14, AMBER)
		_para(lg["text"], lr.position + Vector2(10, 46), 330.0, 13, CREAM)
	else:
		_para("Recovered logs play here. Bring each one to the surface to read it.", lr.position + Vector2(10, 28), 330.0, 13, Color(0.6, 0.55, 0.45))
	_t("TIP: " + R.TIPS[tip_i % R.TIPS.size()], Vector2(30, 700), 14, Color(0.55, 0.75, 0.8))
	_btn(Rect2(1090, 668, 160, 36), "barge:title", "MAIN MENU", true, Color(0.6, 0.4, 0.3), 14)


func _draw_brief() -> void:
	_dim(0.82)
	var c: Dictionary = R.CONTRACTS[selected]
	_box(Rect2(120, 70, 1040, 580), Color(0.07, 0.085, 0.095))
	_t("DIVE BRIEFING", Vector2(150, 118), 20, CYAN)
	_t(c["name"], Vector2(150, 164), 38, AMBER)
	_t(R.ZONES[c["zone"]]["name"] + "     PAY " + str(c["pay"]), Vector2(150, 198), 18, GREEN)
	_para(c["brief"], Vector2(150, 242), 940.0, 20, CREAM)
	_t("BRING UP", Vector2(150, 350), 18, AMBER)
	var y := 378.0
	for tg in c["targets"]:
		_t(str(tg["n"]) + " x " + String(R.ITEMS[tg["type"]]["name"]), Vector2(170, y), 18, CREAM)
		y += 26.0
	_t("RULES OF THE DEEP", Vector2(620, 350), 18, AMBER)
	var rules := ["Wide pings map everything and wake everything.", "Narrow pings are nearly silent.", "Cut power and drift to let a creature pass.", "Heavy cargo makes you sink. Trim your buoyancy.", "Surface before the air runs out."]
	for i in range(rules.size()):
		_t("- " + String(rules[i]), Vector2(640, 378.0 + float(i) * 26.0), 15, CREAM)
	_t("KEYS   W/S thrust   A/D turn   mouse aim   click or SPACE ping   R sonar mode   Q/E sink-rise   C claw   X decoy   F foam   B blow   0 silent   1-4 breakers", Vector2(150, 560), 14, Color(0.6, 0.8, 0.85))
	_btn(Rect2(150, 584, 300, 52), "brief:go", "LAUNCH THE BELL", true, GREEN, 22)
	_btn(Rect2(470, 584, 200, 52), "brief:back", "BACK", true, Color(0.6, 0.4, 0.3), 18)


func _draw_debrief() -> void:
	_dim(0.85)
	var s: Dictionary = summary
	var res: String = s.get("result", "surfaced")
	var head := "SURFACED"
	var hc := GREEN
	if res == "oxygen":
		head = "OUT OF AIR - RESCUED"
		hc = AMBER
	elif res == "lost":
		head = "BELL LOST"
		hc = RED
	_box(Rect2(250, 50, 780, 620), Color(0.07, 0.085, 0.095))
	_t(head, Vector2(250, 112), 46, hc, HORIZONTAL_ALIGNMENT_CENTER, 780.0)
	var c: Dictionary = R.CONTRACTS[selected]
	_t(c["name"], Vector2(250, 142), 18, CYAN, HORIZONTAL_ALIGNMENT_CENTER, 780.0)
	var y := 186.0
	var sold: Dictionary = s.get("sold", {})
	for k in sold.keys():
		var it: Dictionary = R.ITEMS[k]
		_t(str(sold[k]) + " x " + String(it["name"]), Vector2(300, y), 18, CREAM)
		_t(str(int(sold[k]) * int(it["value"])), Vector2(300, y), 18, GREEN, HORIZONTAL_ALIGNMENT_RIGHT, 680.0)
		y += 26.0
	if sold.is_empty():
		_t("Nothing came up.", Vector2(300, y), 18, Color(0.6, 0.55, 0.45))
		y += 26.0
	y += 8.0
	draw_line(Vector2(300, y - 14), Vector2(980, y - 14), BRASS_D, 1.5)
	_t("CONTRACT " + ("COMPLETE" if s.get("done", false) else "NOT MET"), Vector2(300, y), 18, CREAM)
	_t("+" + str(s.get("pay", 0)), Vector2(300, y), 18, GREEN, HORIZONTAL_ALIGNMENT_RIGHT, 680.0)
	y += 26.0
	if int(s.get("bonus", 0)) > 0:
		_t("GHOST BONUS  (nothing woke)", Vector2(300, y), 18, CREAM)
		_t("+" + str(s["bonus"]), Vector2(300, y), 18, GREEN, HORIZONTAL_ALIGNMENT_RIGHT, 680.0)
		y += 26.0
	if int(s.get("fee", 0)) > 0:
		_t("RESCUE FEE", Vector2(300, y), 18, CREAM)
		_t("-" + str(s["fee"]), Vector2(300, y), 18, RED, HORIZONTAL_ALIGNMENT_RIGHT, 680.0)
		y += 26.0
	if int(s.get("ti", 0)) > 0:
		_t("REFINED TITANIUM  x" + str(s["ti"]), Vector2(300, y), 18, CYAN)
		y += 26.0
	_t("TOTAL  " + str(s.get("total", 0)), Vector2(300, y + 8), 30, GREEN if int(s.get("total", 0)) >= 0 else RED)
	_t("TIME " + str(int(float(s.get("time", 0.0)))) + " s    MAX DEPTH " + str(int(float(s.get("max_depth", 0.0)))) + " m    BITES " + str(s.get("bites", 0)), Vector2(300, y + 40), 14, Color(0.6, 0.7, 0.75))
	if found_log != null:
		var lg: Dictionary = found_log
		var lr := Rect2(290, 470, 700, 120)
		_box(lr, Color(0.1, 0.09, 0.05), AMBER)
		_t("LOG RECOVERED:  " + String(lg["title"]), lr.position + Vector2(12, 24), 16, AMBER)
		_para(lg["text"], lr.position + Vector2(12, 48), 676.0, 14, CREAM)
	_btn(Rect2(500, 606, 280, 48), "debrief:ok", "BACK TO THE BARGE", true, GREEN, 20)


func _draw_pause() -> void:
	_dim(0.6)
	_box(Rect2(480, 180, 320, 330), Color(0.07, 0.085, 0.095))
	_t("PAUSED", Vector2(480, 232), 36, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 320.0)
	_btn(Rect2(520, 260, 240, 48), "pause:resume", "RESUME", true, GREEN, 20)
	_btn(Rect2(520, 318, 240, 44), "pause:help", "CONTROLS", true, CYAN, 18)
	_btn(Rect2(520, 372, 240, 44), "pause:sound", "SOUND  " + ("ON" if profile.get("sound", true) else "OFF"), true, CYAN, 18)
	_btn(Rect2(520, 426, 240, 44), "pause:abort", "ABORT DIVE", true, RED, 18)


func _draw_help() -> void:
	_dim(0.88)
	_box(Rect2(160, 50, 960, 620), Color(0.07, 0.085, 0.095))
	_t("HOW TO PLAY", Vector2(160, 104), 36, AMBER, HORIZONTAL_ALIGNMENT_CENTER, 960.0)
	var left := [
		["W / S", "thrust forward / back"], ["A / D", "turn the bell"], ["Mouse", "look around the glass (aim)"],
		["Click / Space", "sonar ping"], ["R / Tab", "wide / narrow ping"], ["Q / E", "flood to sink / pump to rise"],
		["C", "claw: cut chain, pry hatch, grab"], ["X", "launch decoy buoy"], ["F", "patch a leak (click it too)"],
		["B", "emergency blow ballast"], ["V", "drop the least valuable cargo"], ["1 2 3 4", "breakers: prop, lights, sonar, scrubber"],
		["0", "silent running (all but scrubber)"], ["Esc", "pause"],
	]
	for i in range(left.size()):
		_t(String(left[i][0]), Vector2(190, 150.0 + float(i) * 28.0), 17, AMBER)
		_t(String(left[i][1]), Vector2(330, 150.0 + float(i) * 28.0), 17, CREAM)
	_t("THE THREE THINGS DOWN THERE", Vector2(680, 150), 17, AMBER)
	var mon := [
		["ECHO-EATER", "hunts by sound only. Wide pings, thrusters and scrapes call it. Go silent and it loses you.", RED],
		["SIREN JELLY", "its blue glow mimics cargo. Its EMP trips your breakers for 10 s.", CYAN],
		["TRENCH STALKER", "hunts heat and light. Cut floodlights, sonar and thrust, and it cannot see you.", AMBER],
	]
	var y := 182.0
	for m in mon:
		_t(String(m[0]), Vector2(680, y), 16, m[2])
		_para(String(m[1]), Vector2(680, y + 20), 400.0, 14, CREAM)
		y += 92.0
	_t("Surface with the order filled to be paid. Heavy cargo makes you sink,", Vector2(680, 470), 14, Color(0.6, 0.8, 0.85))
	_t("so read the HOVER mark on the buoyancy gauge.", Vector2(680, 490), 14, Color(0.6, 0.8, 0.85))
	_btn(Rect2(540, 600, 200, 46), "help:close", "CLOSE", true, GREEN, 20)
