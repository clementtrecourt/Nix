#version 440
// One folder opening out of another like a drop, or drawing back into it. Drawn twice: the child
// inside the drop, the parent around it. See-through parts stay so.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec2 full;
    vec2 centre;     // px
    float qt_Opacity;
    float open;      // 0 a point .. 1 everything
    float reach;     // px to the farthest corner
    float inner;     // 1 the child, 0 the parent
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 p = qt_TexCoord0 * full, v = p - centre;
    float r = length(v), a = atan(v.y, v.x), calm = 1.0 - open;
    vec2 n = v / max(r, 1.0);
    float edge = open * (reach + 50.0) + (9.0 * sin(a * 5.0 + open * 9.0) + 6.0 * sin(a * 8.0 - open * 13.0)) * smoothstep(0.0, 0.10, open) * (0.3 + calm);
    float d = r - edge, live = smoothstep(1.0, 0.75, open) * smoothstep(0.0, 0.06, open);
    float rim = exp(-pow(d / 30.0, 2.0)) * live;
    vec2 q = p - n * rim * (inner > 0.5 ? 22.0 : -14.0);
    if (inner > 0.5) q = (q - centre) / (1.0 - 0.10 * calm * calm) + centre;
    vec4 col = texture(source, clamp(q / full, 0.0, 1.0));
    float mask = clamp(0.5 - d, 0.0, 1.0);
    if (inner > 0.5) {
        float lip = exp(-pow((d + 1.5) / 1.4, 2.0)) * live * (0.45 + 0.55 * max(0.0, dot(n, vec2(-0.55, -0.84))));
        vec3 light = mix(accent.rgb, vec3(1.0), 0.45) * lip;
        fragColor = (col * smoothstep(0.0, 0.25, open) + vec4(light, lip * 0.8) + vec4(accent.rgb, 1.0) * 0.07 * live) * mask * qt_Opacity;
    } else fragColor = col * (1.0 - mask) * qt_Opacity;
}
