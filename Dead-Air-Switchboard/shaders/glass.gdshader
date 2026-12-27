shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform float frost = 0.2;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 q = abs(UV - 0.5) * 2.0;
	float e = max(pow(q.x, 3.0), pow(q.y, 2.4));
	float n = n2(UV * vec2(22.0, 12.0)) * 0.5 + n2(UV * vec2(70.0, 40.0)) * 0.5;
	float f = smoothstep(1.0 - frost, 1.35 - frost, e * 0.75 + n * 0.45);
	ALBEDO = vec3(0.62, 0.80, 1.0) * (0.55 + n * 0.3);
	ALPHA = floor(f * 4.0 + 0.5) / 4.0 * 0.85 + 0.02;
}
