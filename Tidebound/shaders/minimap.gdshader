shader_type canvas_item;
// Bathymetry chart. Charted areas (revealed by sonar) show real colour; the rest is a faint ghost.

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D chart_tex : filter_nearest, repeat_disable;
uniform vec2 grid_size = vec2(200.0, 140.0);
uniform vec2 world_size = vec2(2400.0, 1680.0);
uniform float h_min = -40.0;
uniform float h_max = 16.0;
uniform float level_base = 0.0;
uniform float level_low = -27.5;
uniform float level_high = 0.0;
uniform float flood_on = 0.0;
uniform float front_x = 3000.0;
uniform float ramp = 150.0;
uniform float reveal_all = 0.0;

float hcell(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(grid_size) - ivec2(1));
	vec4 t = texelFetch(height_tex, c, 0);
	float q = floor(t.r * 255.0 + 0.5) * 256.0 + floor(t.g * 255.0 + 0.5);
	return h_min + (q / 65535.0) * (h_max - h_min);
}

void fragment() {
	vec2 wp = UV * world_size;
	float h = hcell(ivec2(UV * grid_size));
	float lvl = level_base;
	if (flood_on > 0.5) {
		lvl = mix(level_low, level_high, smoothstep(front_x, front_x + ramp, wp.x));
	}
	float depth = lvl - h;
	float known = max(texture(chart_tex, UV).r, reveal_all);
	vec3 water = mix(vec3(0.20, 0.66, 0.70), vec3(0.02, 0.10, 0.22), smoothstep(0.0, 26.0, depth));
	vec3 land = mix(vec3(0.20, 0.26, 0.30), vec3(0.82, 0.56, 0.30), smoothstep(-5.0, 2.0, h));
	vec3 col = depth > 0.0 ? water : land;
	float cl = abs(fract(h / 3.0) - 0.5);
	col += vec3(0.08) * smoothstep(0.06, 0.0, cl);
	vec3 ghost = vec3(0.05, 0.09, 0.12) + col * 0.18;
	col = mix(ghost, col, known);
	if (flood_on > 0.5) {
		col = mix(col, vec3(1.0), smoothstep(8.0, 0.0, abs(wp.x - front_x)) * 0.8);
	}
	COLOR = vec4(col, 1.0);
}
