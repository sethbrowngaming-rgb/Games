shader_type canvas_item;
// Full-screen CRT pass. The dial position drives the palette (amber low, phosphor high).
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float static_amt = 0.05;
uniform float dial_t = 0.5;
uniform float hurt = 0.0;
uniform float blackout = 0.0;
uniform float tear = 0.0;
uniform float pixel_h = 360.0;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 grid = vec2(pixel_h * res.x / res.y, pixel_h);
	vec2 uv = (floor(SCREEN_UV * grid) + 0.5) / grid;
	float row = floor(uv.y * 48.0);
	float band = step(0.995 - tear * 0.16, rnd(vec2(row, floor(TIME * 12.0))));
	uv.x += band * (rnd(vec2(row, 3.0)) - 0.5) * 0.06 * (0.3 + tear);
	float ca = 0.0010 + static_amt * 0.004 + hurt * 0.006;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;
	c *= mix(vec3(1.18, 0.88, 0.6), vec3(0.76, 1.12, 0.92), dial_t);
	float n = rnd(floor(SCREEN_UV * grid) + fract(TIME) * 61.0);
	c += (n - 0.5) * static_amt;
	c += band * tear * 0.12;
	c *= 0.90 + 0.10 * sin(SCREEN_UV.y * pixel_h * 6.2831);
	vec2 v = SCREEN_UV * 2.0 - 1.0;
	c *= 1.0 - dot(v, v) * 0.2;
	c = mix(c, vec3(0.55, 0.02, 0.02), clamp(hurt * (0.15 + dot(v, v) * 0.45), 0.0, 0.8));
	c = mix(c, vec3(0.0), blackout);
	COLOR = vec4(c, 1.0);
}
