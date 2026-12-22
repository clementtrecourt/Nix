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
};
void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * full;
    float d = 1e4;
    for (int i = 0; i < 7; i++) {
        float f = float(i), a = phase + 0.897598 * f + 0.62 * sin(phase * 1.4 + f * 1.7);
        float e = distance(p, ring * vec2(cos(a), sin(a))) - 9.0 - 4.0 * sin(phase * 2.0 + f);
        d = max(26.0, min(d, e)) - length(max(vec2(26.0) - vec2(d, e), 0.0));
    }
    float a = clamp(0.5 - d, 0.0, 1.0);
    vec3 col = accent.rgb * 0.75 + vec3(0.6) * exp(-pow((d + 1.6) / 1.4, 2.0));
    fragColor = (vec4(col, 1.0) * a + vec4(accent.rgb, 0.0) * 0.30 * exp(-max(0.0, d) / 12.0) * (1.0 - a)) * qt_Opacity;
}
