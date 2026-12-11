shader_type spatial;

// Vertex colour codes (system-ship.md §Faction colour scheme): each channel is on (> 0.5) or off.
// R = primary, G = secondary, R+G = glow, B = engine. Other codes fall back to primary.

uniform vec4 color_primary : source_color = vec4(0.3, 0.5, 0.7, 1.0);
uniform vec4 color_secondary : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0);
uniform float glow_strength = 2.0;
uniform vec4 engine_color : source_color = vec4(0.5, 0.75, 1.0, 1.0);
uniform float engine_strength = 4.0;
instance uniform float engine_throttle = 0.0;   // set by EngineStreamer

// Surface per slot: x roughness, y metallic, z clearcoat, w clearcoat roughness.
uniform vec4 surface_primary = vec4(0.5, 0.2, 0.0, 0.3);
uniform vec4 surface_secondary = vec4(0.5, 0.2, 0.0, 0.3);
// Rim per slot: x rim, y rim tint.
uniform vec2 rim_primary = vec2(0.0, 0.5);
uniform vec2 rim_secondary = vec2(0.0, 0.5);

// Nose glow of a generated ship (system-shipgen.md §12 decision 10): line segments in mesh space,
// set per nose mesh by FactionMaterial.for_mesh. pattern_shapes = 0 on every other mesh.
const int PATTERN_SEGMENTS = 256;   // NoseGlow.MAX_SEGMENTS
const int PATTERN_SHAPES = 6;       // NoseGlow.MAX_SHAPES
uniform int pattern_shapes = 0;
uniform int pattern_end[PATTERN_SHAPES];
uniform vec4 pattern_a[PATTERN_SEGMENTS];     // xyz end point, w glow half width
uniform vec4 pattern_b[PATTERN_SEGMENTS];
uniform vec2 pattern_size[PATTERN_SEGMENTS];  // lip size at each end: the unit of the distance outside the glow
uniform float pattern_line_width = 0.6;
uniform float pattern_fillet = 0.3;           // rounding where shapes meet

varying vec3 mesh_pos;
varying float outward;   // < 0 on the inside wall of the shell, which gets no glow

void vertex() {
    mesh_pos = VERTEX;
    outward = dot(NORMAL.xy, normalize(VERTEX.xy + vec2(0.0, 1e-5)));
}

// Distance field of zenith.glow(): below 0 = glow.
float pattern_field(vec3 p) {
    float field = 99.0;
    int i = 0;
    for (int s = 0; s < pattern_shapes; s++) {
        float best = 1e9;
        float half_width = 0.0;
        float size = 1.0;
        for (; i < pattern_end[s]; i++) {
            vec3 a = pattern_a[i].xyz;
            vec3 ab = pattern_b[i].xyz - a;
            float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
            float d = distance(p, a + ab * t);
            if (d < best) {
                best = d;
                half_width = mix(pattern_a[i].w, pattern_b[i].w, t);
                size = mix(pattern_size[i].x, pattern_size[i].y, t);
            }
        }
        float gap = best - half_width;
        float n = gap > 0.0 ? gap / size : gap / pattern_line_width;
        float h = max(pattern_fillet - abs(field - n), 0.0) / pattern_fillet;
        field = min(field, n) - h * h * pattern_fillet * 0.25;
    }
    return field;
}

void fragment() {
    vec3 k = step(vec3(0.5), COLOR.rgb);
    float glow = k.r * k.g * (1.0 - k.b);
    float engine = k.b * (1.0 - k.r) * (1.0 - k.g);
    float sec = k.g * (1.0 - k.r) * (1.0 - k.b);
    float prim = 1.0 - glow - engine - sec;

    if (pattern_shapes > 0 && outward > -0.2) {
        float n = pattern_field(mesh_pos);
        float edge = max(fwidth(n), 1e-4);
        float on = (1.0 - smoothstep(-edge, edge, n)) * prim;
        glow += on;
        prim -= on;
    }

    ALBEDO = color_primary.rgb * prim + color_secondary.rgb * sec
           + glow_color.rgb * glow + engine_color.rgb * engine;

    vec4 surf = mix(surface_primary, surface_secondary, sec);
    vec2 rim = mix(rim_primary, rim_secondary, sec);
    ROUGHNESS = surf.x;
    METALLIC = surf.y;
    CLEARCOAT = surf.z;
    CLEARCOAT_ROUGHNESS = surf.w;
    RIM = rim.x;
    RIM_TINT = rim.y;

    EMISSION = glow_color.rgb * glow * glow_strength + engine_color.rgb * engine * engine_strength * engine_throttle;
}
