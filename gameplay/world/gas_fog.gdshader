shader_type fog;
// Gas cloud fog (system-sites_hazard.md): density = noise x radial envelope, the same field the server
// uses for drag (ZoneField). The noise texture covers the square [-radius, radius] around the centre.

uniform sampler2D noise_tex : filter_linear, repeat_disable;
uniform sampler2D falloff_tex : filter_linear, repeat_disable;   // envelope by 1 - d / radius
uniform vec3 center = vec3(0.0);
uniform float radius = 1000.0;
uniform float contrast = 1.0;
uniform float density_scale = 0.002;
uniform vec3 fog_color : source_color = vec3(0.4, 0.8, 0.8);

void fog() {
	vec2 d = WORLD_POSITION.xz - center.xz;
	float k = clamp(1.0 - length(d) / radius, 0.0, 1.0);
	float env = textureLod(falloff_tex, vec2(k, 0.5), 0.0).r;
	float n = textureLod(noise_tex, d / (2.0 * radius) + 0.5, 0.0).r;
	float dens = clamp((n - 0.5) * contrast + 0.5, 0.0, 1.0) * env;
	DENSITY = dens * density_scale;
	ALBEDO = fog_color;
}
