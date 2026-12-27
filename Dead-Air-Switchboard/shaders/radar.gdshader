shader_type spatial;
render_mode unshaded;
// Weather radar: a 4 x 3 sector grid. Bright cloud = storm over that sector.
uniform float time_s = 0.0;
uniform float power = 1.0;
uniform float storm[12];
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 uv = UV;
	vec2 cell = clamp(floor(uv * vec2(4.0, 3.0)), vec2(0.0), vec2(3.0, 2.0));
	int id = int(cell.y) * 4 + int(cell.x);
	float s = storm[id];
	float cloud = n2(uv * 9.0 + vec2(time_s * 0.12, 0.0)) * 0.6 + n2(uv * 22.0 - time_s * 0.1) * 0.4;
	vec2 f = abs(fract(uv * vec2(4.0, 3.0)) - 0.5);
	float grid = smoothstep(0.475, 0.5, max(f.x, f.y));
	vec2 c = (uv - 0.5) * vec2(1.35, 1.0);
	float ang = atan(c.y, c.x) / 6.28318;
	float sw = fract(ang - time_s * 0.16);
	float sweep = pow(sw, 5.0);
	vec3 col = vec3(0.05, 0.035, 0.01);
	col += vec3(1.0, 0.62, 0.15) * s * smoothstep(0.34, 0.62, cloud) * (0.5 + 0.5 * sweep);
	col += vec3(0.9, 0.55, 0.15) * grid * 0.35;
	col += vec3(1.0, 0.7, 0.2) * sweep * 0.16;
	col *= 0.88 + 0.12 * sin(uv.y * 330.0);
	ALBEDO = mix(vec3(0.02, 0.015, 0.01), col, power);
}
