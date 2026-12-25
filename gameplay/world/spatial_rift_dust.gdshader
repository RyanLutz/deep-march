shader_type particles;
// Dust of the spatial rift: born in an ellipse round the tear, spirals in ever faster, ends at its axis.
// Each particle is a streak along its motion, in the tear's plane.

uniform vec2 reach = vec2(90.0, 139.0);
uniform float half_length = 120.0;

float hash(uint n) {
	n = (n << 13U) ^ n;
	n = n * (n * n * 15731U + 789221U) + 1376312589U;
	return float(n & 0x7fffffffU) / float(0x7fffffffU);
}

vec3 path(uint id, float t) {
	float a = hash(id) * TAU;
	float r = mix(0.45, 1.0, hash(id + 1U));
	float k = t * t;
	a += 0.9 * k;
	vec3 from = vec3(cos(a) * r * reach.x, sin(a) * r * reach.y, (hash(id + 2U) - 0.5) * 60.0);
	vec3 to = vec3(0.0, sin(a) * r * half_length * 0.6, -4.0);
	return mix(from, to, k);
}

void start() {
	CUSTOM = vec4(0.0);
	TRANSFORM[3].xyz = path(NUMBER, 0.0);
	COLOR = vec4(0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float t = clamp(CUSTOM.y, 0.0, 1.0);
	uint id = NUMBER;
	vec3 pos = path(id, t);
	vec3 along = path(id, t + 0.02) - pos;
	vec3 up = normalize(along);
	vec3 side = normalize(cross(up, vec3(0.0, 0.0, 1.0)));
	float size = mix(0.4, 1.1, hash(id + 3U));
	TRANSFORM[0].xyz = side * size;
	TRANSFORM[1].xyz = up * size * (0.35 + 1.3 * t);
	TRANSFORM[2].xyz = cross(side, up);
	TRANSFORM[3].xyz = pos;
	COLOR = vec4(1.0, 1.0, 1.0, smoothstep(0.0, 0.2, t) * smoothstep(1.0, 0.85, t) * 0.6);
}
