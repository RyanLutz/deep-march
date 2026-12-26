shader_type spatial;
// Ancient gate sphere and toroid (system-sites_ancient_gate.md §6.2): a mirror that glows by heat.
// The game background is screen textures: the system sky (sun, nebula, planets) and the galaxy stars, so the "mirror" samples those at the
// screen position moved by the normal (a lens look), plus a rim. Heat adds emission over the mirror.

uniform sampler2D system_sky : source_color, hint_default_transparent, filter_linear;
uniform sampler2D galaxy : source_color, hint_default_black, filter_linear;
uniform vec3 fold_tint : source_color = vec3(0.0);   // folded shard: pair colour
uniform float fold = 0.0;                            // 1 = the reversed sky, with ripples (§6.4)
uniform vec3 heat_color : source_color = vec3(0.0);
uniform float heat_energy = 0.0;
uniform float mirror = 1.0;
uniform float lens = 0.3;
uniform float galaxy_gain = 2.5;
uniform float sky_gain = 1.3;
uniform float rim_power = 3.0;

void fragment() {
	vec2 bend = vec2(NORMAL.x, -NORMAL.y);
	vec2 wave = fold * 0.012 * vec2(sin(TIME * 1.7 + SCREEN_UV.y * 90.0), cos(TIME * 1.3 + SCREEN_UV.x * 110.0));
	vec2 uv = mix(SCREEN_UV + bend * lens, 1.0 - SCREEN_UV - bend * lens, fold) + wave;
	uv = 1.0 - abs(1.0 - mod(uv, 2.0));   // past the screen edge the picture turns back: no streaks
	// The galaxy picture has a wide view angle (GameCamera.MIRROR_FOV): the surface squeezes it as a mirror ball does.
	vec2 g = 0.5 + (SCREEN_UV - 0.5) * 0.35 + bend * 0.36;
	g = mix(g, 1.0 - g, fold) + wave;
	vec4 sys = texture(system_sky, uv);
	vec3 refl = sys.rgb * sky_gain + texture(galaxy, g).rgb * galaxy_gain * (1.0 - sys.a);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	// The background is nearly black: a faint horizon gradient and a bright rim show the shape.
	float up = NORMAL.y * 0.5 + 0.5;
	vec3 sky = vec3(0.012, 0.018, 0.034) * (0.25 + 0.9 * up) + vec3(0.45, 0.6, 0.9) * fres * 0.7;
	ALBEDO = vec3(0.6);
	METALLIC = 1.0;
	ROUGHNESS = mix(0.5, 0.08, mirror);
	EMISSION = (refl + sky + fold_tint * (0.22 + fres)) * mirror + heat_color * heat_energy;
}
