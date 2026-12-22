#version 440
// A ball of glass: what a file or a folder weighs.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    vec2 sun;
    float qt_Opacity;
    float hot;
    float has;       // a picture inside
    float deep;      // 0..1 how much colour
    float phase;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    float r = full.x * 0.5 - 2.0;
    vec2 c = (qt_TexCoord0 - 0.5) * full;
    float wob = 1.0 + 0.012 * sin(3.0 * atan(c.y, c.x) + phase);
    float l = length(c) * wob, d = l - r, x = clamp(l / r, 0.0, 1.0);
    vec2 n = c / max(length(c), 0.001);
    // Bent like the view through a drop, more towards the edge.
    vec2 uv = 0.5 + c / (2.0 * r) * (0.80 + 0.20 * x * x * x);
    vec3 col = accent.rgb * mix(0.10, 0.34, deep) * (0.65 + 0.75 * pow(x, 3.0));
    col = mix(col, texture(source, clamp(uv, 0.0, 1.0)).rgb * (0.80 - 0.25 * pow(x, 4.0)), has);
    // Where the name goes.
    col *= 1.0 - 0.45 * has * exp(-pow(c.y / (r * 0.34), 2.0)) * (1.0 - 0.6 * x);
    float up = max(0.0, dot(n, sun)), under = max(0.0, dot(n, -sun));
    col += accent.rgb * 0.30 * under * pow(x, 6.0);
    col += vec3(0.30) * exp(-pow(length(c / r - sun * 0.62) / 0.20, 2.0)) * (0.5 + 0.5 * hot);
    col += mix(accent.rgb, vec3(1.0), 0.45) * exp(-pow((d + 1.4) / 1.2, 2.0)) * (0.25 + 0.75 * up + 0.3 * under) * (0.6 + 0.6 * hot);
    fragColor = vec4(col, 0.93) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
