extends Node3D
## A small billboard puff emitter. Godot's CPUParticles3D draws every particle it has not spawned yet at the
## emitter origin, which showed up as a solid white disc on the chimney. This pool draws only live puffs.

var emitting := true
var amount := 30
var lifetime := 2.0
var scale_amount_min := 0.5
var scale_amount_max := 1.0
var vel_min := 0.5
var vel_max := 1.0
var spread := 22.0                 # degrees
var gravity := Vector3(-0.3, 0.2, 0.0)
var radius := 0.25

var _mesh: QuadMesh
var _items: Array = []
var _acc := 0.0
var _rng := RandomNumberGenerator.new()


func setup(tex: Texture2D, col: Color) -> void:
	_rng.randomize()
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = Color(col.r, col.g, col.b, 0.5)
	m.disable_receive_shadows = true
	_mesh.material = m
	for i in range(amount):
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.top_level = true            # world space: puffs stay where they were born when the emitter moves
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_items.append({"mi": mi, "vel": Vector3.ZERO, "age": 0.0, "life": 1.0, "sc": 1.0, "alive": false})


func _spawn() -> void:
	for it in _items:
		if it["alive"]:
			continue
		var dir := Vector3(0, 1, 0)
		var sp := deg_to_rad(spread)
		var yaw := _rng.randf() * TAU
		var tilt := _rng.randf() * sp
		dir = Vector3(sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw))
		it["vel"] = dir * _rng.randf_range(vel_min, vel_max)
		it["age"] = 0.0
		it["life"] = lifetime * _rng.randf_range(0.85, 1.0)
		it["sc"] = _rng.randf_range(scale_amount_min, scale_amount_max)
		it["alive"] = true
		var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * radius * _rng.randf()
		var mi: MeshInstance3D = it["mi"]
		mi.global_position = global_position + off
		mi.scale = Vector3.ONE * 0.01
		mi.visible = true
		return


func _process(dt: float) -> void:
	if not is_inside_tree():
		return
	if emitting and lifetime > 0.0:
		_acc += dt * float(amount) / lifetime
		var guard := 0
		while _acc >= 1.0 and guard < 6:
			_acc -= 1.0
			guard += 1
			_spawn()
		_acc = minf(_acc, 1.0)
	for it in _items:
		if not it["alive"]:
			continue
		var age: float = it["age"] + dt
		var life: float = it["life"]
		var mi: MeshInstance3D = it["mi"]
		if age >= life:
			it["alive"] = false
			mi.visible = false
			continue
		it["age"] = age
		var v: Vector3 = it["vel"] + gravity * dt
		it["vel"] = v
		mi.global_position += v * dt
		var k: float = age / life
		var f: float = lerpf(0.12, 1.0, k / 0.3) if k < 0.3 else lerpf(1.0, 0.0, (k - 0.3) / 0.7)
		mi.scale = Vector3.ONE * float(it["sc"]) * f
