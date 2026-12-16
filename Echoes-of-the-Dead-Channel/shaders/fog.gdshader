shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying vec3 wpos;
varying vec3 lpos;
uniform float density = 0.5;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float noise3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; lpos = VERTEX; }
void fragment() {
	float n = noise3(wpos * 0.9 + vec3(TIME * 0.5, -TIME * 0.3, TIME * 0.4));
	float spark = step(0.93, noise3(wpos * 5.0 + vec3(floor(TIME * 9.0))));
	ALBEDO = mix(vec3(0.16, 0.2, 0.19), vec3(0.55, 0.68, 0.62), n) + spark * vec3(0.7, 1.0, 0.85);
	// Fade each face toward its edges so a cell reads as vapour and not as a box.
	vec3 a = abs(lpos) / vec3(1.47, 1.666, 1.47);
	float top = max(a.x, max(a.y, a.z));
	float mid = a.x + a.y + a.z - top - min(a.x, min(a.y, a.z));
	float edge = 1.0 - smoothstep(0.45, 1.0, mid);
	ALPHA = clamp(density * (0.12 + n * 1.25) * edge, 0.0, 0.75);
}
