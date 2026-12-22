#version 440
// The bottom of the frame rippling with the music, faded out before the corners.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 surface;
    vec4 accent;
    vec2 full;
    float qt_Opacity;
    float edge;
    float inset;
    float level;     // 0..1
    float phase;
};
void main() {
    vec2 p = qt_TexCoord0 * full;
    float x = p.x / full.x;
    float sides = smoothstep(inset, inset + full.x * 0.22, min(p.x, full.x - p.x));
    float w = 0.5 + 0.5 * (0.5 * sin(x * 19.0 + phase) + 0.3 * sin(x * 37.0 - phase * 1.7) + 0.2 * sin(x * 61.0 + phase * 2.3));
    float top = level * sides * (full.y - edge - 2.0) * w;
    float d = (full.y - edge - top) - p.y;
    float alpha = clamp(0.5 - d, 0.0, 1.0);
    float glow = exp(-pow((d + 1.6) / 1.2, 2.0)) * smoothstep(0.5, 4.0, top) * 0.8;
    // Above the frame's own edge only: this window must not cover the frame's progress line.
    alpha *= smoothstep(0.0, 0.6, top);
    fragColor = vec4(mix(surface.rgb, accent.rgb, glow), 1.0) * alpha * qt_Opacity;
}
