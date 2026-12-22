#version 440
// A cover set in a slab of glass: its rim bends the picture, a sheen slides as it turns.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;       // with the margin its shadow needs
    vec2 sun;
    float qt_Opacity;
    float pad;
    float tilt;      // -1..1
    float chosen;    // 0..1
    float has;       // 0 = no picture: tinted glass
    float shine;     // 0..1 a band of light crosses it once
};
layout(binding = 1) uniform sampler2D source;
float box(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
    vec2 p = qt_TexCoord0 * full, h = full * 0.5 - pad, c = p - full * 0.5;
    float d = box(c, h, 24.0);
    vec2 n = vec2(dFdx(d), dFdy(d));
    n /= max(length(n), 0.0001);
    float rim = exp(min(0.0, d) / 9.0);
    vec2 uv = (c - n * rim * 13.0) / (2.0 * h) + 0.5;
    vec3 blank = mix(accent.rgb * 0.42, accent.rgb * 0.07, uv.y) + accent.rgb * 0.05 * sin(uv.y * 26.0 + 5.0 * sin(uv.x * 4.0));
    vec3 col = mix(blank, texture(source, clamp(uv, 0.002, 0.998)).rgb, has);
    col *= mix(0.50, 1.0, chosen);
    float band = uv.x * 0.8 + uv.y * 0.38 - (0.6 + tilt * 0.9);
    col += (0.05 + 0.13 * chosen) * exp(-pow(band / 0.13, 2.0)) + 0.06 * exp(-pow((band - 0.26) / 0.04, 2.0));
    float pass = exp(-pow((uv.x * 0.8 + uv.y * 0.38 + 0.35 - shine * 1.9) / 0.10, 2.0)) * smoothstep(0.0, 0.1, shine) * smoothstep(1.0, 0.9, shine);
    col += pass * (0.30 + 0.5 * rim);
    float lit = 0.22 + 0.78 * max(0.0, dot(n, sun)) + 0.3 * max(0.0, dot(n, -sun));
    col += mix(accent.rgb, vec3(1.0), 0.45) * lit * (0.35 + 0.65 * chosen) * exp(-pow((d + 1.3) / 1.1, 2.0));
    float a = clamp(0.5 - d, 0.0, 1.0);
    float out_ = max(0.0, d);
    float shade = 0.55 * exp(-out_ / 13.0) * smoothstep(pad, pad * 0.5, out_);
    vec3 halo = accent.rgb * 0.30 * chosen * exp(-out_ / 10.0) * smoothstep(pad, pad * 0.5, out_);
    fragColor = vec4(mix(halo, col, a), max(a, shade)) * qt_Opacity;
}
