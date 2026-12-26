shader_type spatial;
// Generated asteroids (system-asteroids.md): one shared material. Rock is dark and dull. Metal shows where
// the baked metal_mask (vertex colour R) is above 1 - richness, so a richer asteroid shows more metal from
// the same mesh. Strange: vein_mask (G) glows, crystals (B) are bright and faintly emissive.
// Values of the whole material: AsteroidGenConfig (data/asteroid_gen.tres). Per instance: set by
// AsteroidMeshBuilder.apply_look.

uniform vec3 metal_color : source_color = vec3(0.72, 0.62, 0.50);
uniform float rock_roughness : hint_range(0.0, 1.0) = 0.95;
uniform float ice_roughness : hint_range(0.0, 1.0) = 0.45;
uniform float metal_roughness : hint_range(0.0, 1.0) = 0.38;
uniform float metal_metallic : hint_range(0.0, 1.0) = 0.45;
uniform float metal_edge : hint_range(0.0, 0.5) = 0.08;
uniform float metal_full : hint_range(0.0, 1.0) = 0.4;   // mask threshold at richness 1
uniform float detail_scale = 6.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.35;
uniform float bump_strength : hint_range(0.0, 2.0) = 0.5;

// Two-shell mesher (radial_two_shell): vertex colour alpha is the shell id (0 rock, 1 second shell). The
// second shell is metal (colour R = metal height) or, with colour B = 1, a crystal cone. Richness lifts the
// metal shell outward through the rock (shell_lift x UV.x, UV.x = the mesh unit scale); the seam is the depth test.
uniform int shell_mode = 0;           // 0: metal mask blend, 1: two shells
uniform float shell_lift = 0.0;       // metal_amplitude x (metal_threshold - metal_full) + metal_min_offset, field units

instance uniform float richness : hint_range(0.0, 1.0) = 0.5;
instance uniform vec3 type_color : source_color = vec3(0.22, 0.20, 0.18);
instance uniform float metal_gain : hint_range(0.0, 1.0) = 1.0;   // 0: no metal channel (ice, strange)
instance uniform float gloss : hint_range(0.0, 1.0) = 0.0;        // 1: ice roughness
instance uniform vec3 vein_color : source_color = vec3(0.1, 0.9, 0.8);
instance uniform float vein_glow = 0.0;
instance uniform float crystal_gain = 0.35;                       // crystal albedo = vein_color x this
instance uniform float crystal_sink = 0.0;                        // unit radii a crystal sinks into the rock at richness 0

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

float fbm(vec3 p) {
	return vnoise(p) * 0.6 + vnoise(p * 2.3) * 0.4;
}

void vertex() {
	v_pos = VERTEX;   // unit mesh, object space
	v_nrm = NORMAL;
	if (shell_mode == 1 && COLOR.a > 0.5 && COLOR.b < 0.5) {
		VERTEX += normalize(VERTEX) * shell_lift * UV.x * richness * metal_gain;
	} else if (shell_mode == 1 && COLOR.a > 0.5) {
		VERTEX -= normalize(VERTEX) * crystal_sink * (1.0 - richness);
	}
}

void fragment() {
	vec3 q = v_pos * detail_scale;
	float n = fbm(q);
	float e = 0.05;
	vec3 g = vec3(fbm(q + vec3(e, 0.0, 0.0)) - n, fbm(q + vec3(0.0, e, 0.0)) - n, fbm(q + vec3(0.0, 0.0, e)) - n) / e;
	vec3 no = normalize(v_nrm);
	g -= no * dot(g, no);
	vec3 pn = normalize(no - g * bump_strength * 0.15);
	NORMAL = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(pn, 0.0))).xyz);

	float shade = mix(1.0, 2.0 * n, detail_strength);
	// Metal where the mask is above the richness threshold (soft edge).
	float thr = mix(1.0 + metal_edge, metal_full, richness);
	float m = smoothstep(thr - metal_edge, thr + metal_edge, COLOR.r) * metal_gain;
	if (shell_mode == 1) {
		m = (COLOR.a > 0.5 && COLOR.b < 0.5) ? metal_gain : 0.0;   // metal shell only; crystals use B below
	}
	vec3 rock = type_color * shade;
	vec3 metal = metal_color * (0.75 + 0.5 * n);
	vec3 albedo = mix(rock, metal, m);
	float rough = mix(mix(rock_roughness, ice_roughness, gloss), metal_roughness, m);

	float vein = smoothstep(0.35, 0.85, COLOR.g) * step(0.001, vein_glow);
	float crystal = COLOR.b;
	albedo = mix(albedo, vein_color * crystal_gain, crystal);
	rough = mix(rough, 0.25, crystal);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal_metallic * m;
	EMISSION = vein_color * vein_glow * (vein + 0.25 * crystal);
}
