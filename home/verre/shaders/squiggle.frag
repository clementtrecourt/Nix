#version 440
// Track position: the part already played ripples, the rest is a flat line.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec4 rest;
    vec2 full;
    float qt_Opacity;
    float value;
    float phase;
    float amp;
};
void main() {
    vec2 p = qt_TexCoord0 * full;
    float r = 2.2, head = r + value * (full.x - 2.0 * r), mid = full.y * 0.5;
    float a = amp * smoothstep(0.0, 16.0, p.x) * smoothstep(0.0, 20.0, head - p.x);
    float y = mid + a * sin(p.x * 0.24 - phase);
    float slope = a * 0.24 * cos(p.x * 0.24 - phase);
    float played = p.x <= head ? abs(p.y - y) / sqrt(1.0 + slope * slope) : distance(p, vec2(head, mid));
    if (p.x < r) played = distance(p, vec2(r, mid));
    float left = p.x > full.x - r ? distance(p, vec2(full.x - r, mid)) : abs(p.y - mid);
    float on = clamp(r + 0.5 - played, 0.0, 1.0);
    float knob = clamp(6.5 - distance(p, vec2(head, mid)), 0.0, 1.0);
    float off = clamp(r - left, 0.0, 1.0) * step(head + 9.0, p.x) * rest.a;
    vec4 c = vec4(rest.rgb, 1.0) * off;
    c = mix(c, vec4(accent.rgb, 1.0), max(on, knob));
    fragColor = c * qt_Opacity;
}
