#version 440
// A glass filled to `level`: two waves, a bright surface, a few bubbles, light on the wall.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    float qt_Opacity;
    float level;
    float phase;
    float swing;     // extra wave height while the level moves
};
float box(vec2 p, vec2 h, float r) {
    vec2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float hash(float n) { return fract(sin(n * 91.7) * 4375.5); }
void main() {
    vec2 p = qt_TexCoord0 * full, h = full * 0.5;
    float d = box(p - h, h - 1.0, min(h.x, 26.0));
    float wall = clamp(0.5 - d, 0.0, 1.0);
    float x = p.x / full.x * 6.2832, y = full.y - p.y;
    float at = 6.0 + level * (full.y - 16.0);
    float amp = 1.6 + swing * 7.0;
    float front = at + amp * sin(x + phase), back = at + amp * sin(x * 1.3 - phase * 0.8 + 2.0) + 2.0;
    float inFront = clamp(front - y + 0.5, 0.0, 1.0), inBack = clamp(back - y + 0.5, 0.0, 1.0);
    float deep = clamp(1.0 - y / max(at, 1.0), 0.0, 1.0);
    vec3 col = vec3(0.055) + accent.rgb * 0.05;
    col = mix(col, accent.rgb * 0.42, inBack);
    col = mix(col, accent.rgb * (0.95 - 0.40 * deep), inFront);
    col += vec3(0.35) * exp(-pow((front - y - 1.0) / 1.1, 2.0));
    for (int i = 0; i < 5; i++) {
        float f = float(i);
        float rise = fract(phase * (0.018 + 0.012 * hash(f + 3.0)) + hash(f));
        vec2 c = vec2(full.x * (0.2 + 0.6 * hash(f + 7.0)) + 2.5 * sin(phase * 0.7 + f), rise * at);
        float b = distance(vec2(p.x, y), c) - (1.2 + 1.8 * hash(f + 11.0));
        col += vec3(0.22) * clamp(0.5 - b, 0.0, 1.0) * inFront * (1.0 - rise);
    }
    // Reflection down the left wall, and the lip of the glass.
    col += vec3(0.16) * exp(-pow((p.x - full.x * 0.17) / 2.4, 2.0)) * smoothstep(16.0, 34.0, p.y) * smoothstep(12.0, 40.0, y);
    col += mix(accent.rgb, vec3(1.0), 0.4) * 0.30 * exp(-pow((d + 1.0) / 0.9, 2.0)) * (0.45 + 0.55 * clamp(1.0 - p.y / full.y, 0.0, 1.0));
    fragColor = vec4(col, 1.0) * wall * qt_Opacity;
}
