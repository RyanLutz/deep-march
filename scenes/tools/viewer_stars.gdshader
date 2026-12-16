shader_type sky;
// Deep-space background of the Ship Viewer (system-ship_viewer.md 3a): small stars of different brightness,
// fixed to the world (they do not move when the camera orbits). Two layers of random points on the sphere.

uniform vec4 background_color : source_color = vec4(0.004, 0.005, 0.010, 1.0);
uniform float star_scale = 90.0;     // cells across the sphere: more = more, smaller stars
uniform float density : hint_range(0.0, 1.0) = 0.07;   // share of cells that hold a star
uniform float star_size : hint_range(0.02, 0.5) = 0.22; // star radius, share of a cell
uniform float brightness = 1.8;
uniform float seed = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec3 dir, float scale, float layer_seed) {
	vec3 p = dir * scale;
	vec3 cell = floor(p) + layer_seed + seed;
	if (hash(cell) > density) {
		return vec3(0.0);
	}
	vec3 at = vec3(hash(cell + 1.7), hash(cell + 3.1), hash(cell + 5.3)) * 0.6 + 0.2;
	float d = length(fract(p) - at);
	float s = smoothstep(star_size, 0.0, d);
	vec3 tint = mix(vec3(1.0, 0.85, 0.7), vec3(0.7, 0.85, 1.0), hash(cell + 7.7));
	return tint * s * brightness * (0.25 + 0.75 * hash(cell + 9.1));
}

void sky() {
	vec3 c = background_color.rgb;
	c += stars(EYEDIR, star_scale, 0.0);
	c += stars(EYEDIR, star_scale * 2.3, 11.0) * 0.6;
	COLOR = c;
}
