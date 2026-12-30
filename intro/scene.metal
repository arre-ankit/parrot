#include <metal_stdlib>
using namespace metal;
struct Inst { float4 p, d, n, col, k, e; };   // p.w length, d.w width, n.w bend; k: feather 0-1, glow, side curve, kind; e: seed, flat, tip tint, layer
struct U { float4x4 vp; float4 eye, a, b; float2 jitter, size; };  // a: glow, reveal, bloom, time; b: rays, fill, core, frame
struct V { float4 pos [[position]]; float2 uv; float3 n, w; float4 col, k, e; float lw; };

static float3 lin(float3 c) { return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045); }
static float3 enc(float3 c) { return select(1.055 * pow(max(c, 0.0), 1 / 2.4) - 0.055, c * 12.92, c <= 0.0031308); }
static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
static float noise(float2 p) {
  float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
  return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}

vertex V fv(uint vid [[vertex_id]], uint iid [[instance_id]], constant Inst *I [[buffer(0)]], constant U &u [[buffer(1)]]) {
  constexpr int S = 14;
  uint2 c[6] = {{0,0},{1,0},{0,1},{0,1},{1,0},{1,1}};
  uint2 q = c[vid % 6];
  float v = float(vid / 6 + q.y) / S, x = q.x ? 1 : -1;
  Inst i = I[iid];
  float3 d = i.d.xyz, n = i.n.xyz, side = normalize(cross(d, n));
  float L = i.p.w;
  float3 w = i.p.xyz + d * L * v + side * (x * i.d.w * 0.5 + i.k.z * v * v * L) + n * (i.n.w * v * v * L - 0.10 * x * x * i.d.w * i.k.x);
  V o;
  o.pos = u.vp * float4(w, 1);
  o.pos.xy += u.jitter * o.pos.w;
  o.uv = float2(x, v); o.w = w; o.col = i.col; o.k = i.k; o.e = i.e; o.lw = i.d.w * 0.5 / max(L, 1e-4);
  o.n = normalize(n + side * x * 0.45 * i.k.x - d * i.n.w * v);
  return o;
}

fragment float4 ff(V i [[stage_in]], constant U &u [[buffer(0)]], texture2d_array<float> head [[texture(0)]]) {
  float x = i.uv.x, v = i.uv.y, kind = i.k.w;
  if (kind > 1.5) {            // the head, drawn from the app's own artwork
    constexpr sampler s(filter::linear, mip_filter::linear);
    float4 c = head.sample(s, float2(x * 0.5 + 0.5, 1 - v), uint(i.e.x));
    float3 rgb = c.a > 0 ? c.rgb / c.a : 0;
    rgb *= mix(0.80, 1.0, u.b.y) + 0.16 * u.a.x;
    return float4(rgb, 1) * c.a * i.col.a;
  }
  if (kind > 0.5) {            // light dust
    float r = length(float2(x, v * 2 - 1));
    float a = smoothstep(1.0, 0.0, r); a = mix(a * a, smoothstep(1.0, 0.85, r) * 0.5, i.e.z);
    return float4(i.col.rgb * i.k.y * a * i.col.a, 0);
  }
  float m = i.k.x, r = i.lw;
  float yb = v < r ? (r - v) / r : v > 1 - r ? (v - 1 + r) / r : 0;
  float bar = sqrt(max(0.0, 1 - yb * yb));
  float tip = max(0.0, (v - 0.70) / 0.30);
  float fe = (0.30 + 0.70 * smoothstep(0.0, 0.5, v)) * sqrt(max(0.0, 1 - tip * tip)) * smoothstep(0.0, 0.04, v);
  float notch = smoothstep(0.965, 1.0, noise(float2(v * 26 + abs(x) * 5 + i.e.x * 40, i.e.x * 90 + sign(x) * 3)) );
  fe *= 1 - 0.22 * notch * smoothstep(0.35, 0.6, v);
  float h = mix(bar, fe, m), f = abs(x) - h, aa = max(fwidth(f), 1e-4);
  float alpha = saturate(0.5 - f / min(aa, 0.6)) * i.col.a;
  if (alpha < 0.002) discard_fragment();

  float3 view = normalize(u.eye.xyz - i.w), N = normalize(i.n);
  float nv = dot(N, view); if (nv < 0) { N = -N; nv = -nv; }
  float3 col = i.col.rgb, ice = lin(float3(0.725, 0.863, 0.973)), warm = lin(float3(1.0, 0.72, 0.52));
  // Barbs run out from the shaft; a bright quill; a soft shadow where the next feather lies over it.
  float barb = 0.5 + 0.5 * sin((v * 150 - abs(x) * 46) + i.e.x * 20), wide = saturate(1 - fwidth(v * 150) / 3.0);
  float quill = smoothstep(0.075, 0.02, abs(x)) * smoothstep(1.0, 0.75, v);
  float3 base = mix(col, ice, i.e.z * smoothstep(0.55, 1.0, v));
  base *= mix(1.0, 0.80 + 0.36 * barb, wide * 0.8) * mix(0.34, 1.12, smoothstep(-1.0, 0.6, x)) * mix(0.34, 1.15, smoothstep(0.0, 0.7, v));
  float key = saturate(dot(N, normalize(float3(-0.45, 0.75, 0.60))));
  float spec = pow(saturate(dot(reflect(-view, N), normalize(float3(-0.35, 0.8, 0.5)))), 14.0);
  float fres = pow(1 - nv, 3.0), edge = smoothstep(0.55, 1.0, abs(x) / max(h, 0.05));
  float away = exp(-0.10 * dot(i.w.xy, i.w.xy));
  float3 lit = base * (0.24 + 0.88 * key + 0.75 * u.b.y);
  lit += base * u.a.x * 0.72 * away;                                                   // light coming through
  lit += (mix(ice, warm, smoothstep(-0.2, 0.9, N.y * 0.5 + i.w.y * 0.12)) * (edge * 0.20 * u.a.x * (0.25 + away) + fres * 0.30 * u.a.x) * (1 - u.b.y) + ice * spec * 0.34);
  lit += quill * ice * (0.10 + 0.12 * u.a.x);
  lit += col * i.k.y;
  lit = mix(col * (1 + i.k.y), lit, m);
  lit = mix(lit, col, i.e.y);
  return float4(lit * alpha, alpha);
}

struct Q { float4 pos [[position]]; float2 uv; };
vertex Q qv(uint v [[vertex_id]]) { float2 p = float2((v << 1) & 2, v & 2); Q o; o.pos = float4(p * 2 - 1, 0, 1); o.uv = float2(p.x, 1 - p.y); return o; }

fragment float4 bg(Q i [[stage_in]], constant U &u [[buffer(0)]]) {
  float2 p = (i.uv - float2(0.5, 0.47)) * float2(u.size.x / u.size.y, 1) * 2;
  float r = length(p), a = atan2(p.y, p.x), t = u.a.w;
  float3 ink = lin(float3(0.020, 0.016, 0.060)), deep = lin(float3(0.10, 0.09, 0.46)), blue = lin(float3(0.165, 0.18, 0.91));
  float3 ice = lin(float3(0.725, 0.863, 0.973)), peach = lin(float3(1.0, 0.80, 0.66)), ground = lin(float3(0.93333, 0.92941, 0.98039));
  float3 c = mix(ink, deep, u.a.x * exp(-r * r * 0.9) * 0.9);
  c += blue * u.a.x * 0.55 * exp(-r * r * 2.6);
  float2 dir = float2(cos(a), sin(a));
  float ray = noise(dir * 5.5 + t * 0.35) * 0.6 + noise(dir * 14 - t * 0.5) * 0.4;
  ray = smoothstep(0.42, 0.95, ray);
  c += mix(ice, peach, saturate(-p.y * 0.8 + 0.35)) * ray * u.b.x * exp(-r * 1.25) * 0.62;
  c += mix(float3(1), peach, saturate(r * 2.2)) * u.b.z * exp(-r * r * 9) ;
  float k = saturate((u.a.y * 3.4 - r) / 1.1); k = k * k * (3 - 2 * k);
  c = mix(c, ground, k) + lin(float3(0.62, 0.66, 1.0)) * 0.30 * k * (1 - k) * 4;
  return float4(c, 1);
}
fragment float4 cp(Q i [[stage_in]], constant float &k [[buffer(0)]], texture2d<float> t [[texture(0)]]) { return t.read(uint2(i.pos.xy)) * k; }
fragment float4 bright(Q i [[stage_in]], texture2d<float> t [[texture(0)]]) {
  constexpr sampler s(filter::linear); float3 c = t.sample(s, i.uv).rgb; float l = max(c.r, max(c.g, c.b));
  return float4(min(c, 6.0) * smoothstep(0.55, 1.6, l), 1);
}
fragment float4 post(Q i [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> t [[texture(0)]], texture2d<float> b1 [[texture(1)]], texture2d<float> b2 [[texture(2)]]) {
  constexpr sampler s(filter::linear, address::clamp_to_edge);
  float3 c = t.sample(s, i.uv).rgb + (b1.sample(s, i.uv).rgb * 0.30 + b2.sample(s, i.uv).rgb * 0.40) * u.a.z;
  float2 p = i.uv - 0.5;
  c *= 1 - u.a.z * (1 - u.b.y) * 0.9 * dot(p, p);
  float3 soft = select(c, 0.7 + 0.3 * (1 - exp(-(c - 0.7) / 0.3)), c > 0.7);
  c = mix(min(c, 1.0), soft, saturate(u.a.z));
  float3 e = enc(c);
  float g = hash(i.pos.xy + u.b.w * 17.3) - 0.5;
  return float4(e + g * mix(1.0 / 255, 0.022, saturate(u.a.z)), 1);
}
