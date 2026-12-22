#version 440
// The scene of a game, spreading like a drop from where it was chosen, dark where text goes.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    vec2 centre;     // 0..1
    vec2 drift;      // px
    float qt_Opacity;
    float open;
    float reach;
    float soft;      // 0 sharp .. 1 only its colours
    float dim;
    float aim;       // -1 title on the left, 0 middle, 1 right
};
layout(binding = 1) uniform sampler2D source;
vec3 look(vec2 uv) {
    float lod = soft * 6.0, r = 0.014 * soft;
    if (soft < 0.02) return texture(source, uv).rgb;
    vec3 c = textureLod(source, uv, lod).rgb * 2.0;
    for (int i = 0; i < 8; i++) { float a = 0.785398 * float(i); c += textureLod(source, uv + r * vec2(cos(a), 1.7 * sin(a)), lod).rgb; }
    return c / 10.0;
}
void main() {
    vec2 p = qt_TexCoord0 * full, v = p - centre * full;
    float r = length(v), a = atan(v.y, v.x), calm = 1.0 - open;
    vec2 n = v / max(r, 1.0);
    float edge = open * (reach + 60.0) + (12.0 * sin(a * 5.0 + open * 9.0) + 8.0 * sin(a * 8.0 - open * 13.0)) * smoothstep(0.0, 0.12, open) * (0.35 + calm);
    float d = r - edge, rim = exp(-pow(d / 40.0, 2.0)) * smoothstep(1.0, 0.7, open);
    vec2 q = (p - n * rim * 34.0 - full * 0.5) / (1.05 + 0.06 * calm) + full * 0.5 + drift;
    vec3 col = look(clamp(q / full, 0.001, 0.999));
    float y = p.y / full.y, x = abs(p.x / full.x - 0.5) * 2.0;
    col *= mix(1.0, 0.10, smoothstep(0.42, 1.0, y)) * (1.0 - 0.55 * smoothstep(0.24, 0.0, y)) * (1.0 - 0.35 * x * x);
    // Behind the title.
    vec2 t = (qt_TexCoord0 - vec2(0.5 + 0.255 * aim, 0.38)) * vec2(3.0, 4.4);
    col *= 1.0 - 0.52 * exp(-dot(t, t));
    col = mix(col, accent.rgb * dot(col, vec3(0.3, 0.59, 0.11)), 0.18) * (1.0 - dim);
    col += rim * 0.10 + vec3(0.6) * exp(-pow((d + 1.5) / 1.5, 2.0)) * smoothstep(1.0, 0.7, open);
    fragColor = vec4(col, 1.0) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
