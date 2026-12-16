class_name Rig
extends Node3D
## The CRT-Tuner Rig held in front of the camera. All run stats live on its screen:
## frequency, signal, battery, health tubes, water depth, tools and the Dead Air clock.

var screen: RigScreen
var vp: SubViewport
var knob: Node3D
var led: StandardMaterial3D
var glow: OmniLight3D
var sim: Sim
var clock := 0.0
var sway := Vector2.ZERO
var base := Vector3(0.215, -0.165, -0.43)

func _ready() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	screen = RigScreen.new()
	screen.size = Vector2(400, 300)
	vp.add_child(screen)
	var body_mat := _mat(Color(0.16, 0.17, 0.12))
	var trim := _mat(Color(0.07, 0.07, 0.06))
	var brass := _mat(Color(0.55, 0.4, 0.16))
	_box(Vector3(0.246, 0.2, 0.11), Vector3(0, 0, 0), body_mat)
	_box(Vector3(0.218, 0.166, 0.012), Vector3(0, 0.004, 0.06), trim)
	_box(Vector3(0.2, 0.018, 0.04), Vector3(0, 0.125, 0), trim)
	_box(Vector3(0.018, 0.04, 0.04), Vector3(-0.09, 0.11, 0), trim)
	_box(Vector3(0.018, 0.04, 0.04), Vector3(0.09, 0.11, 0), trim)
	_cyl(0.004, 0.34, Vector3(0.105, 0.26, -0.03), brass, Vector3(0, 0, -0.18))
	knob = Node3D.new()
	knob.position = Vector3(-0.137, 0.01, 0.015)
	add_child(knob)
	var k := _cyl(0.04, 0.03, Vector3.ZERO, brass, Vector3(0, 0, PI / 2), 14)
	remove_child(k)
	knob.add_child(k)
	var tick := _box(Vector3(0.034, 0.008, 0.05), Vector3(0, 0, 0.018), trim)
	remove_child(tick)
	knob.add_child(tick)
	led = StandardMaterial3D.new()
	led.emission_enabled = true
	led.emission_energy_multiplier = 3.0
	_box(Vector3(0.012, 0.012, 0.008), Vector3(0.095, -0.088, 0.062), led)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.196, 0.147)
	quad.mesh = qm
	quad.position = Vector3(0, 0.006, 0.0675)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = vp.get_texture()
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sm.no_depth_test = true
	sm.render_priority = 12
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material_override = sm
	add_child(quad)
	glow = OmniLight3D.new()
	glow.position = Vector3(-0.1, 0.1, 0.1)
	glow.omni_range = 5.5
	glow.light_energy = 0.7
	add_child(glow)
	rotation = Vector3(-0.06, -0.3, 0)
	position = base

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	m.emission_enabled = true
	m.emission = c * 0.35
	m.no_depth_test = true
	m.render_priority = 10
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	return m

func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi

func _cyl(r: float, h: float, at: Vector3, mat: Material, rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = r; m.bottom_radius = r; m.height = h; m.radial_segments = sides; m.rings = 1
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	add_child(mi)
	return mi

func update(delta: float, s: Sim, look_delta: Vector2) -> void:
	sim = s
	clock += delta
	screen.sim = s
	screen.clock = clock
	screen.queue_redraw()
	knob.rotation.x = -(s.dial - Rules.DIAL_MIN) * 0.75
	sway = sway.lerp(look_delta.limit_length(0.05), 1.0 - exp(-6.0 * delta))
	var bob := sin(clock * (10.0 if s.sprinting else 7.0)) * 0.006 * clampf(s.moving / 3.5, 0.0, 1.4)
	var lower := -0.05 if s.muted else 0.0
	position = base + Vector3(-sway.x * 0.6, bob + sway.y * 0.6 + lower, 0)
	var col := Color(0.3, 1.0, 0.55) if s.dial >= Rules.THREAT_BAND_TOP else Color(1.0, 0.6, 0.2)
	if s.muted or s.battery <= 0.0:
		col = Color(0.3, 0.35, 0.4)
	if s.any_hunting():
		col = Color(1.0, 0.15, 0.1)
	glow.light_color = col
	glow.light_energy = (0.12 if s.battery <= 0.0 else (0.35 if s.muted else (1.25 if s.gain else 0.75)))
	led.albedo_color = col
	led.emission = col
