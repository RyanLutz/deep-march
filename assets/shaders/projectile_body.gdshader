shader_type spatial;
render_mode unshaded;
// Body of a projectile (the `body` atom): core color in the middle, rim color at the edge.
// COLOR = rim_color, INSTANCE_CUSTOM = core_color.

varying vec4 core;

void vertex() {
	core = INSTANCE_CUSTOM;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = mix(COLOR.rgb, core.rgb, smoothstep(0.5, 0.95, facing));
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThan(c, vec3(0.04045))));
}
