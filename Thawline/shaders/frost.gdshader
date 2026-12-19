shader_type canvas_item;
// Frost creeping in from the edges of the goggles as body temperature falls,
// plus radio static when Resonance is high and a white flash when something touches you.

uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform float res : hint_range(0.0, 1.0) = 0.0;
uniform float hit : hint_range(0.0, 1.0) = 0.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform float t = 0.0;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vn(p);
		p *= 2.07;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	c.x *= 1.78;
	float d = length(c);
	float n = fbm(uv * vec2(8.0, 4.5) + 3.0);
	float crystal = fbm(c * 13.0 + n * 2.3);
	float edge = (d - (0.66 - 0.40 * frost)) * 3.4 + (crystal - 0.5) * 1.0;
	float a = clamp(edge, 0.0, 1.0) * frost;
	vec3 col = mix(vec3(0.58, 0.78, 0.94), vec3(0.96, 0.99, 1.0), crystal);
	float alpha = a * 0.86;
	// goggle fog in a blizzard
	float vig = smoothstep(0.55, 1.05, d) * storm * 0.28;
	col = mix(col, vec3(0.8, 0.88, 0.96), vig / max(alpha + vig, 0.001));
	alpha += vig;
	// radio static: thin bright bands and speckle
	float row = floor(uv.y * 160.0);
	float band = step(0.992 - 0.03 * res, h21(vec2(row, floor(t * 14.0)))) * res;
	float speck = step(0.996 - 0.012 * res, h21(floor(uv * vec2(420.0, 240.0)) + floor(t * 30.0))) * res;
	vec3 sc = vec3(0.55, 0.95, 1.0);
	col = mix(col, sc, clamp((band + speck) / max(alpha + band * 0.35 + speck * 0.5, 0.001), 0.0, 1.0));
	alpha += band * 0.35 + speck * 0.5;
	// something touched you
	alpha += hit * 0.45 * (0.6 + 0.4 * vn(uv * 6.0 + t * 9.0));
	col = mix(col, vec3(0.9, 1.0, 1.0), clamp(hit, 0.0, 1.0));
	COLOR = vec4(col, clamp(alpha, 0.0, 1.0));
}
