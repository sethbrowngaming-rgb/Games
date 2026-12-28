extends Node3D
## Builds the cabin and keeps it in step with the sim. 1 unit = 10 cm.
## Anything you can touch is registered with _pick(); main.gd asks pick_at() what is under the pointer.

const Rules = preload("res://scripts/rules.gd")
const Kit = preload("res://scripts/meshkit.gd")
const Paper = preload("res://scripts/paper.gd")

const LINE_X := [-3.6, -1.2, 1.2, 3.6]
const JACK_X := [-4.0, -2.0, 0.0, 2.0, 4.0]
const REST_Y := 4.05
const GROMMET_Y := 2.95
const JACK_Y := 1.62
const BRASS := Color("c9963f")
const CREAM := Color("d9c7a0")
const TEAL := Color("3d5c5a")
const DARK := Color("26232b")

const VIEWS := {
	"desk": [Vector3(0, 8.6, 14.2), Vector3(0, 3.15, -1.0), 51.0],
	"board": [Vector3(0, 4.9, 6.9), Vector3(0, 3.0, -2.6), 52.0],
	"scope": [Vector3(-7.4, 5.0, 5.0), Vector3(-8.1, 4.4, -2.6), 52.0],
	"tape": [Vector3(7.9, 4.6, 5.6), Vector3(8.5, 2.9, -2.6), 50.0],
	"ledger": [Vector3(-7.3, 6.3, 5.3), Vector3(-7.35, 0.0, 3.2), 50.0],
	"map": [Vector3(6.9, 6.6, 5.7), Vector3(6.9, 0.0, 3.5), 50.0],
	"left": [Vector3(-3.5, 6.4, 5.5), Vector3(-14.0, 4.6, 1.2), 56.0],
	"right": [Vector3(1.2, 6.8, 8.2), Vector3(15.0, 3.6, 3.0), 56.0],
	"window": [Vector3(0, 8.6, 1.6), Vector3(0, 9.3, -7.0), 50.0],
	"title": [Vector3(6.5, 9.2, 17.5), Vector3(-2.2, 4.6, -3.0), 50.0],
}

var sim = null
var cam: Camera3D
var tall := {}      # camera set for upright film; empty in the game
var kit := Kit.new()
var picks: Array = []
var bold: FontVariation
var labels: Array = []

var board: Node3D
var lamps: Array = []            # line lamp materials
var plugs: Array = []
var plug_pos: Array = []
var cable_mesh: Array = []
var cable_key: Array = []
var jack_mats: Array = []
var jack_ice: Array = []
var drag_line := -1
var drag_at := Vector3.ZERO
var lever: Node3D
var lever_a := 0.0
var toggles := {}
var tog_mats := {}
var breakers := {}
var breaker_lamps := {}
var fuse_nodes: Array = []
var reels: Array = []
var rec_mat: ShaderMaterial
var play_mat: ShaderMaterial
var compass: Node3D
var needle: Node3D
var needle_a := 0.0
var needle_v := 0.0
var gauge_fuel: Node3D
var gauge_temp: Node3D
var hand_h: Node3D
var hand_m: Node3D
var dial_knob: Node3D
var dial_mark: Node3D
var dial_label: Label3D
var mic_mats := {}
var scope_mat: ShaderMaterial
var radar_mat: ShaderMaterial
var out_mat: ShaderMaterial
var glass_mat: ShaderMaterial
var door: Node3D
var door_mat: ShaderMaterial
var gap_mat: ShaderMaterial
var coil_mat: ShaderMaterial
var flare_nodes: Array = []
var steam: Array = []
var lamp_shade_mat: ShaderMaterial
var bulb_mat: ShaderMaterial
var l_lamp: SpotLight3D
var l_fill: OmniLight3D
var l_win: OmniLight3D
var l_scope: OmniLight3D
var l_red: OmniLight3D
var l_heat: OmniLight3D
var l_flare: OmniLight3D
var l_door: OmniLight3D
var l_panel: OmniLight3D
var red_mat: ShaderMaterial
var env: Environment
var paper_vp := {}
var paper_ctl := {}

var time := 0.0
var lamp_level := 1.0
var flicker := 0.0
var shake := 0.0
var beat := 0.0
var figure := 0.0
var dawn := 0.0
var pressed := {}                # pick name -> seconds of "pushed in" left
var view := "title"
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_fov := 50.0
var cam_speed := 6.0
var sway := Vector2.ZERO

func setup(s) -> void:
	sim = s
	bold = FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.8
	bold.spacing_glyph = 1
	_environment()
	_room()
	_window()
	_desk()
	_board()
	_rack()
	_tape()
	_papers()
	_small_things()
	_left_wall()
	_right_wall()
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 80.0
	add_child(cam)
	snap("title")

# ------------------------------------------------------------------ helpers

func _pick(n: String, node: Node3D, box: AABB, tip: String) -> void:
	picks.append({"name": n, "node": node, "box": box, "tip": tip})

func _text(parent: Node3D, s: String, pos: Vector3, sz: float, col := DARK, rot := Vector3.ZERO, lit := false) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = bold
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = sz / 64.0
	l.modulate = col
	l.position = pos
	l.rotation_degrees = rot
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	parent.add_child(l)
	if not lit:
		labels.append([l, col])
	return l

func _node(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot
	parent.add_child(n)
	return n

func _omni(pos: Vector3, col: Color, e: float, r: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.1
	l.shadow_enabled = shadow
	add_child(l)
	return l

func _screen(parent: Node3D, shader: String, size: Vector2, pos: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return m

# ------------------------------------------------------------------ building

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05060c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6a9a")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	l_lamp = SpotLight3D.new()
	l_lamp.position = Vector3(5.75, 6.7, -0.2)
	l_lamp.rotation_degrees = Vector3(-78, 28, 0)
	l_lamp.light_color = Color("ffb45e")
	l_lamp.light_energy = 9.0
	l_lamp.spot_range = 22.0
	l_lamp.spot_angle = 68.0
	l_lamp.spot_attenuation = 0.8
	l_lamp.shadow_enabled = true
	l_lamp.shadow_bias = 0.06
	add_child(l_lamp)
	l_fill = _omni(Vector3(0.5, 11.0, 7.5), Color("ffa964"), 3.0, 26.0)
	l_win = _omni(Vector3(0, 10.0, -4.4), Color("5f8fe0"), 3.2, 17.0)
	l_scope = _omni(Vector3(-8.0, 4.4, 0.4), Color("54ff8a"), 1.1, 7.0)
	l_red = _omni(Vector3(-3.0, 11.0, 6.5), Color("ff3018"), 0.0, 34.0)
	l_heat = _omni(Vector3(-11.5, -4.0, 3.5), Color("ff6a28"), 2.0, 11.0)
	l_door = _omni(Vector3(10.0, 8.5, 7.5), Color("ff9c5a"), 0.0, 13.0)
	l_panel = _omni(Vector3(-9.0, 9.5, 4.5), Color("ffae70"), 0.0, 10.0)
	l_flare = _omni(Vector3(8.0, 6.0, 5.0), Color("ff4a3a"), 0.0, 30.0)

func _room() -> void:
	var wood := [Color("4b3a35"), Color("52403a"), Color("463631"), Color("58453d")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# back wall planks, with a hole for the window
	for i in 11:
		var y := -7.0 + i * 2.0
		var c: Color = wood[rng.randi() % 4]
		if y > 6.2 and y < 12.4:
			for sx in [-1.0, 1.0]:
				kit.box(Vector3(8.6, 1.96, 0.5), 0.05).put(self, Kit.mat(c, {"grain": 0.8}), Vector3(sx * 10.9, y, -7.2))
		else:
			kit.box(Vector3(30.4, 1.96, 0.5), 0.05).put(self, Kit.mat(c, {"grain": 0.8}), Vector3(0, y, -7.2))
	for i in 15:
		for sx in [-1.0, 1.0]:
			var x := -14.2 if sx < 0 else 15.2
			var c: Color = wood[rng.randi() % 4]
			kit.box(Vector3(0.5, 22.0, 1.96), 0.05).put(self, Kit.mat(c, {"grain": 0.5}), Vector3(x, 3.0, -6.4 + i * 2.0))
	kit.box(Vector3(31, 0.5, 32), 0.02).put(self, Kit.mat(Color("2f2726"), {"grain": 1.0}), Vector3(0.5, -8.2, 8))
	kit.box(Vector3(31, 0.5, 32), 0.02).put(self, Kit.mat(Color("2a2330")), Vector3(0.5, 14.2, 8))
	for i in 3:
		kit.box(Vector3(31, 1.1, 0.9), 0.1).put(self, Kit.mat(Color("3a2c2a"), {"grain": 1.0}), Vector3(0.5, 13.3, -2.0 + i * 7.0))

func _window() -> void:
	out_mat = _screen(self, "res://shaders/outside.gdshader", Vector2(34, 19), Vector3(0, 9.0, -15.0))
	glass_mat = _screen(self, "res://shaders/glass.gdshader", Vector2(12.6, 6.2), Vector3(0, 9.2, -7.1))
	var fr := Kit.mat(Color("7a5a40"), {"grain": 0.6})
	kit.box(Vector3(14.2, 0.7, 0.9), 0.1).put(self, fr, Vector3(0, 12.5, -6.9))
	kit.box(Vector3(14.8, 0.6, 1.6), 0.1).put(self, fr, Vector3(0, 6.0, -6.6))
	for x in [-6.7, 6.7]:
		kit.box(Vector3(0.8, 7.0, 0.9), 0.1).put(self, fr, Vector3(x, 9.2, -6.9))
	for x in [-2.2, 2.2]:
		kit.box(Vector3(0.28, 6.2, 0.4), 0.05).put(self, fr, Vector3(x, 9.2, -6.95))
	kit.box(Vector3(13.0, 0.28, 0.4), 0.05).put(self, fr, Vector3(0, 9.2, -6.95))
	# snow piled on the sill outside
	kit.lathe([Vector2(0, 0), Vector2(6.6, 0), Vector2(5.6, 0.5), Vector2(3.0, 0.85), Vector2(0, 0.95)], 24).put(self, Kit.mat(Color("8fb0e0"), {"ink": false}), Vector3(-1.2, 6.1, -7.9)).scale = Vector3(1, 0.45, 0.12)

func _desk() -> void:
	var top := Kit.mat(Color("7b5334"), {"grain": 1.0, "gloss": 0.06})
	for i in 4:
		kit.box(Vector3(26.0, 0.6, 2.72), 0.07).put(self, top, Vector3(0, -0.3, -3.6 + i * 2.75))
	kit.box(Vector3(26.4, 0.9, 0.35), 0.08).put(self, Kit.mat(Color("5c3c27"), {"grain": 0.8}), Vector3(0, -0.45, 6.2))
	for x in [-12.0, 12.0]:
		kit.box(Vector3(0.9, 7.4, 9.5), 0.08).put(self, Kit.mat(Color("5c3c27"), {"grain": 0.8}), Vector3(x, -4.4, 0.6))

func _board() -> void:
	board = _node(self, Vector3(0, 0.0, -2.5), Vector3(-9, 0, 0))
	var body := Kit.mat(TEAL)
	kit.box(Vector3(10.8, 6.5, 2.2), 0.16).put(board, body, Vector3(0, 3.25, -1.2))
	kit.box(Vector3(10.2, 5.9, 0.16), 0.05).put(board, Kit.mat(CREAM), Vector3(0, 3.25, -0.08))
	kit.box(Vector3(9.8, 2.5, 0.06), 0.02).put(board, Kit.mat(Color("2c3f40")), Vector3(0, 4.78, 0.02))
	for x in [-4.9, 4.9]:
		for y in [0.5, 6.0]:
			kit.cyl(0.11, 0.09, 8, Vector3.ZERO, Basis(Vector3.RIGHT, PI / 2)).put(board, Kit.mat(BRASS, {"gloss": 0.5}), Vector3(x, y, 0.0))
	_text(board, "HOLLOW RIDGE RELAY   -   STATION 9", Vector3(0, 6.27, -0.09 + 0.12), 0.24, Color("efe0b8"))
	var face := Basis(Vector3.RIGHT, PI / 2)
	for i in 4:
		var x: float = LINE_X[i]
		kit.ring(0.52, 0.14, 0.2, 20, Vector3.ZERO, face).put(board, Kit.mat(BRASS, {"gloss": 0.6}), Vector3(x, 5.25, 0.04))
		var lm := Kit.mat(Color("5a2a1c"), {"ink": false, "glow_col": Color("ff8a2a")})
		kit.lathe([Vector2(0.4, 0), Vector2(0.36, 0.16), Vector2(0.22, 0.3), Vector2(0, 0.34)], 18, Vector3.ZERO, face).put(board, lm, Vector3(x, 5.25, 0.05))
		lamps.append(lm)
		_text(board, "LINE %d" % (i + 1), Vector3(x + 0.0, 5.93, 0.06), 0.26, Color("efe0b8"))
		kit.ring(0.34, 0.12, 0.14, 16, Vector3.ZERO, face).put(board, Kit.mat(BRASS), Vector3(x, REST_Y, 0.04))
		kit.ring(0.2, 0.08, 0.12, 12, Vector3.ZERO, face).put(board, Kit.mat(DARK), Vector3(x, GROMMET_Y, 0.02))
		var pn := _node(board, Vector3(x, REST_Y, 0.1))
		var pcol: Color = [Color("c4452f"), Color("d9a12e"), Color("3f8f7a"), Color("5b77b8")][i]
		kit.lathe([Vector2(0, -0.3), Vector2(0.1, -0.3), Vector2(0.13, 0), Vector2(0.24, 0.02), Vector2(0.24, 0.16), Vector2(0.17, 0.2)], 14, Vector3.ZERO, face).put(pn, Kit.mat(BRASS, {"gloss": 0.7}))
		kit.lathe([Vector2(0.2, 0.18), Vector2(0.25, 0.26), Vector2(0.25, 0.8), Vector2(0.15, 0.98), Vector2(0, 1.0)], 14, Vector3.ZERO, face).put(pn, Kit.mat(pcol))
		plugs.append(pn)
		plug_pos.append(pn.position)
		var cm := MeshInstance3D.new()
		cm.material_override = Kit.mat(pcol.darkened(0.25))
		board.add_child(cm)
		cable_mesh.append(cm)
		cable_key.append(Vector3.INF)
		_pick("line%d" % i, board, AABB(Vector3(x - 0.95, 3.3, -0.1), Vector3(1.9, 2.95, 1.1)), "Line %d" % (i + 1))
	for j in 5:
		var x: float = JACK_X[j]
		var col: Color = Paper.TOWER_COL[j]
		kit.box(Vector3(1.8, 1.95, 0.08), 0.04).put(board, Kit.mat(col), Vector3(x, 1.3, 0.03))
		var jm := Kit.mat(BRASS, {"gloss": 0.7, "glow_col": Color("ffd27a")})
		kit.ring(0.42, 0.2, 0.2, 20, Vector3.ZERO, face).put(board, jm, Vector3(x, JACK_Y, 0.05))
		kit.cyl(0.22, 0.05, 14, Vector3.ZERO, face, 0.01).put(board, Kit.mat(Color("0c0a10"), {"ink": false}), Vector3(x, JACK_Y, 0.05))
		jack_mats.append(jm)
		var nm: String = sim.world.data.towers[j]
		_text(board, str(j + 1) if j < 4 else "YOU", Vector3(x - 0.62 if j < 4 else x, 2.1 if j < 4 else 2.12, 0.09), 0.32 if j < 4 else 0.2, Color("fbf3dc"))
		_text(board, nm.replace(" ", "\n") if j != 3 else nm, Vector3(x, 0.72, 0.09), 0.25, Color("fbf3dc")).line_spacing = -14
		var ice: MeshInstance3D = kit.lathe([Vector2(0.75, 0), Vector2(0.62, 0.12), Vector2(0.35, 0.3), Vector2(0, 0.36)], 9, Vector3.ZERO, face).put(board, Kit.mat(Color("bfe4ff"), {"glow_col": Color("7fc4ff"), "glow": 0.25, "gloss": 0.8}), Vector3(x, JACK_Y, 0.08))
		ice.visible = false
		jack_ice.append(ice)
		_pick("jack%d" % j, board, AABB(Vector3(x - 0.95, 0.25, -0.1), Vector3(1.9, 2.1, 0.7)), nm.capitalize())
	red_mat = Kit.mat(Color("4a1512"), {"glow_col": Color("ff2a18")})
	kit.lathe([Vector2(0.4, 0), Vector2(0.38, 0.35), Vector2(0.2, 0.55), Vector2(0, 0.6)], 14).put(self, red_mat, Vector3(-3.0, 12.6, -6.3))

func _rack() -> void:
	var r := _node(self, Vector3(-8.3, 0, -2.3), Vector3(0, 9, 0))
	kit.box(Vector3(5.0, 8.7, 2.6), 0.14).put(r, Kit.mat(Color("4a4650")), Vector3(0, 4.35, -1.4))
	# receiver
	kit.box(Vector3(4.7, 1.65, 0.14), 0.05).put(r, Kit.mat(Color("8a3f2c")), Vector3(0, 0.95, -0.05))
	kit.box(Vector3(2.9, 0.62, 0.1), 0.03).put(r, Kit.mat(Color("f0d9a0"), {"glow_col": Color("ffb860"), "glow": 0.25}), Vector3(-0.6, 1.15, 0.03))
	for k in 11:
		kit.box(Vector3(0.03, 0.2 if k % 2 == 0 else 0.12, 0.02), 0.0).put(r, Kit.mat(DARK, {"ink": false}), Vector3(-1.9 + k * 0.26, 1.34, 0.09))
	for k in 6:
		_text(r, str(50 + k * 10), Vector3(-1.9 + k * 0.52, 1.13, 0.1), 0.15, DARK)
	dial_mark = kit.box(Vector3(0.05, 0.6, 0.04), 0.0).put(r, Kit.mat(Color("d8261a"), {"ink": false, "glow_col": Color("ff3020"), "glow": 0.5}), Vector3(-1.0, 1.15, 0.11))
	dial_label = _text(r, "74.0", Vector3(-0.6, 0.52, 0.05), 0.3, Color("ffd890"), Vector3.ZERO, true)
	dial_knob = _node(r, Vector3(1.65, 0.95, 0.02))
	var face := Basis(Vector3.RIGHT, PI / 2)
	kit.lathe([Vector2(0.55, 0), Vector2(0.55, 0.2), Vector2(0.42, 0.28), Vector2(0.4, 0.55), Vector2(0, 0.58)], 18, Vector3.ZERO, face).put(dial_knob, Kit.mat(DARK, {"gloss": 0.3}))
	kit.box(Vector3(0.07, 0.36, 0.05), 0.01).put(dial_knob, Kit.mat(CREAM, {"ink": false}), Vector3(0, 0.2, 0.59))
	_pick("dial", r, AABB(Vector3(-2.3, 0.1, -0.1), Vector3(4.6, 1.7, 0.8)), "Receiver dial (drag)")
	# oscilloscope
	kit.box(Vector3(4.7, 3.3, 0.14), 0.05).put(r, Kit.mat(CREAM.darkened(0.12)), Vector3(0, 3.55, -0.05))
	kit.box(Vector3(4.1, 2.85, 0.2), 0.14).put(r, Kit.mat(DARK), Vector3(0.18, 3.6, 0.0))
	scope_mat = _screen(r, "res://shaders/scope.gdshader", Vector2(3.8, 2.55), Vector3(0.18, 3.6, 0.12))
	for q in [["VOICE", 4.37], ["PULSE", 3.47], ["WIND", 2.71]]:
		_text(r, q[0], Vector3(-2.14, q[1], 0.05), 0.19, DARK, Vector3(0, 0, 90))
	_pick("scope", r, AABB(Vector3(-2.3, 1.95, -0.1), Vector3(4.6, 3.2, 0.5)), "Oscilloscope")
	# radar
	kit.box(Vector3(4.7, 3.1, 0.14), 0.05).put(r, Kit.mat(TEAL.lightened(0.08)), Vector3(0, 6.95, -0.05))
	kit.box(Vector3(3.9, 2.55, 0.2), 0.14).put(r, Kit.mat(DARK), Vector3(0.15, 6.85, 0.0))
	radar_mat = _screen(r, "res://shaders/radar.gdshader", Vector2(3.6, 2.25), Vector3(0.15, 6.85, 0.12))
	for k in 4:
		_text(r, "ABCD"[k], Vector3(0.15 - 1.35 + k * 0.9, 8.27, 0.05), 0.26, Color("f4e4b8"))
	for k in 3:
		_text(r, str(k + 1), Vector3(-2.05, 7.6 - k * 0.75, 0.05), 0.26, Color("f4e4b8"))
	_pick("radar", r, AABB(Vector3(-2.3, 5.4, -0.1), Vector3(4.6, 3.1, 0.5)), "Weather radar")

func _tape() -> void:
	var r := _node(self, Vector3(9.0, 0, -2.3), Vector3(0, -9, 0))
	kit.box(Vector3(5.2, 5.8, 2.2), 0.16).put(r, Kit.mat(Color("6a4a34"), {"grain": 0.6}), Vector3(0, 2.9, -1.2))
	kit.box(Vector3(4.8, 5.4, 0.14), 0.06).put(r, Kit.mat(Color("b9b3a6")), Vector3(0, 2.9, -0.06))
	var face := Basis(Vector3.RIGHT, PI / 2)
	for k in 2:
		var n := _node(r, Vector3(-1.2 + k * 2.4, 4.2, 0.03))
		kit.cyl(0.62 if k == 0 else 0.8, 0.16, 24, Vector3.ZERO, face).put(n, Kit.mat(Color("3c2418")))
		kit.ring(1.05, 0.12, 0.2, 28, Vector3.ZERO, face).put(n, Kit.mat(Color("d6d0c0"), {"gloss": 0.5}))
		for a in 3:
			kit.box(Vector3(0.3, 1.0, 0.12), 0.03).put(n, Kit.mat(Color("d6d0c0"), {"gloss": 0.5}), Vector3(sin(TAU * a / 3.0) * 0.55, cos(TAU * a / 3.0) * 0.55, 0.15), Vector3(0, 0, -120.0 * a))
		kit.cyl(0.2, 0.32, 12, Vector3.ZERO, face).put(n, Kit.mat(DARK))
		reels.append(n)
	kit.box(Vector3(1.5, 0.75, 0.4), 0.08).put(r, Kit.mat(DARK, {"gloss": 0.3}), Vector3(0, 2.62, 0.1))
	_text(r, "REEL 9-B", Vector3(0, 2.62, 0.32), 0.2, CREAM)
	rec_mat = Kit.mat(Color("a92a20"), {"glow_col": Color("ff3322")})
	play_mat = Kit.mat(Color("dcd0b0"), {"glow_col": Color("ffcf70")})
	var b1 := _node(r, Vector3(-1.15, 1.15, 0.0))
	kit.box(Vector3(1.9, 1.15, 0.42), 0.1).put(b1, rec_mat)
	_text(b1, "REC", Vector3(0, 0, 0.23), 0.4, Color("fff0d8"))
	var b2 := _node(r, Vector3(1.15, 1.15, 0.0))
	kit.box(Vector3(1.9, 1.15, 0.42), 0.1).put(b2, play_mat)
	_text(b2, "PLAY\nHALF SPEED", Vector3(0, 0, 0.23), 0.24, DARK)
	mic_mats["rec_node"] = b1
	mic_mats["play_node"] = b2
	_pick("rec", b1, AABB(Vector3(-1.05, -0.65, -0.2), Vector3(2.1, 1.3, 0.6)), "Record this caller")
	_pick("play", b2, AABB(Vector3(-1.05, -0.65, -0.2), Vector3(2.1, 1.3, 0.6)), "Play back at half speed")
	_pick("tape", r, AABB(Vector3(-2.4, 2.0, -0.1), Vector3(4.8, 3.6, 0.4)), "Tape recorder")

func _papers() -> void:
	for k in ["ledger", "map"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(1000, 1160) if k == "ledger" else Vector2i(1200, 900)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.disable_3d = true
		var c := Paper.new()
		c.kind = k
		c.sim = sim
		c.size = Vector2(vp.size)
		vp.add_child(c)
		add_child(vp)
		paper_vp[k] = vp
		paper_ctl[k] = c
	var a := _node(self, Vector3(-7.5, 0.0, 2.9), Vector3(0, 5, 0))
	kit.box(Vector3(5.1, 0.3, 5.3), 0.08).put(a, Kit.mat(Color("5a2a26")), Vector3(0, 0.15, 0))
	_sheet(a, "ledger", Vector2(4.5, 5.0), Vector3(0.1, 0.33, 0))
	kit.cyl(0.08, 2.2, 8, Vector3.ZERO, Basis(Vector3.BACK, PI / 2)).put(a, Kit.mat(Color("e0b040")), Vector3(3.9, 0.1, 1.0), Vector3(0, 62, 0))
	_pick("ledger", a, AABB(Vector3(-2.6, 0, -2.7), Vector3(5.2, 0.6, 5.4)), "Station ledger")
	var b := _node(self, Vector3(6.9, 0.0, 3.0), Vector3(0, -4, 0))
	_sheet(b, "map", Vector2(6.3, 4.75), Vector3(0, 0.05, 0))
	for p in [Vector3(-2.95, 0.1, -2.15), Vector3(2.95, 0.1, -2.15)]:
		kit.cyl(0.16, 0.12, 10).put(b, Kit.mat(Color("b8483c")), p)
	_pick("map", b, AABB(Vector3(-3.2, -0.05, -2.45), Vector3(6.4, 0.4, 4.9)), "Sector map")

func _sheet(parent: Node3D, k: String, s: Vector2, pos: Vector3) -> void:
	var x := s.x / 2
	var z := s.y / 2
	kit.quad(Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z), Vector3.UP)
	kit.put(parent, Kit.mat(Color(0.80, 0.78, 0.76), {"tex": paper_vp[k].get_texture(), "ink": false}), pos)

func _small_things() -> void:
	# desk lamp
	var lp := _node(self, Vector3(5.75, 0, -1.3))
	kit.cyl(0.75, 0.22, 20).put(lp, Kit.mat(BRASS, {"gloss": 0.5}))
	kit.tube(PackedVector3Array([Vector3(0, 0.2, 0), Vector3(0, 3.0, -0.25), Vector3(0, 5.4, -0.25), Vector3(0, 6.6, 0.1), Vector3(0, 7.0, 0.7)]), 0.09).put(lp, Kit.mat(BRASS, {"gloss": 0.5}))
	lamp_shade_mat = Kit.mat(Color("2f6a4a"), {"glow_col": Color("ffb050"), "gloss": 0.3})
	kit.lathe([Vector2(1.35, 0), Vector2(1.05, 0.65), Vector2(0.42, 1.0), Vector2(0.2, 1.25), Vector2(0, 1.28)], 22).put(lp, lamp_shade_mat, Vector3(0, 6.2, 0.9), Vector3(12, 0, 0))
	bulb_mat = Kit.mat(Color("fff0c0"), {"ink": false, "glow_col": Color("ffcf80"), "glow": 3.0})
	kit.lathe([Vector2(0, -0.32), Vector2(0.24, -0.22), Vector2(0.32, 0), Vector2(0.2, 0.3)], 12).put(lp, bulb_mat, Vector3(0, 6.35, 0.95))
	# disconnect lever
	var lv := _node(self, Vector3(3.15, 0, 3.7), Vector3(0, -6, 0))
	kit.box(Vector3(1.35, 0.55, 2.0), 0.1).put(lv, Kit.mat(Color("38343c")), Vector3(0, 0.27, 0))
	kit.box(Vector3(0.3, 0.1, 1.5), 0.02).put(lv, Kit.mat(Color("0c0a10")), Vector3(0, 0.57, 0))
	lever = _node(lv, Vector3(0, 0.45, 0.0))
	kit.cyl(0.1, 1.7, 10).put(lever, Kit.mat(Color("c8c4bc"), {"gloss": 0.6}))
	kit.lathe([Vector2(0.0, 0.0), Vector2(0.3, 0.12), Vector2(0.42, 0.45), Vector2(0.3, 0.78), Vector2(0, 0.9)], 16).put(lever, Kit.mat(Color("cf2a1e"), {"gloss": 0.6}), Vector3(0, 1.5, 0))
	_text(lv, "DISCONNECT", Vector3(0, 0.3, 1.02), 0.2, Color("ff9a80"))
	_pick("lever", lv, AABB(Vector3(-0.75, 0, -1.4), Vector3(1.5, 2.9, 2.5)), "Cut the line")
	# microphone and the two things you can say
	var mc := _node(self, Vector3(-0.9, 0, 3.9), Vector3(0, 3, 0))
	kit.box(Vector3(4.3, 0.5, 1.7), 0.12).put(mc, Kit.mat(Color("4c5a50")), Vector3(0, 0.25, 0))
	for k in 2:
		var nm: String = ["again", "see"][k]
		var m := Kit.mat([Color("d9a441"), Color("5f8fa8")][k], {"glow_col": Color("ffd890")})
		var b := _node(mc, Vector3(-1.02 + k * 2.04, 0.55, 0.05))
		kit.box(Vector3(1.85, 0.3, 1.2), 0.1).put(b, m)
		_text(b, ["SAY\nAGAIN?", "WHAT DO\nYOU SEE?"][k], Vector3(0, 0.17, 0), 0.29, DARK, Vector3(-90, 0, 0)).line_spacing = -10
		mic_mats[nm] = m
		mic_mats[nm + "_node"] = b
		_pick(nm, b, AABB(Vector3(-0.95, -0.2, -0.65), Vector3(1.9, 0.5, 1.3)), ["Ask them to say it again", "Ask what they can see"][k])
	kit.tube(PackedVector3Array([Vector3(-1.95, 0.4, -0.6), Vector3(-2.0, 1.2, -0.9), Vector3(-1.85, 1.9, -0.75), Vector3(-1.5, 2.15, -0.4)]), 0.08).put(mc, Kit.mat(Color("9a968e")))
	kit.lathe([Vector2(0, 0), Vector2(0.24, 0.08), Vector2(0.27, 0.5), Vector2(0.17, 0.68), Vector2(0, 0.72)], 14).put(mc, Kit.mat(Color("c0bab0"), {"gloss": 0.6}), Vector3(-1.62, 2.05, -0.5), Vector3(60, 25, 0))
	# compass
	compass = _node(self, Vector3(0.75, 0, 1.35))
	kit.lathe([Vector2(0, 0), Vector2(0.95, 0), Vector2(1.05, 0.12), Vector2(1.05, 0.45), Vector2(0.92, 0.52), Vector2(0.9, 0.36), Vector2(0, 0.36)], 26).put(compass, Kit.mat(BRASS, {"gloss": 0.6}))
	kit.cyl(0.88, 0.02, 24, Vector3.ZERO, Basis.IDENTITY, 0.0).put(compass, Kit.mat(Color("f3e8cc"), {"ink": false}), Vector3(0, 0.36, 0))
	for k in 4:
		var a := TAU * k / 4.0
		_text(compass, "NESW"[k], Vector3(sin(a) * 0.64, 0.4, -cos(a) * 0.64), 0.28, Color("a8281c") if k == 0 else DARK, Vector3(-90, 0, 0))
	needle = _node(compass, Vector3(0, 0.44, 0))
	for sg in [-1.0, 1.0]:
		kit.tri(Vector3(-0.1, 0, 0), Vector3(0.1, 0, 0), Vector3(0, 0, sg * 0.72), Vector3.UP, Vector3.UP, Vector3.UP)
		kit.put(needle, Kit.mat(Color("d02a1c") if sg < 0 else Color("39455a"), {"ink": false, "glow_col": Color("d02a1c"), "glow": 0.15 if sg < 0 else 0.0}))
	kit.cyl(0.07, 0.08, 8).put(needle, Kit.mat(BRASS, {"ink": false}))
	_pick("compass", compass, AABB(Vector3(-1.05, 0, -1.05), Vector3(2.1, 0.6, 2.1)), "Compass")
	# power console: dish, heater, fuel, temperature
	var pc := _node(self, Vector3(-2.6, 0, 1.15), Vector3(0, 4, 0))
	kit.box(Vector3(4.6, 0.75, 1.9), 0.12).put(pc, Kit.mat(Color("7a7468")), Vector3(0, 0.36, 0))
	for k in 2:
		var nm: String = ["dish", "heater"][k]
		var x := -1.65 + k * 1.05
		kit.cyl(0.3, 0.12, 14).put(pc, Kit.mat(DARK), Vector3(x, 0.72, 0.1))
		var tg := _node(pc, Vector3(x, 0.78, 0.1))
		kit.lathe([Vector2(0.11, 0), Vector2(0.15, 0.62), Vector2(0.1, 0.78), Vector2(0, 0.8)], 10).put(tg, Kit.mat(Color("e4dcc8"), {"gloss": 0.5}))
		toggles[nm] = tg
		var tm := Kit.mat(Color("3a3024"), {"glow_col": [Color("6fd0ff"), Color("ff8a3a")][k]})
		kit.lathe([Vector2(0.13, 0), Vector2(0.1, 0.12), Vector2(0, 0.15)], 10).put(pc, tm, Vector3(x, 0.72, -0.62))
		tog_mats[nm] = tm
		_text(pc, nm.to_upper(), Vector3(x, 0.745, 0.72), 0.23, DARK, Vector3(-90, 0, 0))
		_pick(nm, pc, AABB(Vector3(x - 0.52, 0.3, -0.95), Vector3(1.04, 1.35, 1.9)), ["Radio dish: clear calls, cold room", "Space heater"][k])
	for k in 2:
		var x := 0.62 + k * 1.22
		kit.ring(0.6, 0.09, 0.14, 22).put(pc, Kit.mat(BRASS, {"gloss": 0.5}), Vector3(x, 0.72, -0.05))
		kit.cyl(0.54, 0.02, 20, Vector3.ZERO, Basis.IDENTITY, 0.0).put(pc, Kit.mat(Color("f3e8cc"), {"ink": false}), Vector3(x, 0.74, -0.05))
		for q in 5:
			var a := deg_to_rad(-110.0 + 55.0 * q)
			var hot := (k == 0 and q == 0) or (k == 1 and q <= 1)
			kit.box(Vector3(0.06, 0.02, 0.14), 0.0).put(pc, Kit.mat(Color("c02a1c") if hot else DARK, {"ink": false}), Vector3(x + sin(a) * 0.42, 0.77, -0.05 - cos(a) * 0.42), Vector3(0, -rad_to_deg(a), 0))
		_text(pc, ["FUEL", "TEMP"][k], Vector3(x, 0.77, 0.2), 0.17, DARK, Vector3(-90, 0, 0))
		var g := _node(pc, Vector3(x, 0.79, -0.05))
		kit.box(Vector3(0.05, 0.02, 0.44), 0.0).put(g, Kit.mat(Color("c02a1c"), {"ink": false}), Vector3(0, 0, -0.18))
		if k == 0: gauge_fuel = g
		else: gauge_temp = g
	# mug
	var mg := _node(self, Vector3(11.4, 0, 0.6))
	kit.lathe([Vector2(0, 0), Vector2(0.5, 0), Vector2(0.55, 0.1), Vector2(0.55, 1.1), Vector2(0.47, 1.1), Vector2(0.45, 0.8), Vector2(0, 0.8)], 18).put(mg, Kit.mat(Color("d8d2c4")))
	kit.tube(PackedVector3Array([Vector3(0.5, 0.9, 0), Vector3(0.9, 0.85, 0), Vector3(0.95, 0.45, 0), Vector3(0.52, 0.25, 0)]), 0.08).put(mg, Kit.mat(Color("d8d2c4")))
	_text(mg, "9", Vector3(0, 0.55, 0.57), 0.6, Color("9a3528"))
	# clock on the back wall
	var ck := _node(self, Vector3(9.9, 9.7, -6.85))
	var face := Basis(Vector3.RIGHT, PI / 2)
	kit.cyl(1.5, 0.3, 30, Vector3.ZERO, face, 0.08).put(ck, Kit.mat(Color("38302e")))
	kit.cyl(1.28, 0.02, 30, Vector3.ZERO, face, 0.0).put(ck, Kit.mat(Color("f0e6cc"), {"ink": false}), Vector3(0, 0, 0.3))
	for q in 12:
		var a := TAU * q / 12.0
		_text(ck, str(12 if q == 0 else q), Vector3(sin(a) * 1.02, cos(a) * 1.02, 0.34), 0.3, DARK)
	hand_h = _node(ck, Vector3(0, 0, 0.36))
	kit.box(Vector3(0.12, 0.7, 0.03), 0.0).put(hand_h, Kit.mat(DARK, {"ink": false}), Vector3(0, 0.28, 0))
	hand_m = _node(ck, Vector3(0, 0, 0.4))
	kit.box(Vector3(0.07, 1.05, 0.03), 0.0).put(hand_m, Kit.mat(DARK, {"ink": false}), Vector3(0, 0.42, 0))
	_pick("clock", ck, AABB(Vector3(-1.5, -1.5, 0), Vector3(3, 3, 0.5)), "Dawn is at six")
	# calendar left of the window
	var cal := _node(self, Vector3(-9.6, 10.6, -6.9))
	kit.box(Vector3(2.4, 2.6, 0.08), 0.02).put(cal, Kit.mat(Color("e8dcc0")))
	kit.box(Vector3(2.4, 0.7, 0.1), 0.02).put(cal, Kit.mat(Color("9a3528")), Vector3(0, 0.95, 0.01))
	_text(cal, "JAN 1975", Vector3(0, 0.95, 0.08), 0.36, Color("f8ecd0"))
	for q in 28:
		kit.box(Vector3(0.17, 0.17, 0.02), 0.0).put(cal, Kit.mat(Color("8a7f70") if q > 11 else Color("b8483c"), {"ink": false}), Vector3(-0.9 + (q % 7) * 0.3, 0.32 - int(q / 7.0) * 0.36, 0.05))

func _left_wall() -> void:
	var w := _node(self, Vector3(-13.9, 0, 1.2), Vector3(0, 90, 0))
	kit.box(Vector3(6.4, 6.2, 0.7), 0.12).put(w, Kit.mat(Color("5c6a66")), Vector3(0, 6.4, 0.3))
	kit.box(Vector3(5.8, 5.6, 0.12), 0.05).put(w, Kit.mat(Color("2b3233")), Vector3(0, 6.4, 0.68))
	_text(w, "BREAKERS", Vector3(0, 8.8, 0.76), 0.42, Color("f0c24a"))
	var i := 0
	for nm in ["main", "heater", "dish", "lights"]:
		var x := -2.1 + i * 1.4
		kit.box(Vector3(1.05, 2.5, 0.1), 0.04).put(w, Kit.mat(CREAM), Vector3(x, 6.6, 0.75))
		var b := _node(w, Vector3(x, 6.6, 0.8))
		kit.box(Vector3(0.5, 1.0, 0.8), 0.1).put(b, Kit.mat(Color("b8301f") if nm == "main" else Color("25222a"), {"gloss": 0.3}), Vector3(0, 0, 0.3))
		breakers[nm] = b
		var lm := Kit.mat(Color("2a3a2a"), {"glow_col": Color("5aff6a")})
		kit.lathe([Vector2(0.17, 0), Vector2(0.13, 0.12), Vector2(0, 0.16)], 12, Vector3.ZERO, Basis(Vector3.RIGHT, PI / 2)).put(w, lm, Vector3(x, 8.15, 0.75))
		breaker_lamps[nm] = lm
		_text(w, nm.to_upper(), Vector3(x, 5.05, 0.76), 0.3, Color("f4e8cc"))
		_pick("br_" + nm, w, AABB(Vector3(x - 0.65, 4.8, 0.5), Vector3(1.3, 3.6, 1.2)), nm.capitalize() + " breaker")
		i += 1
	_text(w, "SPARE FUSES", Vector3(-1.75, 4.2, 0.76), 0.22, Color("c8c0ac"))
	for k in 6:
		var f := _node(w, Vector3(-0.4 + k * 0.5, 4.2, 0.85))
		kit.cyl(0.13, 0.6, 10, Vector3(0, -0.3, 0)).put(f, Kit.mat(Color("e6d9b0"), {"glow_col": Color("ffcf70"), "glow": 0.2}))
		kit.cyl(0.15, 0.13, 10, Vector3(0, 0.22, 0)).put(f, Kit.mat(BRASS))
		kit.cyl(0.15, 0.13, 10, Vector3(0, -0.35, 0)).put(f, Kit.mat(BRASS))
		fuse_nodes.append(f)
	# conduit and heater
	kit.tube(PackedVector3Array([Vector3(2.4, 9.4, 0.3), Vector3(2.4, 14, 0.3)]), 0.18).put(w, Kit.mat(Color("6a6660")))
	var h := _node(self, Vector3(-11.6, -7.9, 5.2), Vector3(0, 62, 0))
	kit.box(Vector3(5.0, 4.2, 1.6), 0.2).put(h, Kit.mat(Color("8c4a30")), Vector3(0, 2.4, 0))
	kit.box(Vector3(4.3, 3.0, 0.2), 0.05).put(h, Kit.mat(Color("1c1418")), Vector3(0, 2.5, 0.75))
	coil_mat = Kit.mat(Color("5a2418"), {"ink": false, "glow_col": Color("ff5a1c")})
	for k in 4:
		kit.cyl(0.13, 3.9, 8, Vector3.ZERO, Basis(Vector3.BACK, PI / 2)).put(h, coil_mat, Vector3(1.95, 1.45 + k * 0.7, 0.9))
	for k in 7:
		kit.box(Vector3(0.08, 3.1, 0.08), 0.0).put(h, Kit.mat(Color("b0aaa0")), Vector3(-1.95 + k * 0.65, 2.5, 1.08))

func _right_wall() -> void:
	var w := _node(self, Vector3(14.9, 0, 2.2), Vector3(0, -90, 0))
	var fr := Kit.mat(Color("6d4d36"), {"grain": 0.6})
	for x in [-3.5, 3.5]:
		kit.box(Vector3(0.9, 17.5, 0.8), 0.1).put(w, fr, Vector3(x, 0.8, 0.2))
	kit.box(Vector3(7.9, 0.9, 0.8), 0.1).put(w, fr, Vector3(0, 9.6, 0.2))
	gap_mat = Kit.mat(Color("20304a"), {"ink": false, "glow_col": Color("7fb0ff"), "glow": 0.7})
	kit.box(Vector3(6.4, 0.45, 0.1), 0.0).put(w, gap_mat, Vector3(0, -7.6, 0.2))
	door = _node(w, Vector3(-3.0, 0, 0.15))
	door_mat = Kit.mat(Color("6e3f2e"), {"grain": 0.9})
	for k in 5:
		kit.box(Vector3(1.24, 16.4, 0.4), 0.07).put(door, door_mat, Vector3(0.6 + k * 1.22, 0.9, 0.1))
	for y in [-5.0, 2.2]:
		kit.box(Vector3(6.2, 1.0, 0.25), 0.08).put(door, door_mat, Vector3(3.05, y, 0.4))
	kit.box(Vector3(3.0, 3.0, 0.3), 0.1).put(door, fr, Vector3(3.05, 5.6, 0.35))
	var pane := Kit.mat(Color("16264a"), {"ink": false, "glow_col": Color("3a62b0"), "glow": 0.35, "frost": 0.55})
	kit.box(Vector3(2.4, 2.4, 0.1), 0.0).put(door, pane, Vector3(3.05, 5.6, 0.52))
	kit.box(Vector3(2.4, 0.16, 0.1), 0.0).put(door, fr, Vector3(3.05, 5.6, 0.6))
	kit.box(Vector3(0.16, 2.4, 0.1), 0.0).put(door, fr, Vector3(3.05, 5.6, 0.6))
	kit.lathe([Vector2(0.4, 0), Vector2(0.3, 0.1), Vector2(0.14, 0.3), Vector2(0.4, 0.5), Vector2(0.38, 0.75), Vector2(0, 0.85)], 14, Vector3.ZERO, Basis(Vector3.RIGHT, PI / 2)).put(door, Kit.mat(BRASS, {"gloss": 0.6}), Vector3(5.5, 0.6, 0.35))
	kit.box(Vector3(2.2, 0.35, 0.3), 0.06).put(door, Kit.mat(Color("4a4a52"), {"gloss": 0.4}), Vector3(5.4, 3.6, 0.5))
	# flare box on the wall beside it
	var fb := _node(w, Vector3(5.9, 4.4, 0.4))
	kit.box(Vector3(2.6, 3.4, 0.6), 0.1).put(fb, Kit.mat(Color("b03a22")))
	kit.box(Vector3(2.1, 2.2, 0.1), 0.04).put(fb, Kit.mat(Color("3a1410")), Vector3(0, -0.2, 0.3))
	_text(fb, "FLARES", Vector3(0, 1.3, 0.34), 0.42, Color("ffe6c0"))
	for k in 3:
		var f := _node(fb, Vector3(-0.6 + k * 0.6, -0.2, 0.5))
		kit.cyl(0.2, 1.6, 12, Vector3(0, -0.8, 0)).put(f, Kit.mat(Color("e0402a"), {"glow_col": Color("ff5030"), "glow": 0.15}))
		kit.cyl(0.22, 0.3, 12, Vector3(0, 0.65, 0)).put(f, Kit.mat(CREAM))
		flare_nodes.append(f)
	_pick("flare", fb, AABB(Vector3(-1.4, -1.8, -0.3), Vector3(2.8, 3.6, 1.1)), "Light a flare")
	# a coat that is not yours
	var ct := _node(w, Vector3(-6.0, 7.2, 0.4))
	kit.box(Vector3(2.4, 0.3, 0.3), 0.05).put(ct, fr, Vector3(0, 1.0, 0))
	kit.lathe([Vector2(1.5, -7.0), Vector2(1.35, -4.5), Vector2(1.05, -1.0), Vector2(0.45, 0.3), Vector2(0.25, 0.7), Vector2(0, 0.72)], 9).put(ct, Kit.mat(Color("39506a")), Vector3(0, 0, 0.5)).scale = Vector3(1, 1, 0.5)
	_text(ct, "H. MERCER", Vector3(0, 1.0, 0.17), 0.24, Color("e8dcc0"))

# ------------------------------------------------------------------ picking

func pick_at(screen: Vector2) -> Dictionary:
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	var best := {}
	var bd := 1e9
	for p in picks:
		var inv: Transform3D = (p.node as Node3D).global_transform.affine_inverse()
		var hit = (p.box as AABB).intersects_ray(inv * o, inv.basis * d)
		if hit != null:
			var dist: float = (p.node.global_transform * (hit as Vector3)).distance_to(o)
			if dist < bd:
				bd = dist
				best = p
	return best

func pick_center(n: String) -> Vector2:
	for p in picks:
		if p.name == n:
			var b: AABB = p.box
			var c := b.get_center()
			if n.begins_with("line"):
				c = Vector3(c.x, 5.25, 0.3)
			elif n.begins_with("jack"):
				c = Vector3(c.x, JACK_Y, 0.2)
			return cam.unproject_position(p.node.global_transform * c)
	return Vector2.ZERO

func plug_screen(i: int) -> Vector2:
	return cam.unproject_position(board.global_transform * (plug_pos[i] + Vector3(0, 0, 0.6)))

func drag_to(screen: Vector2) -> void:
	var inv := board.global_transform.affine_inverse()
	var o := inv * cam.project_ray_origin(screen)
	var d := inv.basis * cam.project_ray_normal(screen)
	var k := (0.75 - o.z) / d.z if absf(d.z) > 1e-4 else 0.0
	var p := o + d * k
	drag_at = Vector3(clampf(p.x, -5.6, 5.6), clampf(p.y, 0.2, 6.4), 0.75)

# ------------------------------------------------------------------ per-frame

func go(v: String, speed := 6.0) -> void:
	view = v
	cam_speed = speed

func snap(v: String) -> void:
	view = v
	var c: Array = tall.get(v, VIEWS[v])
	cam_pos = c[0]
	cam_look = c[1]
	cam_fov = c[2]

func refresh_papers() -> void:
	for k in paper_vp:
		paper_ctl[k].queue_redraw()
		paper_vp[k].render_target_update_mode = SubViewport.UPDATE_ONCE

func press(n: String) -> void:
	pressed[n] = 0.16

func bump(a: float) -> void:
	shake = maxf(shake, a)

func _glow(m: ShaderMaterial, g: float) -> void:
	m.set_shader_parameter("glow", g)

func update(dt: float) -> void:
	time += dt
	for k in pressed.keys():
		pressed[k] -= dt
		if pressed[k] <= 0.0:
			pressed.erase(k)
	_lights(dt)
	_board_update(dt)
	_instruments(dt)
	_camera(dt)

func _lights(dt: float) -> void:
	var on: bool = sim.lights_on() or sim.phase == "title" or sim.phase == "dawn" or sim.phase == "end"
	flicker = maxf(0.0, flicker - dt)
	var want := 1.0 if on else 0.0
	if on and flicker > 0.0:
		want = 0.35 if fmod(time * 13.0, 1.0) < 0.5 else 0.9
	if on:
		want *= 0.97 + 0.03 * sin(time * 9.0)
	lamp_level = move_toward(lamp_level, want, dt * 9.0)
	dawn = move_toward(dawn, 1.0 if sim.phase in ["dawn", "end"] else 0.0, dt * 0.6)
	l_lamp.light_energy = 9.0 * lamp_level
	l_fill.light_energy = 3.0 * lamp_level
	l_door.light_energy = 2.2 * lamp_level
	l_panel.light_energy = 1.8 * lamp_level
	l_fill.light_color = Color("ffa964").lerp(Color("ffc9a8"), dawn)
	l_win.light_color = Color("5f8fe0").lerp(Color("ffb48a"), dawn)
	l_win.light_energy = 3.2 + dawn * 3.5 + (1.0 - lamp_level) * 1.2
	_glow(bulb_mat, 3.0 * lamp_level)
	_glow(lamp_shade_mat, 0.12 * lamp_level)
	var alarm := 1.0 - lamp_level
	var pulse := 0.6 + 0.4 * sin(time * 3.4)
	l_red.light_energy = alarm * pulse * 10.0
	_glow(red_mat, alarm * pulse * 3.0)
	env.ambient_light_energy = 0.42 * (0.45 + 0.55 * lamp_level) + dawn * 0.25
	var ht: float = sim.heat_share()
	l_heat.light_energy = move_toward(l_heat.light_energy, 0.2 + ht * 3.4, dt * 3.0)
	_glow(coil_mat, move_toward(float(coil_mat.get_shader_parameter("glow")), ht * 2.2, dt * 2.0))
	var fl: float = sim.flare_t
	l_flare.light_energy = (9.0 + 3.0 * sin(time * 37.0) + 2.0 * sin(time * 61.0)) * clampf(fl / 1.5, 0.0, 1.0)
	var tint := 0.30 + 0.70 * lamp_level
	for l in labels:
		l[0].modulate = Color(l[1].r * tint, l[1].g * tint, l[1].b * tint)
	figure = move_toward(figure, clampf((sim.presence - 12.0) / 82.0, 0.0, 1.0), dt * 0.12)
	out_mat.set_shader_parameter("time_s", time)
	out_mat.set_shader_parameter("near", figure if sim.phase in ["night", "over"] else 0.0)
	out_mat.set_shader_parameter("dawn", dawn)
	out_mat.set_shader_parameter("flash", clampf(fl / 3.0, 0.0, 1.0))
	out_mat.set_shader_parameter("gust", 1.0 - dawn * 0.75)
	glass_mat.set_shader_parameter("frost", clampf(0.62 - sim.temp / 38.0, 0.18, 0.95))
	door_mat.set_shader_parameter("frost", clampf(0.35 - sim.temp / 40.0 + sim.presence / 200.0, 0.0, 0.75))
	_glow(gap_mat, 0.7 * (1.0 - 0.9 * smoothstep(0.45, 0.8, figure) * (0.7 + 0.3 * sin(time * 1.3))))

func _board_update(dt: float) -> void:
	for i in Rules.LINES:
		var l = sim.lines[i]
		var g := 0.0
		var target := Vector3(LINE_X[i], REST_Y, 0.1)
		if l != null:
			match l.state:
				"ring": g = 2.4 if fmod(time * 1.7 + i * 0.3, 1.0) < 0.55 else 0.15
				"open": g = 2.0 if sim.active == i else (1.3 if fmod(time * 0.8, 1.0) < 0.8 else 0.4)
				"seat", "done": g = 1.6 if l.jack >= 0 else 0.3
			if l.jack >= 0:
				target = Vector3(JACK_X[l.jack], JACK_Y, 0.1)
				if l.state == "seat":              # shaky hands hunting for the hole
					var s: float = sim.shiver()
					target += Vector3(sin(time * 31.0) * 0.28 * s, sin(time * 43.0) * 0.2 * s, 0.35 + 0.3 * s)
		if i == drag_line:
			target = drag_at + Vector3(sin(time * 29.0), cos(time * 37.0), 0) * 0.16 * sim.shiver()
		plug_pos[i] = (plug_pos[i] as Vector3).lerp(target, 1.0 - exp(-dt * (30.0 if i == drag_line else 15.0)))
		plugs[i].position = plug_pos[i]
		_glow(lamps[i], move_toward(float(lamps[i].get_shader_parameter("glow")), g, dt * 22.0))
		if (plug_pos[i] as Vector3).distance_to(cable_key[i]) > 0.004:
			cable_key[i] = plug_pos[i]
			var a := Vector3(LINE_X[i], GROMMET_Y, 0.08)
			var b: Vector3 = plug_pos[i] + Vector3(0, -0.02, 1.0)
			var pts := PackedVector3Array()
			var sag := 0.9 + 0.12 * a.distance_to(b)
			for k in 15:
				var u := k / 14.0
				var p := a.bezier_interpolate(a + Vector3(0, -sag * 0.5, 0.75), b + Vector3(0, -sag, 0.75), b, u)
				pts.append(p)
			cable_mesh[i].mesh = kit.tube(pts, 0.1).build()
	for j in Rules.JACKS:
		jack_ice[j].visible = sim.frozen[j] > 0.0
		if jack_ice[j].visible:
			jack_ice[j].scale = Vector3.ONE * (1.0 - 0.13 * sim.chips[j])
		_glow(jack_mats[j], (0.5 + 0.3 * sin(time * 6.0)) if drag_line >= 0 else 0.0)

func _instruments(dt: float) -> void:
	lever_a = move_toward(lever_a, 62.0 if pressed.has("lever") else -24.0, dt * (900.0 if pressed.has("lever") else 220.0))
	lever.rotation_degrees.x = lever_a
	for n in ["again", "see"]:
		mic_mats[n + "_node"].position.y = 0.43 if pressed.has(n) else 0.55
		_glow(mic_mats[n], 0.28 if sim._can_talk() and not sim.speaking() else 0.0)
	for n in ["rec", "play"]:
		mic_mats[n + "_node"].position.z = -0.12 if pressed.has(n) else 0.0
	_glow(rec_mat, 1.6 if sim.tape.state == "rec" else 0.0)
	_glow(play_mat, 0.9 if sim.tape.state == "play" else (0.22 if sim.tape.state == "ready" else 0.0))
	var sp := {"rec": 5.0, "play": -2.4}.get(sim.tape.state, 0.0) as float
	for r in reels:
		r.rotation.z -= sp * dt
	for n in ["dish", "heater"]:
		var on: bool = sim.dish if n == "dish" else sim.heater
		toggles[n].rotation_degrees.x = lerpf(toggles[n].rotation_degrees.x, -28.0 if on else 28.0, 1.0 - exp(-dt * 22.0))
		_glow(tog_mats[n], 2.2 if (sim.dish_on() if n == "dish" else sim.heater_on()) else 0.0)
	for n in breakers:
		var on: bool = sim.breaker[n] and not sim.blown.get(n, false)
		breakers[n].rotation_degrees.x = lerpf(breakers[n].rotation_degrees.x, -24.0 if on else 24.0, 1.0 - exp(-dt * 24.0))
		var lm: ShaderMaterial = breaker_lamps[n]
		if n == "heater" and sim.crawler > 0.0:
			breakers[n].rotation_degrees.x += randf_range(-7, 7)
			lm.set_shader_parameter("glow_col", Color("ffb020"))
			_glow(lm, 3.0 if fmod(time * 9.0, 1.0) < 0.5 else 0.3)
		else:
			lm.set_shader_parameter("glow_col", Color("5aff6a") if on else Color("ff3a20"))
			_glow(lm, 1.5 if on else (2.6 if fmod(time * 2.0, 1.0) < 0.6 else 0.4))
	for k in fuse_nodes.size():
		fuse_nodes[k].visible = k < sim.fuses
	for k in flare_nodes.size():
		flare_nodes[k].visible = k < sim.flares
	gauge_fuel.rotation_degrees.y = 110.0 - 220.0 * sim.fuel / 100.0
	gauge_temp.rotation_degrees.y = 110.0 - 220.0 * clampf((sim.temp + 15.0) / 45.0, 0.0, 1.0)
	# compass: a sprung needle that a phantom drags away from north
	var pull: float = sim.compass_pull()
	var want := 0.0
	if pull > 0.7:
		needle_v += dt * (34.0 * sin(time * 0.9) + 22.0 * sin(time * 2.3 + 1.0))
	else:
		want = sin(time * 2.1) * pull * 2.4 + sin(time * 5.3) * pull * 1.1
		needle_v += (want - wrapf(needle_a, -PI, PI)) * dt * 26.0
	needle_v *= exp(-dt * (1.6 if pull > 0.7 else 3.4))
	needle_a = wrapf(needle_a, -PI, PI) + needle_v * dt
	needle.rotation.y = needle_a
	var m: float = clampf(sim.clock, 0.0, 1.0) * 6.0
	if sim.phase == "title":
		m = 0.0
	hand_h.rotation.z = -TAU * m / 12.0
	hand_m.rotation.z = -TAU * m
	dial_knob.rotation.z = -(sim.freq - 50.0) / 50.0 * TAU * 1.4
	dial_mark.position.x = -1.9 + (sim.freq - 50.0) / 50.0 * 2.6
	dial_label.text = "%.1f" % sim.freq
	dial_label.modulate = Color("ffd890").lerp(Color("8affa0"), sim.log_signal() if sim.phase == "night" and not sim.logs_found[sim.night - 1] else 0.0)
	# screens
	var pw := 1.0 if sim.gen_on() or sim.phase != "night" else 0.0
	var s: Dictionary = sim.scope()
	beat += dt * float(s.bpm) / 60.0
	scope_mat.set_shader_parameter("time_s", fmod(time, 200.0))
	scope_mat.set_shader_parameter("live", 1.0 if s.live else 0.0)
	scope_mat.set_shader_parameter("voice", s.voice)
	scope_mat.set_shader_parameter("ghost", 1.0 if s.ghost else 0.0)
	scope_mat.set_shader_parameter("wind", s.wind)
	scope_mat.set_shader_parameter("noise", s.noise)
	scope_mat.set_shader_parameter("bpm", s.bpm)
	scope_mat.set_shader_parameter("beat", beat)
	scope_mat.set_shader_parameter("power", maxf(pw, 0.55))
	l_scope.light_energy = 0.7 + pw * 0.5 + float(s.voice) * 0.9
	radar_mat.set_shader_parameter("time_s", time)
	radar_mat.set_shader_parameter("power", pw)

func set_storm(night: int) -> void:
	var a := PackedFloat32Array()
	for r in 3:
		for c in 4:
			a.append(1.0 if (sim.world.data.storm[str(night)] as Array).has("ABCD"[c] + str(r + 1)) else 0.0)
	radar_mat.set_shader_parameter("storm", a)

func rattle(a: float) -> void:
	door.rotation_degrees.y = sin(time * 60.0) * a

func _camera(dt: float) -> void:
	var v: Array = tall.get(view, VIEWS[view])
	var k := 1.0 - exp(-dt * cam_speed)
	cam_pos = cam_pos.lerp(v[0], k)
	cam_look = cam_look.lerp(v[1], k)
	cam_fov = lerpf(cam_fov, v[2], k)
	shake = maxf(0.0, shake - dt * 1.6)
	var j := Vector3(sin(time * 47.0), sin(time * 53.0 + 1.0), 0) * shake * 0.16
	var sh: float = sim.shiver() if sim.phase == "night" else 0.0
	j += Vector3(sin(time * 38.0), cos(time * 33.0), 0) * sh * 0.018
	j += Vector3(sin(time * 0.6) * 0.06, sin(time * 0.9) * 0.05, 0)
	cam.position = cam_pos + j + Vector3(sway.x * 0.5, -sway.y * 0.25, 0)
	cam.look_at(cam_look + j * 0.6 + Vector3(sway.x * 0.8, -sway.y * 0.4, 0), Vector3.UP)
	# keep the whole desk in frame on narrow screens
	var asp := get_viewport().get_visible_rect().size.aspect()
	cam.fov = cam_fov if asp >= 1.7 or not tall.is_empty() else rad_to_deg(2.0 * atan(tan(deg_to_rad(cam_fov) / 2.0) * 1.7 / maxf(asp, 0.5)))
