#version 440
layout(location = 0) in vec2 uv;
layout(location = 1) in float gone;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 surface;
    vec4 accent;
    vec4 rect;
    vec2 to;
    float qt_Opacity;
    float t;
    float side;
    float squash;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 h = rect.zw * 0.5, q = abs(uv - 0.5) * rect.zw - h;
    float r = mix(20.0, min(h.x, h.y), smoothstep(0.0, 0.35, t));
    vec2 c = q + r;
    float d = length(max(c, 0.0)) + min(max(c.x, c.y), 0.0) - r;
    float a = clamp(0.5 - d / max(fwidth(d), 0.001), 0.0, 1.0);
    // The picture dissolves into the black of the frame, its colours last.
    vec4 tex = texture(source, uv);
    vec4 soft = textureLod(source, uv, 5.0);
    vec3 col = mix(tex.rgb, soft.rgb, smoothstep(0.1, 0.6, gone));
    col = mix(col, surface.rgb + accent.rgb * 0.10, smoothstep(0.35, 1.0, gone));
    float edge = clamp(-d / max(fwidth(d), 0.001), 0.0, 40.0);
    col += mix(accent.rgb, vec3(1.0), 0.4) * exp(-edge / 1.6) * 0.75 * smoothstep(0.02, 0.3, t);
    fragColor = vec4(col, 1.0) * a * qt_Opacity;
}
