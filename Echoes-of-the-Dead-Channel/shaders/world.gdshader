shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// PS1-style surface: vertices snap to a coarse grid, textures are sampled unfiltered
// with world-space triplanar-ish UVs so no mesh needs hand-made UVs.
uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_scale = 0.4;
uniform float snap = 190.0;
uniform float glow = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 0.5) {
		clip.xy = floor(clip.xy / clip.w * snap + 0.5) / snap * clip.w;
	}
	POSITION = clip;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = abs(wnrm);
	vec2 uv = n.y > 0.5 ? wpos.xz : (n.x > 0.5 ? wpos.zy : wpos.xy);
	vec3 c = texture(tex, uv * uv_scale).rgb * tint.rgb * COLOR.rgb;
	ALBEDO = c;
	EMISSION = c * glow;
}
