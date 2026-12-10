class_name TerrainView
extends ColorRect
## Draws the whole sector with the ocean shader. Cheap on mobile because only the visible part is shaded.

var mat: ShaderMaterial
var height_tex: ImageTexture


func setup(sim: Sim) -> void:
	position = Vector2.ZERO
	size = Vector2(Rules.WORLD_W, Rules.WORLD_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.BLACK
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/ocean.gdshader") as Shader
	height_tex = ImageTexture.create_from_image(sim.terrain.to_image())
	mat.set_shader_parameter("height_tex", height_tex)
	mat.set_shader_parameter("world_size", Vector2(Rules.WORLD_W, Rules.WORLD_H))
	mat.set_shader_parameter("grid_size", Vector2(sim.terrain.cols, sim.terrain.rows))
	mat.set_shader_parameter("h_min", Terrain.HMIN)
	mat.set_shader_parameter("h_max", Terrain.HMAX)
	mat.set_shader_parameter("ramp", Rules.RAMP)
	material = mat


static func push_tide(m: ShaderMaterial, sim: Sim) -> void:
	var flood := sim.phase == Rules.Phase.FLOOD
	m.set_shader_parameter("level_base", Rules.base_level(sim.cycle_len, sim.t))
	m.set_shader_parameter("level_low", Rules.LEVEL_LOW + Rules.SLACK_WOBBLE * sin(sim.t * 0.7))
	m.set_shader_parameter("level_high", Rules.LEVEL_HIGH)
	m.set_shader_parameter("flood_on", 1.0 if flood else 0.0)
	m.set_shader_parameter("front_x", sim.front)


func update_from(sim: Sim, anim_time: float, flash: float) -> void:
	push_tide(mat, sim)
	mat.set_shader_parameter("time_s", anim_time)
	mat.set_shader_parameter("lightning", flash)
	var age := sim.ping_t
	var r := sim.ping_radius * minf(1.0, age / 0.9)
	mat.set_shader_parameter("ping", Vector3(sim.ping_pos.x, sim.ping_pos.y, r))
	mat.set_shader_parameter("ping_age", age)
	mat.set_shader_parameter("ping_reach", sim.ping_radius)
	var col: Color = [Color(0.45, 0.8, 1.0), Color(0.3, 0.95, 0.85), Color(1.0, 0.75, 0.35)][sim.ping_freq]
	mat.set_shader_parameter("ping_color", Vector3(col.r, col.g, col.b))
