#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 boxSize;
    vec2 crop;
    float sliceWidth;
    float skew;
    float borderWidth;
    vec4 borderColor;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * boxSize;
    float edge = min(sliceWidth * 0.5 - abs(p.x - skew * p.y),
                     boxSize.y * 0.5 - abs(p.y));
    float aa = max(fwidth(edge), 0.001);
    float coverage = smoothstep(-aa * 0.5, aa * 0.5, edge);
    vec4 photo = texture(source, (qt_TexCoord0 - 0.5) * crop + 0.5);
    float border = clamp((borderWidth - edge) / aa + 0.5, 0.0, 1.0);
    fragColor = mix(photo, borderColor, border) * coverage * qt_Opacity;
}
