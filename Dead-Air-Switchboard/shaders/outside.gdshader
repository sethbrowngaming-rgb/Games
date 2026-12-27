shader_type spatial;
render_mode unshaded;
// Everything beyond the window: ridge, relay mast, driving snow, and whoever is standing out there.
uniform float time_s = 0.0;
uniform float gust = 1.0;
uniform float near = 0.0;      // 0 nobody .. 1 at the glass
uniform float dawn = 0.0;
uniform float flash = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
float snow(vec2 uv, float sc, float sp) {
	uv *= sc; uv.x += time_s * sp * 1.6 * gust; uv.y -= time_s * sp * -0.6;
	uv.y += uv.x * 0.18;
	vec2 i = floor(uv), f = fract(uv) - 0.5; float r = h(i);
	vec2 o = (vec2(h(i + 3.1), h(i + 7.7)) - 0.5) * 0.6;
	vec2 d = (f - o) * vec2(0.42, 1.0);
	return smoothstep(0.075, 0.02, length(d)) * step(0.45, r);
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 sky = mix(vec3(0.05, 0.10, 0.23), vec3(0.015, 0.03, 0.10), uv.y);
	sky = mix(sky, mix(vec3(0.95, 0.55, 0.35), vec3(0.25, 0.38, 0.62), smoothstep(0.35, 0.8, uv.y)), dawn);
	vec3 c = sky;
	float r1 = 0.40 + n2(vec2(uv.x * 5.0, 1.0)) * 0.24 + n2(vec2(uv.x * 19.0, 4.0)) * 0.03;
	c = mix(c, mix(vec3(0.035, 0.07, 0.17), vec3(0.32, 0.36, 0.55), dawn), step(uv.y, r1));
	c = mix(c, mix(vec3(0.10, 0.17, 0.33), vec3(0.75, 0.68, 0.75), dawn), step(uv.y, r1) * step(r1 - 0.045 - n2(vec2(uv.x * 40.0, 2.0)) * 0.05, uv.y));
	float mast = step(abs(uv.x - 0.70), 0.0022 + (0.86 - uv.y) * 0.012) * step(uv.y, 0.86) * step(0.35, fract(uv.y * 34.0 + abs(uv.x - 0.70) * 90.0) + 0.1);
	c = mix(c, vec3(0.012, 0.02, 0.05), mast);
	float bl = smoothstep(0.03, 0.0, length((uv - vec2(0.70, 0.865)) * vec2(2.0, 1.0)));
	c += vec3(1.0, 0.1, 0.05) * bl * step(0.5, fract(time_s * 0.45)) * (1.0 - dawn * 0.6);
	float g1 = 0.30 + n2(vec2(uv.x * 3.0, 9.0)) * 0.07;
	c = mix(c, mix(vec3(0.13, 0.22, 0.42), vec3(0.85, 0.80, 0.86), dawn), step(uv.y, g1));
	c += vec3(0.6, 0.75, 1.0) * snow(uv * vec2(2.0, 1.0), 34.0, 3.0) * 0.35 * (1.0 - dawn * 0.7);
	if (near > 0.01) {
		// a tall, narrow person with arms that hang too low
		float s = mix(0.12, 0.60, near * near);
		vec2 p = (uv - vec2(0.425 + 0.015 * sin(time_s * 0.23), mix(0.31, 0.245, near))) / s;
		p.x *= 1.8;
		float ax = abs(p.x);
		float coat = max(ax - mix(0.125, 0.085, smoothstep(0.0, 0.62, p.y)), p.y - 0.70);
		float shoulder = length(vec2(max(0.0, ax - 0.085), (p.y - 0.665) * 1.2)) - 0.045;
		float arm = max(abs(ax - 0.128 - 0.012 * sin(p.y * 9.0)) - 0.019, abs(p.y - 0.44) - 0.235);
		float neck = max(ax - 0.028, abs(p.y - 0.735) - 0.05);
		float head = length((p - vec2(0.008, 0.822)) * vec2(1.28, 1.0)) - 0.068;
		float d = min(min(min(coat, shoulder), min(arm, neck)), head);
		c = mix(c, vec3(0.006, 0.010, 0.026), smoothstep(0.008, -0.008, d) * smoothstep(0.0, 0.2, near) * 0.97);
		vec2 e = vec2(abs(p.x - 0.008) - 0.023, p.y - 0.828);
		c += vec3(0.75, 0.9, 1.0) * smoothstep(0.011, 0.004, length(e)) * smoothstep(0.35, 0.7, near) * 0.9;
	}
	c += vec3(0.75, 0.87, 1.0) * (snow(uv * vec2(2.0, 1.0), 17.0, 2.6) * 0.6 + snow(uv * vec2(2.0, 1.0) + 4.0, 9.0, 1.9) * 0.75) * (1.0 - dawn * 0.75);
	c += n2(uv * vec2(4.0, 7.0) + vec2(time_s * 1.7 * gust, 0.0)) * 0.10 * vec3(0.5, 0.7, 1.0) * (1.0 - dawn);
	c += vec3(1.0, 0.25, 0.15) * flash * 0.5;
	ALBEDO = c;
}
