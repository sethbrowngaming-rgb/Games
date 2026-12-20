shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.03, 0.27, 0.33);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.58, 0.60);
uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 0.95);
uniform vec3 fog_color : source_color = vec3(0.96, 0.76, 0.48);
uniform vec3 sun_dir = vec3(-0.45, 0.62, 0.35);
uniform float fog_density = 0.0030;
uniform float time_s = 0.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_speed = 6.0;
uniform float wave_amp = 0.30;
uniform vec2 focus_xz = vec2(0.0);
uniform vec4 squall0 = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 squall1 = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 squall2 = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 squall3 = vec4(0.0, 0.0, 1.0, 0.0);
uniform float dusk = 0.0;
uniform float flat_water = 0.0;
uniform vec3 shoal_color : source_color = vec3(0.30, 0.82, 0.74);
uniform int isl_n = 0;
uniform vec4 isl[24];
uniform int whirl_n = 0;
uniform vec4 whirl[4];

varying vec3 wpos;
varying float wh;

float squall_k(vec2 p, vec4 s) {
	float d = distance(p, s.xy);
	return (1.0 - smoothstep(s.z * 0.45, s.z, d)) * s.w;
}

float wave_h(vec2 p, float amp, float t, float cross_k) {
	vec2 d1 = normalize(wind_dir);
	vec2 d2 = vec2(d1.x * 0.76 - d1.y * 0.65, d1.x * 0.65 + d1.y * 0.76);
	vec2 d3 = vec2(d1.x * 0.62 + d1.y * 0.78, -d1.x * 0.78 + d1.y * 0.62);
	vec2 d4 = vec2(-d1.y, d1.x);
	float h = sin(dot(p, d1) * 0.16 - t * 1.30)
		+ 0.55 * sin(dot(p, d2) * 0.27 - t * 1.75)
		+ 0.30 * sin(dot(p, d3) * 0.41 - t * 2.30)
		+ cross_k * 0.9 * sin(dot(p, d4) * 0.22 + t * 2.0);
	return h * amp;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = 1.0 - smoothstep(70.0, 150.0, distance(w.xz, focus_xz));
	float sk = max(max(squall_k(w.xz, squall0), squall_k(w.xz, squall1)), max(squall_k(w.xz, squall2), squall_k(w.xz, squall3)));
	float h = wave_h(w.xz, wave_amp * fade * (1.0 + sk * 1.1) * (1.0 - flat_water), time_s, sk);
	VERTEX.y += h;
	wpos = vec3(w.x, w.y + h, w.z);
	wh = h;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (nw.y < 0.0) {
		nw = -nw;
	}
	float ndl = clamp(dot(nw, normalize(sun_dir)), 0.0, 1.0);
	float band = floor(ndl * 4.0 + 0.5) / 4.0;
	float crest = clamp(wh / (wave_amp * 1.7 + 0.001) * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(deep_color, shallow_color, clamp(0.12 + 0.55 * band + 0.30 * crest, 0.0, 1.0));

	// wind lanes: streaks that ripple downwind at wind speed
	vec2 wd = normalize(wind_dir);
	vec2 pw = vec2(-wd.y, wd.x);
	float across = dot(wpos.xz, pw);
	float along = dot(wpos.xz, wd);
	float streak = smoothstep(0.80, 0.97, sin(across * 0.23 + 1.7 * sin(along * 0.02 + time_s * 0.2)) * 0.5 + 0.5);
	float flow = 0.5 + 0.5 * sin(along * 0.045 - time_s * wind_speed * 0.55 + across * 0.015);
	float broad = 0.5 + 0.5 * sin(across * 0.05 + sin(along * 0.011) * 2.2);
	col += vec3(0.20, 0.30, 0.28) * streak * flow * (0.45 + wind_speed * 0.05);
	col += vec3(0.05, 0.08, 0.07) * broad * (wind_speed / 10.0);

	// foam on crests
	float foam = smoothstep(0.80, 0.97, crest) * (0.45 + wave_amp);
	col = mix(col, foam_color, clamp(foam, 0.0, 0.85));

	// shoals around islands and reefs, with lapping foam at the shore
	float shoal = 0.0;
	float shore = 0.0;
	for (int i = 0; i < 24; i++) {
		if (i >= isl_n) {
			break;
		}
		float d = distance(wpos.xz, isl[i].xy);
		shoal = max(shoal, 1.0 - smoothstep(isl[i].z, isl[i].w, d));
		float ring = 1.0 - smoothstep(0.0, 3.2, abs(d - isl[i].z - 1.2));
		float lap = smoothstep(0.30, 0.85, 0.5 + 0.5 * sin(d * 0.9 - time_s * 1.1));
		shore = max(shore, ring * (0.45 + 0.55 * lap));
	}
	col = mix(col, shoal_color * (0.80 + 0.30 * band), shoal * 0.78);
	col = mix(col, foam_color, clamp(shore, 0.0, 0.9));

	// whirlpools
	for (int j = 0; j < 4; j++) {
		if (j >= whirl_n) {
			break;
		}
		vec2 q = wpos.xz - whirl[j].xy;
		float wd = length(q);
		float wr = whirl[j].z;
		if (wd < wr * 1.35) {
			float ang = atan(q.y, q.x);
			float arm = sin(ang * 3.0 + wd * 0.42 - time_s * 2.6);
			float inside = 1.0 - smoothstep(wr * 0.55, wr * 1.35, wd);
			col = mix(col, vec3(0.02, 0.10, 0.16), inside * 0.8);
			col = mix(col, foam_color, smoothstep(0.55, 0.95, arm) * inside * 0.85);
		}
	}

	// squalls darken the sea
	float sk = max(max(squall_k(wpos.xz, squall0), squall_k(wpos.xz, squall1)), max(squall_k(wpos.xz, squall2), squall_k(wpos.xz, squall3)));
	col = mix(col, vec3(0.07, 0.11, 0.17), clamp(sk * 0.75, 0.0, 0.85));

	col = mix(col, col * vec3(1.12, 0.86, 0.72), dusk);
	float dist = length(VERTEX);
	float f = 1.0 - exp(-dist * fog_density);
	ALBEDO = mix(col, fog_color, clamp(f, 0.0, 1.0));
}
