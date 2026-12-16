shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
uniform vec4 color : source_color = vec4(0.03, 0.09, 0.075, 1.0);
uniform vec4 glint_color : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform float zap = 0.0;
uniform float opacity = 0.84;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 1.7 + TIME * 1.6) * 0.022 + cos(wpos.z * 2.1 + TIME * 1.2) * 0.018;
}
void fragment() {
	vec2 p = wpos.xz;
	float r = sin(p.x * 3.1 + sin(p.y * 2.3 + TIME) * 1.5 + TIME * 0.8) * sin(p.y * 2.7 + sin(p.x * 1.9 - TIME * 0.7) * 1.3);
	float g = smoothstep(0.78, 1.0, r);
	ALBEDO = color.rgb;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	float arc = step(0.72, fract(r * 2.5 + TIME * 6.0));
	EMISSION = glint_color.rgb * g * 0.28 + vec3(0.45, 0.75, 1.0) * zap * (0.25 + arc);
	ALPHA = opacity;
}
