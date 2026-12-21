shader_type spatial;
// Shock ring of the ancient gate burst (system-sites_ancient_gate.md §6.2): bright, added to the picture.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 pulse_color : source_color = vec3(0.6, 0.8, 1.0);
uniform float strength = 0.0;

void fragment() {
	ALBEDO = pulse_color * strength;
}
