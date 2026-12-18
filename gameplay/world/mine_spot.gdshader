shader_type spatial;
// The red spot of a mine (system-sites_hazard.md "Mine: look, blink and sound"): a short flash every
// blink_period seconds. Each mine has its own phase, period and level (instance values), so one shared
// mesh and material draw the whole field and no script runs per frame.
render_mode unshaded, shadows_disabled, fog_disabled;

instance uniform vec3 spot_color : source_color = vec3(0.6, 0.2, 0.15);
instance uniform float blink_phase = 0.0;    // 0..1 share of the period
instance uniform float blink_period = 4.0;   // s
instance uniform float blink_flash = 0.1;    // s
instance uniform float blink_level = 1.0;    // brightness; above the glow threshold it blooms

void fragment() {
	float c = fract(TIME / blink_period + blink_phase);
	float f = blink_flash / blink_period;
	float on = 1.0 - smoothstep(f * 0.5, f, c);
	ALBEDO = spot_color * blink_level * on;
}
