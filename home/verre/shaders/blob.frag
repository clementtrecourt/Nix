#version 440
// Frame and drawers as one material: one distance field, joined by true circular fillets.
// Screen pixels everywhere; `area` is the part of the screen this quad covers.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 area;
    vec4 r0; vec4 r1; vec4 r2; vec4 r3; vec4 r4; vec4 r5; vec4 r6; vec4 r7;
    vec4 ra; vec4 rb;
    vec4 surface;
    vec4 accent;
    vec4 pulse;      // x, y, age 0..1, strength
    vec4 drop;       // x, y, radius, unused: bead of frame under the pointer
    vec4 pull;       // x, y on the edge, x, y of the tip being pulled
    vec4 b0; vec4 b1; vec4 b2; vec4 b3; vec4 b4; vec4 b5; vec4 b6; vec4 b7; vec4 b8; vec4 b9;   // beads: x, y, radius, light inside
    vec4 w0; vec4 w1; vec4 w2; vec4 w3;      // waves: where they started, age in s, height
    vec2 full;
    vec2 sun;        // where the light comes from
    float qt_Opacity;
    float edge;
    float radius;
    float fillet;
    float dpr;
    float progress;  // 0..1 along the frame, clockwise from the top centre
    float comet;     // head of the indeterminate line, < 0 when unused
    float line;      // opacity of either line
    float gleam;     // strength of the glass edge
    float taut;      // length pulled out, 0 = none
    float slosh;     // the frame leaning sideways, px
    float rain;      // drops on the glass, 0..1
    float seed;      // which drops; its fraction is their growth
};

float box(vec2 p, vec2 h, float r) {
    vec2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float weld(float a, float b) {
    return max(fillet, min(a, b)) - length(max(vec2(fillet) - vec2(a, b), 0.0));
}
float join(float a, vec4 r, float round, vec2 p) {
    if (r.z <= 0.0) return a;
    vec2 h = r.zw * 0.5;
    float b = box(p - r.xy - h, h, min(round, min(h.x, h.y)));
    return weld(a, b);
}

// A ring that spreads from where something fell. Measured across the whole desktop, so it
// leaves one monitor and arrives on the next.
float wave(vec4 w, vec2 p) {
    if (w.w == 0.0 || w.z <= 0.0) return 0.0;
    float x = distance(p, w.xy) - w.z * 900.0;
    return w.w * exp(-w.z * 1.9) * exp(-x * x / 9000.0) * cos(x * 0.045);
}
float bead(float d, vec4 b, vec2 p, inout float light) {
    if (b.z <= 0.5) return d;
    float e = distance(p, b.xy) - b.z;
    light += b.w * exp(-pow(max(0.0, e + b.z) / (b.z * 0.75), 2.0));
    // Small beads need a small fillet, or the frame would swallow them.
    float k = min(fillet, b.z * 1.4);
    return max(k, min(d, e)) - length(max(vec2(k) - vec2(d, e), 0.0));
}
float hash(float n) { return fract(sin(n * 127.1) * 43758.5); }

void main() {
    vec2 p = area.xy + qt_TexCoord0 * area.zw;
    vec2 q = p - full * 0.5, h = full * 0.5 - edge;
    float bare = -box(q - vec2(slosh, 0.0), h, radius);
    float heave = wave(w0, p) + wave(w1, p) + wave(w2, p) + wave(w3, p);
    bare -= heave;
    float d = bare, light = 0.0;
    d = join(d, r0, ra.x, p); d = join(d, r1, ra.y, p);
    d = join(d, r2, ra.z, p); d = join(d, r3, ra.w, p);
    d = join(d, r4, rb.x, p); d = join(d, r5, rb.y, p);
    d = join(d, r6, rb.z, p); d = join(d, r7, rb.w, p);
    d = bead(d, b0, p, light); d = bead(d, b1, p, light); d = bead(d, b2, p, light); d = bead(d, b3, p, light); d = bead(d, b4, p, light);
    d = bead(d, b5, p, light); d = bead(d, b6, p, light); d = bead(d, b7, p, light); d = bead(d, b8, p, light); d = bead(d, b9, p, light);
    if (rain > 0.0 && p.y < edge + 40.0) {
        // Hanging from the top edge, one per cell at most; each swells, then the seed moves on.
        float cell = floor(p.x / 74.0), pick = hash(cell + floor(seed) * 17.0);
        if (pick < rain) {
            float size = (2.5 + 4.5 * hash(cell * 3.1 + floor(seed))) * smoothstep(0.0, 0.35, fract(seed)) * smoothstep(1.0, 0.92, fract(seed));
            vec2 c = vec2((cell + 0.25 + 0.5 * hash(cell * 7.7)) * 74.0, edge + size * 0.7);
            float e = length((p - c) * vec2(1.0, 0.82)) - size, k = size * 1.3 + 0.01;
            d = max(k, min(d, e)) - length(max(vec2(k) - vec2(d, e), 0.0));
        }
    }
    if (drop.z > 0.0) d = weld(d, distance(p, drop.xy) - drop.z);
    if (taut > 0.0) {
        // Like taffy: wide at the root, a waist that thins as it stretches, a round tip.
        vec2 a = pull.xy, b = pull.zw, ab = b - a;
        float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0);
        float strain = clamp(taut / 170.0, 0.0, 1.0);
        float r = mix(38.0, 26.0, t) * smoothstep(0.0, 26.0, taut) - 15.0 * strain * sin(3.1416 * pow(t, 0.8));
        d = weld(d, distance(p, a + ab * t) - r);
    }
    float alpha = clamp(0.5 - d * dpr, 0.0, 1.0);
    // Light from `sun` catches the edge, as on the lip of a glass: black windows next to
    // the black frame would hide its shape otherwise.
    vec2 n = vec2(dFdx(d), dFdy(d));
    n /= max(length(n), 0.0001);
    float lit = 0.30 + 0.70 * pow(max(0.0, dot(n, sun)), 1.5) + 0.25 * max(0.0, dot(n, -sun));
    float lip = gleam * lit * (exp(-pow((d + 0.9) / 0.75, 2.0)) + 0.16 * exp(min(0.0, d) / 7.0));
    // Only what stands out of the frame casts a shadow.
    float raised = smoothstep(2.0, fillet * 1.5, bare - d);
    float shade = 0.42 * raised * exp(-max(0.0, d) / 11.0) * smoothstep(34.0, 20.0, d);

    float glow = 0.0;
    float rim = exp(-pow((d + 1.8) / 1.1, 2.0));
    if (line > 0.0) {
        vec2 c = clamp(q, -h, h);
        float s;
        if (abs(c.x) * h.y > abs(c.y) * h.x) s = c.x > 0.0 ? h.x + c.y + h.y : 3.0 * h.x + 3.0 * h.y - c.y;
        else if (c.y > 0.0) s = 2.0 * h.x + 2.0 * h.y - c.x;
        else s = c.x >= 0.0 ? c.x : 4.0 * h.x + 4.0 * h.y + c.x;
        s /= 4.0 * (h.x + h.y);
        float tail = fract(comet - s) / 0.16;
        glow = line * rim * (comet >= 0.0 ? pow(max(0.0, 1.0 - tail), 1.6) : step(s, progress));
    }
    if (pulse.w > 0.0) {
        float ring = (distance(p, pulse.xy) - pulse.z * 620.0) / 110.0;
        glow = max(glow, pulse.w * (1.0 - pulse.z) * exp(-ring * ring) * exp(-pow((d + 1.8) / 3.0, 2.0)));
    }
    vec3 body = surface.rgb + mix(accent.rgb, vec3(1.0), 0.35) * lip;
    body += accent.rgb * clamp(light, 0.0, 1.0) * 0.9;
    body = mix(body, accent.rgb, clamp(glow, 0.0, 1.0));
    fragColor = vec4(body * alpha, alpha + (1.0 - alpha) * shade) * qt_Opacity;
}
