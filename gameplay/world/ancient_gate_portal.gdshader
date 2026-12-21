shader_type spatial;
// Disc in the hole of the ancient gate toroid (system-sites_ancient_gate.md §6.2): the destination's system
// sky (a second SystemSky) at the screen position, so the hole is a window. Edge glow in the heat colour.
render_mode unshaded, cull_disabled, depth_draw_always;

uniform sampler2D portal_sky : source_color, hint_default_black, filter_linear;
uniform vec3 edge_color : source_color = vec3(0.5, 0.7, 1.0);
uniform float fade = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	vec2 uv = SCREEN_UV + p * 0.015 * sin(TIME * 1.3 + r * 9.0);
	vec4 s = texture(portal_sky, uv);
	float edge = smoothstep(0.8, 1.0, r);
	ALBEDO = (s.rgb + edge * edge_color * 1.5) * fade;
	ALPHA = fade;
}
