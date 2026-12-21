shader_type spatial;
// Ancient gate sphere and toroid (system-sites_ancient_gate.md §6.2): a mirror that glows by heat.
// The game background is two screen textures (galaxy and system sky), so the "mirror" samples those at the
// screen position moved by the normal (a lens look), plus a rim. Heat adds emission over the mirror.

uniform sampler2D backdrop : source_color, hint_default_black, filter_linear;
uniform sampler2D system_sky : source_color, hint_default_transparent, filter_linear;
uniform vec3 heat_color : source_color = vec3(0.0);
uniform float heat_energy = 0.0;
uniform float mirror = 1.0;
uniform float lens = 0.3;
uniform float rim_power = 3.0;

void fragment() {
	vec2 uv = SCREEN_UV + vec2(NORMAL.x, -NORMAL.y) * lens;
	vec4 top = texture(backdrop, uv);
	vec3 refl = top.rgb + texture(system_sky, uv).rgb * (1.0 - top.a);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	// The background is nearly black, so a polished ball needs a faint sky to show a shape: a soft
	// horizon gradient (lighter toward the top of the view) and a bright rim.
	float up = NORMAL.y * 0.5 + 0.5;
	vec3 sky = vec3(0.10, 0.15, 0.26) * (0.25 + 0.9 * up) + vec3(0.45, 0.6, 0.9) * fres * 0.9;
	ALBEDO = vec3(0.85);
	METALLIC = 1.0;
	ROUGHNESS = mix(0.5, 0.08, mirror);
	EMISSION = (refl * (0.5 + 1.2 * fres) + sky) * mirror + heat_color * heat_energy;
}
