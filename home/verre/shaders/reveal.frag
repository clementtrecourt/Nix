#version 440
// A new wallpaper spreading from a point like a drop: a wavering edge that bends what is under it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec2 full;
    vec2 centre;     // 0..1
    float qt_Opacity;
    float open;      // 0..1
    float reach;     // px to the farthest corner
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 p = qt_TexCoord0 * full, v = p - centre * full;
    float r = length(v), a = atan(v.y, v.x);
    vec2 n = v / max(r, 1.0);
    float calm = 1.0 - open;
    float edge = open * (reach + 60.0) + (9.0 * sin(a * 5.0 + open * 9.0) + 6.0 * sin(a * 8.0 - open * 13.0)) * smoothstep(0.0, 0.12, open) * (0.35 + calm);
    float d = r - edge;                       // < 0 inside the drop
    float rim = exp(-pow(d / 34.0, 2.0)) * smoothstep(1.0, 0.7, open);
    vec2 q = p - n * rim * 26.0;
    // It arrives slightly enlarged and settles.
    q = (q - full * 0.5) / (1.0 + 0.05 * calm) + full * 0.5;
    vec3 col = texture(source, q / full).rgb;
    col += rim * 0.10 + vec3(0.55) * exp(-pow((d + 1.5) / 1.4, 2.0)) * smoothstep(1.0, 0.7, open) * (0.4 + 0.6 * max(0.0, dot(n, vec2(-0.55, -0.84))));
    fragColor = vec4(col, 1.0) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
