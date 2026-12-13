// Station view module outline (system-docking.md §12.3). Overlay material on module meshes:
// an inverted hull pushed out in screen space, so the line has the same width at any zoom.
// Per mesh: instance uniform `level` (0 off, 1 idle, 2 hover). Colours come from UITokens.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color_idle : source_color = vec4(1.0);
uniform vec4 color_hover : source_color = vec4(1.0);
uniform float width_px = 2.0;
uniform float width_hover_px = 4.0;
instance uniform float level = 0.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec2 dir = (PROJECTION_MATRIX * vec4(mat3(MODELVIEW_MATRIX) * NORMAL, 0.0)).xy;
	if (length(dir) > 0.0001) {
		float w = level > 1.5 ? width_hover_px : width_px;
		clip.xy += normalize(dir) * w * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	if (level < 0.5) {
		discard;
	}
	vec4 c = level > 1.5 ? color_hover : color_idle;
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
