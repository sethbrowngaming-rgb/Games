shader_type spatial;
// Frost-Wraith / Whiteout Weaver body: additive, flickering, fresnel-lit "static" silhouette.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.72, 0.9, 1.0, 1.0);
uniform float visibility = 0.3;
uniform float flicker = 0.0;
uniform float scan_density = 60.0;

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	vec2 cell = floor(UV * vec2(24.0, 70.0)) + floor(TIME * 14.0);
	float n = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float scan = step(0.45, fract(UV.y * scan_density + TIME * 3.0));
	float a = visibility * (0.25 + fres * 1.1) * (0.55 + 0.45 * n) * (0.75 + 0.25 * scan);
	a *= 1.0 - flicker * step(0.55, n);
	ALBEDO = tint.rgb * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
