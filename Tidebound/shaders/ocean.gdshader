shader_type canvas_item;
// Tidebound sector renderer. One full-screen-of-world rect; everything (water, seabed, sea-stacks,
// shoreline foam, flood wave wall, sonar contours) is computed from the packed height texture.
// Heights are stored as 16-bit values in the R (high byte) and G (low byte) channels, fetched with
// texelFetch so no float-texture or filtering support is needed on any GPU.

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform vec2 world_size = vec2(2400.0, 1680.0);
uniform vec2 grid_size = vec2(200.0, 140.0);
uniform float h_min = -40.0;
uniform float h_max = 16.0;

uniform float level_base = 0.0;
uniform float level_low = -27.5;
uniform float level_high = 0.0;
uniform float flood_on = 0.0;
uniform float front_x = 3000.0;
uniform float ramp = 150.0;

uniform float time_s = 0.0;
uniform vec3 ping = vec3(0.0, 0.0, -1.0);   // x, y, current ring radius
uniform float ping_age = 99.0;
uniform float ping_reach = 400.0;
uniform vec3 ping_color : source_color = vec3(0.3, 0.9, 1.0);
uniform float lightning = 0.0;

float hcell(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(grid_size) - ivec2(1));
	vec4 t = texelFetch(height_tex, c, 0);
	float q = floor(t.r * 255.0 + 0.5) * 256.0 + floor(t.g * 255.0 + 0.5);
	return h_min + (q / 65535.0) * (h_max - h_min);
}

float hbil(vec2 p) {
	vec2 g = p / (world_size / grid_size) - 0.5;
	vec2 f = fract(g);
	ivec2 i0 = ivec2(floor(g));
	float a = mix(hcell(i0), hcell(i0 + ivec2(1, 0)), f.x);
	float b = mix(hcell(i0 + ivec2(0, 1)), hcell(i0 + ivec2(1, 1)), f.x);
	return mix(a, b, f.y);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 wp = UV * world_size;
	float warp = (vnoise(wp * 0.02 + time_s * 0.05) - 0.5) * 7.0;
	vec2 sp = wp + vec2(warp, -warp);
	float h = hbil(sp);
	float hx = hbil(sp + vec2(9.0, 0.0)) - hbil(sp - vec2(9.0, 0.0));
	float hy = hbil(sp + vec2(0.0, 9.0)) - hbil(sp - vec2(0.0, 9.0));

	float lvl = level_base;
	if (flood_on > 0.5) {
		lvl = mix(level_low, level_high, smoothstep(front_x, front_x + ramp, wp.x));
	}
	float depth = lvl - h;                           // > 0 under water
	float mood = smoothstep(-2.0, -24.0, lvl);       // 0 = bright high tide, 1 = moody low tide
	float rockness = smoothstep(-5.0, 1.0, h);

	// ---------- the land (sea-stacks and exposed seabed) ----------
	vec3 slate = vec3(0.16, 0.21, 0.26);
	vec3 mud = vec3(0.24, 0.21, 0.18);
	vec3 ochre = vec3(0.80, 0.54, 0.27);
	float broad = fbm(wp * 0.008);
	vec3 land = mix(slate, mud, smoothstep(0.35, 0.7, broad));
	land = mix(land, land * 1.25, vnoise(wp * 0.09));
	vec3 rock = ochre * (0.62 + 0.55 * fbm(wp * 0.05));
	rock *= 1.0 + 0.22 * sin(wp.x * 0.11 + fbm(wp * 0.035) * 9.0);   // basalt striations
	land = mix(land, rock, rockness);
	vec3 nrm = normalize(vec3(-hx * 3.2, -hy * 3.2, 1.0));
	vec3 L = normalize(vec3(-0.55, -0.6, 0.62));
	float ndl = clamp(dot(nrm, L), 0.0, 1.0);
	float lit = 0.5 + 0.7 * ndl;
	float wet = smoothstep(2.4, 0.0, -depth);        // damp ground just above the waterline
	vec3 land_lit = land * lit * mix(1.0, 0.62, wet);
	vec3 refl = reflect(-L, nrm);
	land_lit += vec3(0.55, 0.7, 0.8) * pow(max(refl.z, 0.0), 22.0) * wet * 0.35;
	// bioluminescent speckle in the drained seabed
	float sp_n = vnoise(wp * 0.33 + vec2(0.0, time_s * 0.15));
	float bio = smoothstep(0.80, 0.96, sp_n) * (0.55 + 0.45 * sin(time_s * 1.7 + wp.x * 0.03 + wp.y * 0.02));
	land_lit += vec3(0.08, 0.45, 0.95) * bio * mood * (1.0 - rockness) * 0.9;
	// glowing amber salt-glass veins
	float vn = abs(fbm(wp * 0.011 + 5.0) - 0.5);
	float vein = smoothstep(0.016, 0.0, vn) * smoothstep(-7.0, -19.0, h) * (1.0 - rockness);
	land_lit += vec3(1.0, 0.62, 0.16) * vein * (0.55 + 0.45 * sin(time_s * 2.0 + wp.x * 0.01)) * (0.35 + 0.65 * mood);

	// ---------- the water ----------
	float dd = clamp(depth, 0.0, 40.0);
	vec3 shallow = vec3(0.30, 0.84, 0.78);
	vec3 midc = vec3(0.05, 0.43, 0.56);
	vec3 deep = vec3(0.012, 0.09, 0.20);
	vec3 wcol = mix(shallow, midc, smoothstep(0.0, 5.0, dd));
	wcol = mix(wcol, deep, smoothstep(4.0, 24.0, dd));
	// seabed seen through the shallows
	wcol = mix(land_lit * vec3(0.55, 0.9, 0.95) + vec3(0.02, 0.1, 0.12), wcol, smoothstep(0.0, 6.0, dd));
	float c1 = sin(wp.x * 0.05 + time_s * 1.2 + vnoise(wp * 0.03) * 6.0) * sin(wp.y * 0.055 - time_s * 0.9 + vnoise(wp * 0.04 + 9.0) * 5.0);
	wcol += (1.0 - smoothstep(0.0, 8.0, dd)) * 0.13 * pow(max(c1, 0.0), 3.0);
	float ripple = sin(wp.x * 0.09 + wp.y * 0.07 + time_s * 1.6 + fbm(wp * 0.02) * 6.0);
	wcol += vec3(0.03, 0.05, 0.06) * ripple * (0.4 + 0.6 * (1.0 - mood));

	float shore = smoothstep(-0.12, 0.12, depth);
	vec3 col = mix(land_lit, wcol, shore);

	// shoreline foam
	float foam = smoothstep(0.7, 0.0, abs(depth)) * (0.5 + 0.5 * vnoise(wp * 0.13 + vec2(time_s * 0.7, 0.0)));
	col = mix(col, vec3(0.92, 0.97, 0.98), foam * 0.8);

	// flood wave wall: foaming crest at the leading edge, dark churn behind it
	if (flood_on > 0.5) {
		float dx = wp.x - front_x;
		float crest = smoothstep(26.0, 0.0, abs(dx - 4.0));
		float turb = fbm(vec2(wp.y * 0.05, wp.x * 0.05 - time_s * 3.0));
		col = mix(col, vec3(0.95, 0.98, 1.0), crest * (0.55 + 0.45 * turb));
		float wall = smoothstep(0.0, 30.0, dx) * smoothstep(ramp * 0.9, ramp * 0.3, dx);
		col = mix(col, col * 0.78 + vec3(0.12, 0.2, 0.25) * turb, wall * 0.55);
	}

	// ---------- mood grading ----------
	col *= mix(vec3(1.0), vec3(0.66, 0.78, 1.04), mood * 0.65);
	col *= mix(1.0, 0.84, mood);

	// ---------- sonar ----------
	float pd = distance(wp, ping.xy);
	float ring = smoothstep(8.0, 0.0, abs(pd - ping.z)) * smoothstep(1.6, 0.0, ping_age);
	col += ping_color * ring * 0.9;
	float reach = smoothstep(ping_reach, ping_reach * 0.65, pd) * smoothstep(3.4, 0.0, ping_age) * step(pd, ping.z + 2.0);
	float cl = abs(fract(h / 2.0) - 0.5);
	float contour = smoothstep(0.05, 0.0, cl);
	col = mix(col, ping_color, contour * reach * 0.6);

	col += vec3(lightning * 0.4);
	COLOR = vec4(col, 1.0);
}
