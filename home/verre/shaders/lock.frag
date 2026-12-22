#version 440
// The lock: black glass that has closed over the desktop, except for the time. Digits, typed
// drops and the opening onto the desktop are one distance field, so they pour into each other.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 accent;
    vec4 tint;       // colour of the drops
    vec4 now;        // the four digits
    vec4 old;        // the ones they come from
    vec4 morph;      // 0 old .. 1 now, each
    vec4 slots;      // where each stands, from the middle of the clock
    vec4 f0; vec4 f1; vec4 f2; vec4 f3;      // how far each drop has fallen
    vec4 z0; vec4 z1; vec4 z2; vec4 z3;      // its size
    vec2 full;
    vec2 sun;
    vec2 centre;     // of the clock, px
    float qt_Opacity;
    float colon;
    float unit;      // px per drawing unit
    float edge;      // the desktop frame, which the opening starts from and returns to
    float radius;
    float open;      // 1 = the whole desktop, 0 = closed
    float below;     // the opening comes from 0 the clock, 1 the drops
    float row;       // y of the drops
    float count;
    float ring;      // 0 in line .. 1 in a circle
    float angle;
    float gather;    // the circle falling into one drop
    float spill;     // wrong: they run off
    float lens;      // opacity of the picture in the glass
    float veil;      // opacity of the black
    float shake;
    float swell;     // weight of the digits
    float pour;      // 0 nothing .. 1 the digits have filled, from the colon outwards
    float glint;     // where a band of light crosses the clock, drawing units
    float wave;      // a drop has just left: 0 .. 1 the ripple it sends through the digits
    float zoom;      // how much closer the picture is than the desktop's
    vec2 drift;      // and how far it has slid
};
layout(binding = 1) uniform sampler2D wall;

const float W = 60.0, H = 126.0, T = 25.0;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5); }
float box(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float weld(float a, float b, float k) { return k < 0.5 ? min(a, b) : max(k, min(a, b)) - length(max(vec2(k) - vec2(a, b), 0.0)); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 v = b - a; return distance(p, a + v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0)); }
// Angles clockwise from the right, a0 < a1.
float arc(vec2 p, vec2 c, float r, float a0, float a1) {
    vec2 q = p - c;
    float mid = 0.5 * (a0 + a1), a = atan(q.y, q.x) - mid;
    a -= 6.28318 * floor(a / 6.28318 + 0.5);
    if (abs(a) <= 0.5 * (a1 - a0)) return abs(length(q) - r);
    return min(distance(q, r * vec2(cos(a0), sin(a0))), distance(q, r * vec2(cos(a1), sin(a1))));
}
// Centre line of a digit, in a cell of 2W x 2H.
float digit(vec2 p, float which) {
    int n = int(which + 0.5);
    if (n == 9) { p = -p; n = 6; }
    vec2 up = vec2(0.0, W - H), down = vec2(0.0, H - W);
    if (n == 0) return abs(box(p, vec2(W, H), W));
    if (n == 1) return weld(seg(p, vec2(12.0, -H), vec2(12.0, H)), seg(p, vec2(12.0, -H), vec2(-32.0, 38.0 - H)), 9.0);
    if (n == 2) { vec2 e = up + W * vec2(cos(0.6), sin(0.6)); return weld(arc(p, up, W, -2.95, 0.6), weld(seg(p, e, vec2(-W, H)), seg(p, vec2(-W, H), vec2(W, H)), 9.0), 9.0); }
    if (n == 3) return weld(arc(p, up + vec2(-2.0, 0.0), W, -2.75, 1.5708), arc(p, down + vec2(-2.0, -1.5), W + 1.5, -1.5708, 2.75), 9.0);
    if (n == 4) return weld(seg(p, vec2(26.0, -H), vec2(26.0, H)), weld(seg(p, vec2(26.0, -H), vec2(-W - 4.0, 46.0)), seg(p, vec2(-W - 4.0, 46.0), vec2(W + 4.0, 46.0)), 9.0), 9.0);
    if (n == 5) return weld(arc(p, vec2(-2.0, H - 64.0), 64.0, -2.35, 2.65), weld(seg(p, vec2(-47.0, -H), vec2(-47.0, H - 109.0)), seg(p, vec2(-47.0, -H), vec2(50.0, -H)), 9.0), 9.0);
    if (n == 6) return weld(abs(length(p - down) - W), weld(seg(p, vec2(-W, H - W), vec2(-W, W - H)), arc(p, up, W, -3.14159, -0.42), 9.0), 9.0);
    if (n == 7) return weld(seg(p, vec2(-W, -H), vec2(W, -H)), seg(p, vec2(W, -H), vec2(-18.0, H)), 9.0);
    return weld(abs(length(p - vec2(0.0, 57.0 - H)) - 57.0), abs(length(p - vec2(0.0, H - 65.0)) - 65.0), 22.0);
}
float figure(vec2 p, float a, float b, float m) {
    // Far enough for the difference not to show in the light around the digits.
    if (abs(p.x) > 360.0) return abs(p.x) - 96.0;
    if (m >= 0.999) return digit(p, b);
    // Half way it is a thicker, undecided drop.
    return mix(digit(p, a), digit(p, b), m) - 9.0 * sin(3.14159 * m);
}
float dropAt(vec2 p, float i, float fell, float size, inout float near) {
    if (size <= 0.01) return 1e4;
    float gap = min(33.0, 460.0 / max(count, 1.0)) * unit;
    vec2 at = vec2(centre.x + (i - 0.5 * (count - 1.0)) * gap, mix(centre.y + (H + 6.0) * unit, row, fell));
    float a = angle + 6.28318 * i / max(count, 1.0);
    at = mix(at, vec2(centre.x, row) + 30.0 * unit * (1.0 - gather) * vec2(cos(a), sin(a)), ring);
    at += vec2((hash(i) - 0.5) * 150.0 * spill, spill * spill * (0.75 + 0.6 * hash(i + 9.0)) * (full.y - row + 90.0));
    // Stretched while it falls.
    vec2 v = (p - at) * vec2(1.0, mix(0.72, 1.0, smoothstep(0.75, 1.0, fell)) * (1.0 - 0.3 * min(1.0, spill * 2.0)));
    float d = length(v) - (9.5 + 7.0 * gather * step(i, 0.5)) * unit * size;
    near = min(near, d);
    return d;
}

void main() {
    vec2 p = qt_TexCoord0 * full;
    vec2 q = (p - centre - vec2(shake, 0.0)) / unit;
    float clock;
    float filled = clamp(pour * 1.7 - 0.7 * min(1.0, abs(q.x) / 520.0), 0.0, 1.0);
    if (abs(q.x) > 620.0 || abs(q.y) > 300.0) clock = box(q, vec2(440.0, H + T), 60.0);
    else {
        clock = min(length(q - vec2(colon, -52.0)), length(q - vec2(colon, 52.0))) - 3.0;
        clock = min(clock, min(figure(q - vec2(slots.x, 0.0), old.x, now.x, morph.x), figure(q - vec2(slots.y, 0.0), old.y, now.y, morph.y)));
        clock = min(clock, min(figure(q - vec2(slots.z, 0.0), old.z, now.z, morph.z), figure(q - vec2(slots.w, 0.0), old.w, now.w, morph.w)));
        // They swell from a hairline and settle, still rippling while they fill.
        float weight = filled >= 1.0 ? 1.0 : 1.0 - exp(-5.5 * filled) * cos(8.0 * filled);
        clock -= T * swell * weight - 5.0 * (1.0 - filled);
        if (filled < 1.0) clock += 5.0 * filled * (1.0 - filled) * (sin(q.y * 0.045 + pour * 16.0) + sin(q.x * 0.05 - pour * 13.0));
    }
    clock *= unit;

    float drops = 1e4, near = 1e4;
    if (count > 0.0 && abs(p.x - centre.x) < 420.0 * unit && p.y > centre.y) {
        vec4 fs[4] = vec4[4](f0, f1, f2, f3), zs[4] = vec4[4](z0, z1, z2, z3);
        for (int i = 0; i < 16; i++) drops = weld(drops, dropAt(p, float(i), fs[i / 4][i % 4], zs[i / 4][i % 4], near), 9.0 * unit);
    }
    float d = weld(clock, drops, 16.0 * unit);
    float shut = d;
    if (open > 0.0) {
        vec2 h = (full * 0.5 - edge) * open;
        vec2 from = vec2(centre.x, mix(centre.y, row, below)), at = mix(from, full * 0.5, smoothstep(0.0, 1.0, open));
        vec2 v = p - at;
        float busy = 4.0 * open * (1.0 - open);
        float hole = box(v, h, min(mix(90.0 * unit, radius, open * open), min(h.x, h.y)));
        hole += busy * 10.0 * unit * (sin(p.x * 0.0085 / unit + open * 9.0) + sin(p.y * 0.0105 / unit - open * 12.0));
        d = weld(d, hole, 170.0 * unit * min(1.0, open * 5.0) * smoothstep(1.0, 0.75, open));
    }

    float inside = clamp(0.5 - d, 0.0, 1.0);
    vec2 n = vec2(dFdx(d), dFdy(d));
    n /= max(length(n), 0.0001);
    // The rim bends the picture, like the side of a lens.
    float rim = exp(min(0.0, d) / (9.0 * unit));
    vec2 from = q - vec2(0.0, H + T);
    float reach = length(from), ripple = wave > 0.0 && wave < 1.0 ? (1.0 - wave) * exp(-pow((reach - wave * 760.0) / 70.0, 2.0)) : 0.0;
    vec2 uv = (p - (n * rim * 24.0 + from / max(reach, 1.0) * ripple * 34.0) * unit) / full;
    uv = clamp(0.5 + (uv - 0.5) * (1.0 - zoom) + drift, 0.001, 0.999);
    vec3 pic = texture(wall, uv).rgb;
    float light = dot(pic, vec3(0.30, 0.59, 0.11));
    // A dark wallpaper must not hide the time: it is drawn in the accent, its own light kept.
    float shape = smoothstep(0.0, 0.45, dot(textureLod(wall, uv, 2.5).rgb, vec3(0.30, 0.59, 0.11)));
    vec3 lifted = mix(accent.rgb * 0.84, mix(accent.rgb, vec3(1.0), 0.55), shape);
    pic = mix(pic * 1.12, lifted, 0.90 * clamp((0.60 - light) / 0.60, 0.0, 1.0));
    pic = mix(pic, tint.rgb, 0.85 * smoothstep(1.5, -1.0, near));
    float lit = max(0.0, dot(n, sun)), under = max(0.0, dot(n, -sun));
    float lip = exp(-pow((d + 1.6) / 1.2, 2.0));
    pic *= 1.0 - 0.30 * rim * lit;
    pic += lip * (0.20 + 0.75 * lit + 0.25 * under);
    float band = exp(-pow((q.x + q.y * 0.38 - glint) / 58.0, 2.0));
    pic += band * (0.26 + 0.5 * rim) + ripple * 0.30;
    // Its light falls on the black around it.
    vec3 halo = textureLod(wall, p / full, 7.0).rgb * 0.6 + accent.rgb * 0.4;
    vec3 dark = halo * (0.20 + 0.22 * band) * smoothstep(0.0, 0.6, pour) * (exp(-max(0.0, shut) / (46.0 * unit)) + 0.26 * exp(-dot(q / vec2(680.0, 380.0), q / vec2(680.0, 380.0)))) * lens * (1.0 - smoothstep(0.0, 0.3, open));

    // So faint a slope shows its steps without grain.
    dark = max(vec3(0.0), dark + (hash(dot(floor(p), vec2(0.071, 0.113))) - 0.5) / 255.0 * step(0.002, dark.r + dark.g + dark.b));

    float line = lip * (1.0 - lens) * 0.7 * smoothstep(1.0, 0.92, open);
    vec4 glass = vec4(pic, 1.0) * lens + vec4(mix(accent.rgb, vec3(1.0), 0.5), 1.0) * line;
    fragColor = mix(vec4(dark, 1.0) * veil, glass, inside) * qt_Opacity;
}
