shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Heat haze (system-effects.md, DistortionAtomResource). A 1 x 1 mesh; its scale is the size in metres.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 color : source_color = vec4(1.0);
uniform float strength = 0.03;
uniform float ripples = 4.0;
uniform float ripple_speed = 1.0;
// true: a flat band along local Z (beam). false: a round disc that faces the camera.
uniform bool band = false;

varying float v_width;

void vertex() {
	v_width = length(MODEL_MATRIX[0].xyz);
	if (!band) {
		mat4 facing = mat4(
			normalize(INV_VIEW_MATRIX[0]) * v_width,
			normalize(INV_VIEW_MATRIX[1]) * v_width,
			normalize(INV_VIEW_MATRIX[2]) * v_width,
			MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	}
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge = band ? abs(p.x) : length(p);
	float fade = (1.0 - smoothstep(0.3, 1.0, edge)) * color.a;
	vec2 at = p * ripples * PI;
	float t = TIME * ripple_speed * TAU;
	vec2 wave = vec2(sin(at.y + t) + sin(at.x * 0.7 + at.y * 1.3 - t * 0.8), cos(at.x - t * 1.1) + sin(at.y * 0.6 - at.x * 1.2 + t * 0.7)) * 0.5;
	// Metres to a share of the screen at this depth. VERTEX is in view space.
	vec2 per_metre = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * 0.5
			/ (PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : max(-VERTEX.z, 0.001));
	ALBEDO = textureLod(screen_tex, SCREEN_UV + wave * strength * v_width * per_metre * fade, 0.0).rgb * mix(vec3(1.0), color.rgb, fade);
	ALPHA = smoothstep(0.0, 0.2, fade);
}
