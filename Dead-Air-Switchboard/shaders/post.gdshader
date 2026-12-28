shader_type canvas_item;
// Film look over the whole frame: grain, vignette, frost creeping in from the edges, breath fog.
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float time_s = 0.0;
uniform float frost = 0.0;
uniform float breath = 0.0;
uniform float dread = 0.0;
uniform float grain = 0.05;
uniform float fade = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float ab = (0.0006 + dread * 0.004) * dot(c, c) * 4.0;
	vec3 col = vec3(texture(screen, uv + c * ab).r, texture(screen, uv).g, texture(screen, uv - c * ab).b);
	float v = dot(c, c);
	col *= 1.0 - smoothstep(0.12, 0.62, v) * (0.62 + dread * 0.3);
	if (frost > 0.001) {
		float e = max(abs(c.x), abs(c.y)) * 2.0;
		vec2 q = uv * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		q += (vec2(n2(q * 7.0), n2(q * 7.0 + 9.0)) - 0.5) * 0.10;
		float n = (1.0 - abs(n2(q * 16.0) * 2.0 - 1.0)) * 0.45 + (1.0 - abs(n2(q.yx * 37.0 + 3.0) * 2.0 - 1.0)) * 0.35 + n2(q * 80.0) * 0.2;
		float f = smoothstep(1.08 - frost * 0.5, 1.25 - frost * 0.35, e + n * 0.3 - 0.08);
		col = mix(col, vec3(0.68, 0.84, 1.0) * (0.55 + n * 0.5), f * 0.8);
	}
	float b = n2(vec2(uv.x * 5.0, uv.y * 4.0 + time_s * 0.6)) * smoothstep(0.55, 1.05, uv.y) * smoothstep(0.42, 0.05, abs(c.x));
	col = mix(col, vec3(0.75, 0.85, 0.95), b * breath * 0.45);
	col += (h(uv * 913.0 + fract(time_s) * 17.0) - 0.5) * grain;
	COLOR = vec4(mix(col, vec3(0.0), fade), 1.0);
}
