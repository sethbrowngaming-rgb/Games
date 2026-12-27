shader_type spatial;
render_mode unshaded;
// Oscilloscope: three traces. VOICE (top), PULSE (middle), WIND (bottom).
uniform float time_s = 0.0;
uniform float live = 0.0;
uniform float voice = 0.0;
uniform float ghost = 0.0;
uniform float wind = 0.0;
uniform float noise = 0.0;
uniform float bpm = 0.0;
uniform float beat = 0.0;      // running beat phase
uniform float power = 1.0;
float h(float p) { return fract(sin(p * 127.1) * 43758.5); }
float n1(float p) { float i = floor(p), f = fract(p); return mix(h(i), h(i + 1.0), f*f*(3.0-2.0*f)) * 2.0 - 1.0; }
float line(float y, float v, float w) { float d = abs(y - v); return exp(-d * d / (w * w)) + 0.25 * exp(-d * 26.0); }
float wave(float x, float t) { return (sin(x * 46.0 + t * 31.0) * 0.5 + sin(x * 83.0 - t * 23.0) * 0.3 + n1(x * 60.0 + t * 40.0) * 0.45) * sin(x * 3.14159); }
float ecg(float ph) { float p = fract(ph); return exp(-pow((p - 0.2) * 40.0, 2.0)) * 1.0 - exp(-pow((p - 0.25) * 42.0, 2.0)) * 0.45 + exp(-pow((p - 0.45) * 16.0, 2.0)) * 0.22; }
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 c = uv - 0.5;
	uv = 0.5 + c * (1.0 + dot(c, c) * 0.18);
	float g = 0.0;
	float fuzz = n1(uv.x * 190.0 + time_s * 71.0) * noise;
	float v = 0.80 + wave(uv.x, time_s) * voice * 0.13 + fuzz * 0.05;
	g += line(uv.y, v, 0.007) * live;
	if (ghost > 0.5) g += line(uv.y, 0.80 + wave(uv.x - 0.07, time_s - 0.16) * voice * 0.13 - 0.028, 0.006) * 0.75 * live;
	float p = bpm > 1.0 ? ecg(uv.x * 2.4 + beat) * 0.14 : 0.0;
	float pg = line(uv.y, 0.45 + p + fuzz * 0.045, 0.008);
	if (ghost > 0.5) pg += line(uv.y, 0.45 + ecg(uv.x * 2.4 + beat - 0.16) * 0.11, 0.006) * 0.7;
	g += pg * live;
	float w = n1(uv.x * 34.0 + time_s * 9.0) * 0.5 + n1(uv.x * 90.0 - time_s * 14.0) * 0.5;
	g += line(uv.y, 0.15 + w * wind * 0.10 + fuzz * 0.03, 0.007) * live;
	if (live < 0.5) g += line(uv.y, 0.5 + fuzz * 0.03, 0.007) * 0.7;
	vec2 gr = abs(fract(uv * vec2(10.0, 6.0)) - 0.5);
	float grid = smoothstep(0.47, 0.5, max(gr.x, gr.y)) * 0.12;
	float edge = smoothstep(0.5, 0.42, max(abs(c.x), abs(c.y)));
	vec3 col = vec3(0.01, 0.055, 0.03) + vec3(0.12, 0.9, 0.35) * grid + vec3(0.35, 1.0, 0.5) * g * 1.15;
	col *= 0.86 + 0.14 * sin(uv.y * 420.0);
	ALBEDO = mix(vec3(0.01, 0.02, 0.015), col * edge, power);
}
