shader_type spatial;
// Site kit parts (system-sites_kits.md): one shared material for every part. Vertex colour codes, each channel on or
// off: R paint, G bare metal, R+G light, B dark (burnt, openings), RGB second paint. Wear, scorch, plate shades and
// frost are noise in object space. Per-instance values: SiteKit.apply_look.

instance uniform vec3 paint : source_color = vec3(0.30, 0.27, 0.24);
instance uniform vec3 paint2 : source_color = vec3(0.50, 0.49, 0.45);
instance uniform vec3 metal : source_color = vec3(0.24, 0.25, 0.27);
instance uniform vec3 light : source_color = vec3(1.0, 0.75, 0.4);
instance uniform vec4 look_a = vec4(0.4, 0.0, 0.0, 0.0);   // wear, frost, light strength, flicker
instance uniform vec4 look_b = vec4(1.5, 0.0, 0.0, 0.0);   // detail size (m), second paint glow, seed

varying vec3 v_pos;
varying vec3 v_nrm;

float h31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
}

void fragment() {
	vec3 k = step(vec3(0.5), COLOR.rgb);
	float second = k.r * k.g * k.b;
	float lamp = k.r * k.g * (1.0 - k.b);
	float dark = k.b * (1.0 - k.r) * (1.0 - k.g);
	float bare = k.g * (1.0 - k.r) * (1.0 - k.b);

	vec3 q = v_pos / look_b.x + look_b.z * 7.3;
	float fine = vnoise(q * 3.1);
	float coarse = vnoise(q * 0.45);
	float wear = look_a.x;

	vec3 col = mix(paint, paint2, second);
	float chip = smoothstep(1.02 - wear * 0.55, 1.10 - wear * 0.55, fine * 0.6 + coarse * 0.6) * (1.0 - lamp) * (1.0 - look_b.y * second);
	float steel = max(bare, chip * (1.0 - dark));
	col = mix(col, metal, steel);
	col *= 0.78 + 0.44 * vnoise(q * 0.9 + 11.0);
	col *= mix(1.0, smoothstep(0.15, 0.75, coarse + 0.25 * fine), wear * 0.75);   // scorch
	col = mix(col, vec3(0.012, 0.012, 0.014), dark);

	float frost = look_a.y * smoothstep(0.35, 0.75, 0.55 * vnoise(q * 1.7 + 5.0) + 0.45 * (v_nrm.y * 0.5 + 0.5)) * (1.0 - lamp);
	col = mix(col, vec3(0.62, 0.74, 0.86), frost);

	float beat = 1.0;
	if (look_a.w > 0.0) {   // failing lights
		float t = TIME * 6.0 + look_b.z * 13.0 + floor(v_pos.y * 0.7) * 3.0;
		beat = mix(1.0, step(0.45, vnoise(vec3(t, floor(v_pos.x), 2.0))), look_a.w);
	}
	ALBEDO = mix(col, light, lamp);
	ROUGHNESS = mix(mix(0.85, 0.48, steel), 0.35, frost);
	METALLIC = 0.55 * steel * (1.0 - frost);
	EMISSION = light * lamp * look_a.z * beat + paint2 * second * look_b.y;
}
