shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Ink line: the mesh again, inside out, pushed along the smoothed normal stored in vertex color.
uniform float width = 0.0022;
uniform vec3 ink : source_color = vec3(0.02, 0.018, 0.03);
void vertex() {
	vec3 n = COLOR.rgb * 2.0 - 1.0;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 vn = normalize((MODELVIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec2 off = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	clip.xy += normalize(off + vec2(1e-5)) * width * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * clip.w * 1.6;
	POSITION = clip;
}
void fragment() { ALBEDO = ink; }
