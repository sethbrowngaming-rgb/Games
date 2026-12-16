class_name BoothView
extends Node3D
## The Safe Booth backdrop behind the menu: an engineer's desk, monitors and a reel deck.

var reels: Array = []
var screens: Array = []
var lamp: OmniLight3D
var clock := 0.0

func _mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m

func _box(size: Vector3, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	add_child(mi)
	return mi

func _ready() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.008, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.32, 0.26)
	env.ambient_light_energy = 0.7
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var wall := _mat(Color(0.2, 0.21, 0.17))
	var wood := _mat(Color(0.3, 0.17, 0.08))
	var metal := _mat(Color(0.2, 0.22, 0.2))
	_box(Vector3(9, 0.2, 7), Vector3(0, -0.1, 0), _mat(Color(0.1, 0.11, 0.1)))
	_box(Vector3(9, 3.6, 0.2), Vector3(0, 1.8, -2.4), wall)
	_box(Vector3(0.2, 3.6, 7), Vector3(-4, 1.8, 0), wall)
	_box(Vector3(0.2, 3.6, 7), Vector3(4, 1.8, 0), wall)
	_box(Vector3(9, 0.2, 7), Vector3(0, 3.6, 0), wall)
	_box(Vector3(4.6, 0.1, 1.0), Vector3(1.3, 0.82, -1.8), wood)
	_box(Vector3(0.1, 0.82, 0.9), Vector3(-0.9, 0.41, -1.8), wood)
	_box(Vector3(0.1, 0.82, 0.9), Vector3(3.5, 0.41, -1.8), wood)
	var cols := [Color(0.25, 1.0, 0.5), Color(1.0, 0.58, 0.15), Color(0.25, 1.0, 0.5)]
	for i in 3:
		var x := 0.35 + i * 0.95
		_box(Vector3(0.78, 0.62, 0.6), Vector3(x, 1.19, -2.0), metal)
		var sm := _mat(cols[i], 1.6)
		screens.append(sm)
		_box(Vector3(0.62, 0.46, 0.02), Vector3(x, 1.2, -1.69), sm)
		for k in 6:
			_box(Vector3(0.62, 0.012, 0.01), Vector3(x, 1.02 + k * 0.075, -1.675), _mat(Color(0.01, 0.03, 0.01)))
	# reel-to-reel deck
	_box(Vector3(1.05, 1.0, 0.4), Vector3(3.2, 1.37, -2.05), metal)
	for i in 2:
		var pivot := Node3D.new()
		pivot.position = Vector3(2.95 + i * 0.5, 1.6, -1.82)
		add_child(pivot)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.21; cm.bottom_radius = 0.21; cm.height = 0.04; cm.radial_segments = 18
		mi.mesh = cm
		mi.material_override = _mat(Color(0.75, 0.68, 0.5))
		mi.rotation.x = PI / 2
		pivot.add_child(mi)
		for k in 3:
			var sp := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.36, 0.05, 0.06)
			sp.mesh = bm
			sp.material_override = _mat(Color(0.12, 0.08, 0.04))
			sp.rotation.z = k * PI / 3
			pivot.add_child(sp)
		reels.append(pivot)
	for k in 8:
		_box(Vector3(0.05, 0.05, 0.03), Vector3(2.82 + k * 0.11, 1.05, -1.84), _mat([Color(1, 0.6, 0.2), Color(0.3, 1, 0.5)][k % 2], 2.4))
	# shelves of tapes
	for row in 3:
		_box(Vector3(2.6, 0.06, 0.35), Vector3(1.3, 2.05 + row * 0.42, -2.15), wood)
		for k in 12:
			_box(Vector3(0.13, 0.28, 0.28), Vector3(0.15 + k * 0.2, 2.22 + row * 0.42, -2.15), _mat(Color(0.35, 0.26, 0.12).darkened((k * 7 + row * 3) % 5 * 0.13)))
	lamp = OmniLight3D.new()
	lamp.position = Vector3(2.0, 2.3, -0.6)
	lamp.light_color = Color(1.0, 0.66, 0.3)
	lamp.light_energy = 3.0
	lamp.omni_range = 8.0
	add_child(lamp)
	var g := OmniLight3D.new()
	g.position = Vector3(0.8, 1.3, -1.0)
	g.light_color = Color(0.3, 1.0, 0.55)
	g.light_energy = 1.6
	g.omni_range = 4.5
	add_child(g)

func _process(delta: float) -> void:
	clock += delta
	for i in reels.size():
		reels[i].rotation.z -= delta * (1.6 + i * 0.3)
	for i in screens.size():
		screens[i].emission_energy_multiplier = 1.4 + 0.25 * sin(clock * (7.0 + i)) + 0.15 * sin(clock * 23.0 + i)
	lamp.light_energy = 3.0 - (1.2 if sin(clock * 1.7) * sin(clock * 0.53) > 0.8 else 0.0)
