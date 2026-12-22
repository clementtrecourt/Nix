#version 440
// A picture as a small print under glass, or tinted glass where there is none.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    vec2 sun;
    float qt_Opacity;
    float radius;
    float has;       // 0..1 there is a picture
    float hot;       // 0..1 under the pointer or chosen
    float tint;      // of the glass without picture
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 h = full * 0.5, c = qt_TexCoord0 * full - h, q = abs(c) - h + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    vec2 n = vec2(dFdx(d), dFdy(d));
    n /= max(length(n), 0.0001);
    float rim = exp(min(0.0, d) / 5.0);
    vec2 uv = clamp((c - n * rim * 5.0) / full + 0.5, 0.002, 0.998);
    vec4 pic = texture(source, uv);
    vec3 glass = accent.rgb * tint * mix(1.25, 0.55, uv.y);
    vec4 col = mix(vec4(glass, 0.94), vec4(pic.rgb + glass * 0.5 * (1.0 - pic.a), max(pic.a, 0.55)), has);
    float band = uv.x * 0.8 + uv.y * 0.4 - 0.25 - 0.5 * hot;
    col.rgb += (0.03 + 0.09 * hot) * exp(-pow(band / 0.12, 2.0));
    float lit = 0.20 + 0.80 * max(0.0, dot(n, sun)) + 0.30 * max(0.0, dot(n, -sun));
    float lip = exp(-pow((d + 1.1) / 0.9, 2.0)) * lit * (0.40 + 0.60 * hot);
    col.rgb += mix(accent.rgb, vec3(1.0), 0.45) * lip;
    fragColor = vec4(col.rgb, max(col.a, lip)) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
