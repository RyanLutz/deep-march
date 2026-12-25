shader_type spatial;
// The tear of the spatial rift (system-exploration.md "Spatial rift: look"): one quad. Inside the jagged
// outline a dark window with stars at three depths behind the sheet (parallax) and inner rims (throat);
// outside a hot edge, side cracks and a soft halo. Premultiplied: the window covers, the glow adds.
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never;

uniform float half_length = 120.0;
uniform float half_width = 25.0;
uniform vec3 edge_color : source_color = vec3(0.52, 0.2, 1.0);
uniform vec3 core_color : source_color = vec3(0.9, 0.8, 1.0);
uniform float glow_strength = 1.0;
uniform float spin = 0.07;
uniform float seed = 0.0;

varying vec3 v_pos;
varying vec3 v_cam;

void vertex() {
	v_pos = VERTEX;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Linear value noise, -1..1: the kinks make the jagged outline.
float jag(float x, float salt) {
	float i = floor(x);
	return mix(hash(vec2(i, salt)), hash(vec2(i + 1.0, salt)), x - i) * 2.0 - 1.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Signed sideways distance (m) to the tear outline without its teeth: the soft halo uses it, so the
// teeth do not draw horizontal bands.
float soft(vec2 p) {
	float y = p.y / half_length;
	float w = pow(max(1.0 - y * y, 0.0), 1.15) * half_width * 0.95;
	float d = abs(p.x - jag(y * 2.3, seed) * 0.55 * half_width) - w;
	float over = (abs(y) - 1.0) * half_length;
	return over > 0.0 ? length(vec2(d, over)) : d;
}

// Signed distance (m, sideways) to the tear outline; negative inside.
float tear(vec2 p) {
	float y = p.y / half_length;
	float t = TIME * 0.12;
	float centre = (jag(y * 2.3, seed) * 0.55 + jag(y * 6.0, seed + 1.0) * 0.22) * half_width;
	float side = p.x < centre ? 2.0 : 3.0;
	float w = pow(max(1.0 - y * y, 0.0), 1.15) * half_width;
	w *= 0.98 + 0.42 * jag(y * 7.0 + t * side * 0.5, seed + side)
		+ 0.24 * jag(y * 19.0 - t * 2.0, seed + side + 5.0)
		+ 0.1 * jag(y * 53.0 + t * 4.0, seed + side + 9.0);
	float d = abs(p.x - centre) - max(w, 0.0);
	// Beyond the tips the distance grows with y.
	float over = (abs(y) - 1.0) * half_length;
	return over > 0.0 ? length(vec2(d, over)) : d;
}

// Thin jagged fissures that leave the tear sideways.
float cracks(vec2 p, float px) {
	float light = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = float(i) * 7.0 + seed;
		float side = (i % 2 == 0) ? 1.0 : -1.0;
		float y0 = (hash(vec2(k, 1.0)) * 1.4 - 0.7) * half_length;
		float reach = half_width * (1.3 + 1.6 * hash(vec2(k, 2.0)));
		float u = p.x * side / reach;
		if (u < 0.0 || u > 1.0) {
			continue;
		}
		float slope = (hash(vec2(k, 3.0)) - 0.5) * 1.4;
		float y = y0 + slope * u * reach + (jag(u * 7.0, k) * 0.11 + jag(u * 19.0, k + 4.0) * 0.04) * reach * u;
		float thick = max(0.9 * (1.0 - u), px * 0.6);
		light += exp(-abs(p.y - y) / thick) * (1.0 - u) * (1.0 - u)
			* (0.7 + 0.3 * sin(TIME * (1.0 + hash(vec2(k, 4.0))) - u * 9.0));
	}
	return light;
}

// Stars on a jittered grid; `px` (m) keeps them at least about a pixel wide.
float stars(vec2 p, float cell, float px, float salt) {
	vec2 g = p / cell;
	vec2 i = floor(g);
	vec2 o = vec2(hash(i + salt), hash(i + salt + 17.0)) * 0.6 + 0.2;
	float bright = pow(hash(i + salt + 31.0), 3.0);
	return smoothstep(1.0, 0.0, length((g - i - o) * cell) / max(px * 1.4, 0.9)) * bright
		* (0.8 + 0.2 * sin(TIME * 2.0 + bright * 40.0));
}

vec2 turn(vec2 p, float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
}

void fragment() {
	vec2 p = v_pos.xy;
	vec3 rd = normalize(v_pos - v_cam);
	vec2 slope = rd.xy / max(-rd.z, 0.15);   // shift per metre of depth behind the sheet
	float px = length(fwidth(p)) * 0.7;
	float d = tear(p);
	float y = p.y / half_length;
	float fade_y = smoothstep(1.3, 0.85, abs(y));
	float flicker = 0.82 + 0.3 * noise(vec2(p.y * 0.09 - TIME * 1.7, seed + TIME * 0.6));

	// Edge: hot thin line, violet body, soft falloff.
	float line = exp(-pow(d / max(1.0, px * 0.9), 2.0));
	float body = exp(-abs(d) / max(3.0, px * 1.5));
	float halo = exp(-max(soft(p), 0.0) / 14.0) * smoothstep(-1.0, 4.0, d);
	float wisp = 0.55 + 0.9 * noise(vec2(p.x * 0.07 + seed, p.y * 0.035 - TIME * 0.15));
	vec3 glow = core_color * line * 1.25 + edge_color * (body * 1.1 + halo * halo * 0.25 + halo * wisp * 0.28);
	float crack = cracks(p, px) * step(0.0, d);
	glow += mix(edge_color, core_color, clamp(crack, 0.0, 1.0)) * crack * 1.7;
	glow *= glow_strength * flicker * fade_y;

	float inside = smoothstep(px, -px, d);
	vec3 window = vec3(0.0);
	if (inside > 0.0) {
		// The view bends near the edge and turns slowly round the middle.
		float bend = exp(d / 9.0);
		vec2 warp = vec2(noise(p * 0.05 + seed + TIME * 0.05), noise(p * 0.05 - TIME * 0.04)) * 14.0 - 7.0;
		warp.x -= clamp(p.x / half_width, -1.0, 1.0) * bend * 16.0;
		window = vec3(0.002, 0.001, 0.008);
		vec2 far = turn(p + slope * 170.0 + warp * 2.0, TIME * spin * 0.5);
		float cloud = noise(far * 0.018 + seed) * 0.65 + noise(far * 0.047 - seed) * 0.35;
		window += mix(vec3(0.0, 0.16, 0.3), vec3(0.22, 0.02, 0.3), smoothstep(0.3, 0.7, noise(far * 0.012 + 9.0)))
			* pow(smoothstep(0.25, 0.85, cloud), 2.0) * 0.55;
		window += vec3(0.55, 0.65, 1.0) * stars(far, 6.0, px, seed) * 1.8;
		window += vec3(0.85, 0.75, 1.0) * stars(turn(p + slope * 70.0 + warp, TIME * spin), 11.0, px, seed + 3.0) * 2.6;
		window += vec3(1.0, 0.92, 0.85) * stars(turn(p + slope * 22.0 + warp * 0.6, TIME * spin * 1.5), 17.0, px, seed + 7.0) * 3.2;
		// Throat: the outline again, deeper and dimmer.
		for (int i = 1; i <= 3; i++) {
			float depth = float(i) * 11.0;
			vec2 q = (p + slope * depth) * vec2(1.0 + float(i) * 0.16, 1.0 + float(i) * 0.035);
			window += edge_color * exp(-abs(tear(q)) / (1.2 + float(i))) * (0.8 / float(i * i)) * glow_strength;
		}
		window += edge_color * bend * 0.12;
	}

	// The halo must end inside the quad.
	float rim_fade = smoothstep(0.5, 0.32, abs(UV.x - 0.5)) * smoothstep(0.5, 0.42, abs(UV.y - 0.5));
	ALBEDO = window * inside + glow * rim_fade;
	ALPHA = inside;
}
