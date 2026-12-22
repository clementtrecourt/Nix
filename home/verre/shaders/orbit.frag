#version 440
// Drops running around in a circle, catching up with each other: something is starting.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    float qt_Opacity;
    float phase;
    float ring;      // radius
    float part;      // 0..1 how far along, 0 = nobody knows
};
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * full;
    float d = 1e4;
    for (int i = 0; i < 7; i++) {
        float f = float(i), a = phase + 0.897598 * f + 0.62 * sin(phase * 1.4 + f * 1.7);
        float e = distance(p, ring * vec2(cos(a), sin(a))) - 9.0 - 4.0 * sin(phase * 2.0 + f);
        d = max(26.0, min(d, e)) - length(max(vec2(26.0) - vec2(d, e), 0.0));
    }
    // How far along: a stream filling the circle from the top, on a faint track.
    float turn = atan(p.x, -p.y) / 6.2831853;
    turn += turn < 0.0 ? 1.0 : 0.0;
    vec2 end = ring * vec2(sin(part * 6.2831853), -cos(part * 6.2831853));
    float on = turn < part ? abs(length(p) - ring) : min(distance(p, vec2(0.0, -ring)), distance(p, end));
    float stream = on - 4.5 * smoothstep(0.0, 0.02, part);
    float track = clamp(1.2 - abs(length(p) - ring), 0.0, 1.0) * 0.22 * smoothstep(0.0, 0.02, part);
    if (part > 0.0) d = max(12.0, min(d, stream)) - length(max(vec2(12.0) - vec2(d, stream), 0.0));
    float a = clamp(0.5 - d, 0.0, 1.0);
    vec3 col = accent.rgb * 0.75 + vec3(0.6) * exp(-pow((d + 1.6) / 1.4, 2.0));
    a = max(a, track);
    fragColor = (vec4(col, 1.0) * a + vec4(accent.rgb, 0.0) * 0.30 * exp(-max(0.0, d) / 12.0) * (1.0 - a)) * qt_Opacity;
}
