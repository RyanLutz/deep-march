shader_type spatial;
// Dark splinters of the spatial rift: each circles the tear and sinks into it, then starts again.
// INSTANCE_CUSTOM: start angle, start radius (0..1), depth (m), life phase.
render_mode unshaded, cull_back;

uniform vec2 reach = vec2(85.0, 134.0);
uniform vec3 rim_color : source_color = vec3(0.52, 0.2, 1.0);
uniform float spin = 0.07;

varying float v_near;
varying flat float v_facet;

mat3 rot(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	vec3 t = axis * (1.0 - c);
	return mat3(
		vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float life = fract(c.w + TIME / 45.0);
	float r = c.y * mix(1.0, 0.12, life * life);
	float a = c.x + TIME * spin * (1.0 + life);
	vec3 axis = normalize(vec3(sin(c.x * 3.0), cos(c.x * 5.0), sin(c.w * 20.0) + 0.1));
	mat3 tumble = rot(axis, TIME * (0.1 + 0.25 * c.w) + c.x);
	float size = smoothstep(0.0, 0.08, life) * smoothstep(1.0, 0.8, life);
	vec3 centre = vec3(cos(a) * r * reach.x, sin(a) * r * reach.y, mix(c.z, -6.0, life * life));
	size *= mix(3.5, 13.0, pow(fract(c.w * 7.31), 2.0));
	VERTEX = tumble * VERTEX * size + centre;
	NORMAL = tumble * NORMAL;
	v_facet = clamp(dot(NORMAL, vec3(-0.4, 0.75, 0.53)), 0.0, 1.0);
	v_near = 1.0 - smoothstep(0.1, 0.9, r);
}

void fragment() {
	// Lit from the tear: a violet face toward its axis, a dark body elsewhere.
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	ALBEDO = vec3(0.004, 0.003, 0.008) + vec3(0.035, 0.03, 0.065) * v_facet * v_facet
		+ rim_color * (fres * (0.35 + 0.8 * v_near));
}
