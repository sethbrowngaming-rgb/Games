shader_type spatial;
render_mode specular_disabled;
// Cel shading: light falls in hard steps. Used by every solid object in the cabin.
uniform vec3 base : source_color = vec3(0.5);
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float use_tex = 0.0;
uniform vec3 glow_col : source_color = vec3(1.0);
uniform float glow = 0.0;
uniform float gloss = 0.0;
uniform float grain = 0.0;       // wood streaks along local x
uniform float frost = 0.0;
varying vec3 lp;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 c = base;
	if (use_tex > 0.5) c *= texture(tex, UV).rgb;
	if (grain > 0.0) {
		float g = n2(vec2(lp.x * 0.35 + n2(lp.xz * 0.6) * 1.5, (lp.z + lp.y) * 5.0));
		c *= 1.0 - grain * smoothstep(0.52, 0.6, g) * 0.35;
	}
	if (frost > 0.0) {
		float f = n2(lp.xy * 3.0) * 0.6 + n2(lp.xy * 9.0) * 0.4;
		c = mix(c, vec3(0.72, 0.88, 1.0), smoothstep(1.0 - frost, 1.08 - frost, f + 0.08));
	}
	ALBEDO = c;
	EMISSION = glow_col * glow;
	ROUGHNESS = 1.0;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	float band = smoothstep(0.02, 0.07, nl) * 0.42 + smoothstep(0.42, 0.47, nl) * 0.38 + smoothstep(0.8, 0.84, nl) * 0.2;
	float a = ATTENUATION;
	float q = floor(a * 6.0 + 0.5) / 6.0;
	DIFFUSE_LIGHT += band * mix(a, q, 0.45) * LIGHT_COLOR / PI;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += gloss * smoothstep(0.955, 0.965, dot(NORMAL, hv)) * a * LIGHT_COLOR / PI;
}
