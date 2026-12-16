shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Anything bound to a frequency: invisible at reveal 0, a scanning phosphor hologram at 1.
uniform vec4 color : source_color = vec4(0.3, 1.0, 0.6, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.15, 0.08, 1.0);
uniform float heat = 0.0;
uniform float reveal = 0.0;
uniform float jitter = 0.0;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float slice = floor(w.y * 14.0) + floor(TIME * 11.0) * 3.7;
	float n = fract(sin(slice * 12.9898) * 43758.5453) - 0.5;
	VERTEX.xz += n * jitter * (0.35 + 1.4 * step(0.42, abs(n)));
}
void fragment() {
	float scan = 0.55 + 0.45 * step(0.5, fract(FRAGCOORD.y / 5.0 - TIME * 2.5));
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.3);
	vec3 c = mix(color.rgb, hot.rgb, heat);
	float a = reveal * reveal;
	ALBEDO = c * (0.9 + fres * 1.8) * scan * 2.1;
	ALPHA = a;
}
