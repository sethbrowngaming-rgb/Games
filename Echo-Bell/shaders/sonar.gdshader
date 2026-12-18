shader_type spatial;
// One shader for the whole world. Everything is nearly black until the
// floodlights hit it or a sonar ping sweeps over it. The ping paints
// contour lines, a bright wave front and a slow fade, and a narrow ping
// does the same inside a cone with finer lines.

uniform vec4 base_color : source_color = vec4(0.14, 0.16, 0.18, 1.0);
uniform float roughness_v : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float glow_amt = 0.0;
uniform float glow_pulse = 0.0;
uniform float reveal = 1.0;
uniform float use_vertex_color = 0.0;
uniform float flat_shade = 1.0;
uniform float time_s = 0.0;
uniform float min_light = 0.0;
uniform vec3 sonar_col : source_color = vec3(0.12, 1.0, 0.72);
uniform vec3 sonar_col_n : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 p0_o = vec3(0.0);
uniform vec3 p0_d = vec3(0.0, 0.0, 1.0);
uniform vec4 p0_k = vec4(-1.0, 100.0, 6.0, -1.0);
uniform vec3 p1_o = vec3(0.0);
uniform vec3 p1_d = vec3(0.0, 0.0, 1.0);
uniform vec4 p1_k = vec4(-1.0, 100.0, 6.0, -1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 ping_emit(vec3 wp, vec3 po, vec3 pd, vec4 pk, float rim) {
	float t = pk.x;
	if (t < 0.0) {
		return vec3(0.0);
	}
	vec3 dv = wp - po;
	float d = length(dv);
	float rng = pk.y;
	if (d > rng) {
		return vec3(0.0);
	}
	float dur = pk.z;
	bool wide = pk.w < -0.99;
	float cone = 1.0;
	if (!wide) {
		cone = smoothstep(pk.w - 0.03, pk.w + 0.02, dot(dv / max(d, 0.001), pd));
	}
	float speed = rng / (dur * 0.22);
	float arrive = d / speed;
	if (t < arrive) {
		return vec3(0.0);
	}
	float age = t - arrive;
	float life = max(dur - arrive, 0.1);
	float fade = 1.0 - smoothstep(0.35, 1.0, age / life);
	float front = exp(-age * 7.0);
	float scale = wide ? 0.25 : 0.55;
	float lines = smoothstep(0.38, 0.5, abs(fract(wp.y * scale) - 0.5));
	float lines2 = smoothstep(0.40, 0.5, abs(fract((wp.x + wp.z) * scale * 0.7) - 0.5));
	float fall = 1.0 - smoothstep(0.55, 1.0, d / rng);
	float e = fade * fall * (0.28 + 0.9 * front + 0.55 * lines + 0.3 * lines2 + 0.9 * rim);
	vec3 col = wide ? sonar_col : sonar_col_n;
	return col * e * cone;
}

void fragment() {
	vec3 alb = base_color.rgb;
	if (use_vertex_color > 0.5) {
		alb *= COLOR.rgb;
	}
	ALBEDO = alb;
	ROUGHNESS = roughness_v;
	METALLIC = metallic_v;
	if (flat_shade > 0.5) {
		vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(n, -VERTEX) < 0.0) {
			n = -n;
		}
		NORMAL = n;
	}
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, normalize(VIEW))), 0.0, 1.0), 2.5);
	vec3 em = ping_emit(wpos, p0_o, p0_d, p0_k, rim) + ping_emit(wpos, p1_o, p1_d, p1_k, rim);
	em *= reveal;
	float g = glow_amt;
	if (glow_pulse > 0.0) {
		g *= 0.15 + 0.85 * step(0.6, fract(time_s * glow_pulse));
	}
	EMISSION = em + glow_color * g + alb * min_light;
}
