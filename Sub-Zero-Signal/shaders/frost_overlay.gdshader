shader_type canvas_item;
// Screen-edge frost that creeps in as core temperature drops, plus whiteout, Dead Air hallucination
// bands, the white flash of a wraith passing through you, and a dark vignette for sleep/hiding.

uniform float frost = 0.0;
uniform float whiteout = 0.0;
uniform float halluc = 0.0;
uniform float flash = 0.0;
uniform float vignette = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	float r = length(c * vec2(1.5, 1.0));
	float edge = smoothstep(0.30, 0.85, r + (fbm(uv * 9.0) - 0.5) * 0.35);
	float crystals = fbm(uv * 30.0);
	float veins = smoothstep(0.62, 0.7, fbm(uv * 14.0 + 3.0));
	float f = clamp(frost * 1.35 - (1.0 - edge) * 1.15, 0.0, 1.0);
	float frost_a = f * (0.45 + 0.4 * crystals + 0.3 * veins);
	vec3 col = mix(vec3(0.74, 0.86, 1.0), vec3(1.0), crystals * 0.7 + veins * 0.3);
	float a = frost_a;

	float wo = whiteout * (0.65 + 0.35 * fbm(uv * 3.0 + vec2(TIME * 0.35, TIME * 0.1)));
	col = mix(col, vec3(0.86, 0.9, 0.96), clamp(wo - a, 0.0, 1.0));
	a = max(a, wo * 0.6);

	float band = sin(uv.y * 38.0 + TIME * 5.0 + fbm(uv * 4.0 + TIME * 0.5) * 7.0);
	float hb = halluc * smoothstep(0.55, 1.0, band);
	col = mix(col, vec3(0.45, 1.0, 0.88), hb * 0.7);
	a = max(a, hb * 0.3);

	col = mix(col, vec3(0.92, 0.97, 1.0), flash);
	a = max(a, flash * 0.9);

	float v = smoothstep(0.25, 0.95, r) * vignette;
	col = mix(col, vec3(0.0), clamp(v * 1.4, 0.0, 1.0));
	a = max(a, v);
	COLOR = vec4(col, clamp(a, 0.0, 1.0));
}
