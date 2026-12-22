#version 440
// A window running into the frame: the side near `to` goes first and narrows to a thread.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out float gone;
layout(location = 2) out vec2 spot;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 surface;
    vec4 accent;
    vec4 rect;       // the window on screen
    vec2 to;         // where it lands
    float qt_Opacity;
    float t;         // 0 window .. 1 drop
    float side;      // 0 top, 1 bottom, 2 left, 3 right
    float squash;    // spread sideways on landing
    float glass;     // how much of the wallpaper shows where the window is dark
    vec2 full;       // of the screen
};
void main() {
    uv = qt_MultiTexCoord0;
    bool flat_ = side < 1.5;
    float near = side < 0.5 ? 1.0 - uv.y : side < 1.5 ? uv.y : side < 2.5 ? 1.0 - uv.x : uv.x;
    float pinch = smoothstep(0.0, 1.0, t * 2.1 - (1.0 - near) * 0.75);
    float k = clamp(t * 1.6 - (1.0 - near) * 0.6, 0.0, 1.0);
    float run = k * k * (3.0 - 2.0 * k) * smoothstep(0.12, 0.5, t);
    vec2 p = rect.xy + uv * rect.zw;
    float u = (flat_ ? uv.x : uv.y) - 0.5;
    float sway = sin(near * 7.0 + t * 11.0) * 16.0 * t * (1.0 - t) * pinch;
    if (flat_) {
        p.x = mix(p.x, to.x + u * mix(60.0, 26.0, t) + sway, pinch);
        p.y = mix(p.y, to.y, run);
    } else {
        p.y = mix(p.y, to.y + u * mix(60.0, 26.0, t) + sway, pinch);
        p.x = mix(p.x, to.x, run);
    }
    vec2 mid = rect.xy + rect.zw * 0.5;
    p = mid + (p - mid) * (1.0 + squash * vec2(0.010, -0.014));
    gone = clamp(pinch * 0.55 + run * 0.7, 0.0, 1.0);
    spot = p / full;
    gl_Position = qt_Matrix * vec4(p, 0.0, 1.0);
}
