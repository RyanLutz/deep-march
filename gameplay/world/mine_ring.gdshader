shader_type spatial;
// Trigger ring of a mine, shown after a scan: faint, flat, additive, unshaded.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 ring_color : source_color = vec4(0.8, 0.25, 0.2, 0.25);

void fragment() {
	ALBEDO = ring_color.rgb * ring_color.a;
}
