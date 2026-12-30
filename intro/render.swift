// Renders the opening film: a voice becomes feathers, a parrot, then the app's five bars.
// Usage: intro stills DIR t1 t2 ...   |   intro film WIDTH HEIGHT  (raw BGRA frames on stdout)
import AppKit
import Metal
import MetalPerformanceShaders
import simd

typealias F3 = SIMD3<Float>
typealias F4 = SIMD4<Float>
struct Inst { var p, d, n, col, k, e: F4 }
struct U { var vp: float4x4; var eye, a, b: F4; var jitter, size: SIMD2<Float> }

func lin(_ h: UInt32) -> F3 {
    let c = F3(Float(h >> 16 & 255), Float(h >> 8 & 255), Float(h & 255)) / 255
    return F3((0..<3).map { c[$0] <= 0.04045 ? c[$0] / 12.92 : pow((c[$0] + 0.055) / 1.055, 2.4) })
}
func sm(_ t: Float, _ a: Float, _ b: Float) -> Float { let x = min(1, max(0, (t - a) / (b - a))); return x * x * (3 - 2 * x) }
func out(_ x: Float) -> Float { let x = min(1, max(0, x)); return 1 - pow(1 - x, 3.2) }
func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
/// Smooth curve through (time, value) keys.
func curve(_ t: Float, _ k: [(Float, Float)]) -> Float {
    if t <= k[0].0 { return k[0].1 }
    if t >= k.last!.0 { return k.last!.1 }
    let i = k.lastIndex { $0.0 <= t }!
    func slope(_ j: Int) -> Float { j == 0 || j == k.count - 1 ? 0 : (k[j + 1].1 - k[j - 1].1) / (k[j + 1].0 - k[j - 1].0) }
    let h = k[i + 1].0 - k[i].0, x = (t - k[i].0) / h, x2 = x * x, x3 = x2 * x
    return (2 * x3 - 3 * x2 + 1) * k[i].1 + (x3 - 2 * x2 + x) * h * slope(i) + (3 * x2 - 2 * x3) * k[i + 1].1 + (x3 - x2) * h * slope(i + 1)
}
func poly(_ q: Float, _ k: [(Float, Float)]) -> Float { curve(q, k) }
func rnd(_ i: Int, _ s: Int) -> Float { let x = sin(Float(i) * 12.9898 + Float(s) * 78.233) * 43758.547; return x - floor(x) }
func rotZ(_ v: F3, _ a: Float) -> F3 { F3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a), v.z) }
func rotY(_ v: F3, _ a: Float) -> F3 { F3(v.x * cos(a) + v.z * sin(a), v.y, -v.x * sin(a) + v.z * cos(a)) }
let rad = Float.pi / 180

// MARK: The bird

struct Feather {
    enum Part { case wing(side: Float, q: Float, row: Int), body(y: Float, th: Float), tail(Float), head(a: Float, r: Float), crest(Float) }
    var part: Part, len: Float, wid: Float, col: F3, tip: Float, layer: Float, seed: Float, barX: Float = 0
}
let accent = lin(0x2A2EE8), deep = lin(0x1B1EB4), ice = lin(0xB9DCF8), sky = lin(0x5B78F2), ground = lin(0xEEEDFA)

var feathers: [Feather] = {
    var f: [Feather] = []
    for side: Float in [-1, 1] {
        for (row, n) in [30, 28, 30, 30].enumerated() {
            for i in 0..<n {
                let q = (Float(i) + (row % 2 == 0 ? 0 : 0.5)) / Float(n) * [1, 0.97, 0.88, 0.76][row], full = poly(q, [(0, 1.45), (0.45, 1.75), (0.75, 2.75), (0.92, 3.0), (1, 2.55)])
                let scale: Float = [1, 0.56, 0.36, 0.22][row], w: Float = [0.40, 0.34, 0.29, 0.25][row]
                let c = [mix(deep, accent, t: 0.35 + 0.4 * q), accent, mix(accent, sky, t: 0.45), mix(sky, ice, t: 0.35)][row]
                f.append(.init(part: .wing(side: side, q: q, row: row), len: full * scale * (0.96 + 0.08 * rnd(i, row)), wid: w * (0.85 + 0.3 * q), col: c,
                               tip: [0.50, 0.22, 0.25, 0.4][row], layer: Float(row) * 0.05 + (1 - q) * 0.03, seed: rnd(i + 50 * row, side > 0 ? 3 : 4)))
            }
        }
    }
    for j in 0..<15 { for i in 0..<9 {
        let y = -1.25 + Float(j) * 0.17, th = (Float(i) - 4 + (j % 2 == 0 ? 0 : 0.5)) * 21 * rad
        f.append(.init(part: .body(y: y, th: th), len: j < 3 ? 0.55 + 0.55 * max(0, cos(th)) * (1 - Float(j) / 3) : 0.52, wid: 0.40, col: mix(accent, sky, t: 0.04 + 0.32 * Float(j) / 15), tip: 0.22, layer: 0.28 + Float(j) * 0.012, seed: rnd(j * 9 + i, 7)))
    } }
    for i in 0..<11 { let x = (Float(i) - 5) / 5
        f.append(.init(part: .tail(x), len: 3.1 - 1.3 * abs(x), wid: 0.34, col: mix(deep, accent, t: 1 - abs(x)), tip: 0.45, layer: -0.1 - abs(x) * 0.05, seed: rnd(i, 9)))
    }
    // The head in profile: rings of small feathers sweeping back from the beak, then a crest.
    for ring in 0..<6 { for i in 0..<(20 - ring * 2) {
        let a = Float(i) / Float(20 - ring * 2) * 2 * .pi + Float(ring) * 0.2, r = 1 - Float(ring) / 6
        f.append(.init(part: .head(a: a, r: r), len: 0.34 - 0.02 * Float(ring), wid: 0.19, col: mix(accent, sky, t: 0.10 + 0.06 * Float(ring)), tip: 0.16, layer: 0.55 + Float(ring) * 0.02, seed: rnd(i + ring * 30, 11)))
    } }
    for i in 0..<7 { f.append(.init(part: .crest(Float(i) / 6), len: 0.62 + 0.42 * sin(Float(i) / 6 * .pi), wid: 0.20, col: mix(accent, deep, t: Float(i % 2) * 0.6), tip: 0.30, layer: 0.5 + Float(i) * 0.004, seed: rnd(i, 12))) }
    // Neighbours in the bird start as neighbours in the waveform; four feathers share a bar.
    let order = f.indices.sorted { target(f[$0]) < target(f[$1]) }
    let bars = f.count / 4
    for (rank, i) in order.enumerated() { f[i].barX = (Float(min(rank / 4, bars - 1)) - Float(bars - 1) / 2) * 0.135 }
    return f
}()
func target(_ f: Feather) -> Float {
    switch f.part { case .wing(let s, let q, let r): s * (0.7 + 4 * q) + Float(r) * 0.01; case .body(_, let th): sin(th) * 0.6; case .tail(let x): x * 0.5; case .head(let a, _): cos(a) * 0.4; case .crest(let i): -0.4 + i * 0.4 }
}
func mix(_ a: F3, _ b: F3, t: Float) -> F3 { a + (b - a) * t }

struct Pose { var p, d, n: F3, bend: Float }

func bodyAt(_ t: Float) -> F3 {
    F3(curve(t, [(0.5, 0), (1.15, 0), (1.55, 0.5)]),
                  curve(t, [(0.5, -0.9), (0.98, -0.10), (1.14, -0.28), (1.34, 0.9), (1.58, 5.2)]),
                  curve(t, [(0.5, -1.2), (1.0, 0), (1.16, 0.2), (1.38, 4.4), (1.58, 9.0)]))
}
func pose(_ f: Feather, _ t: Float) -> Pose {
    let body = bodyAt(t)
    var r = Pose(p: .zero, d: F3(0, 1, 0), n: F3(0, 0, 1), bend: 0)
    switch f.part {
    case .head, .crest: break
    case .wing(let side, let q, let row):
        // Bone line, root to tip, with the wing held open facing us.
        let bx = poly(q, [(0, 0.30), (0.35, 1.25), (0.62, 2.25), (1, 3.10)]), by = poly(q, [(0, 0.45), (0.35, 1.10), (0.62, 1.55), (1, 1.75)])
        let lag = q * 0.085
        let fold = 1 - sm(t, 0.52 + q * 0.05, 0.98 + q * 0.07)
        let ang = mixf(poly(q, [(0, -100), (0.4, -78), (0.65, -48), (0.85, 8), (1, 58)]), -88, fold * 0.75) * rad
        var p = F3(mixf(bx, bx * 0.45, fold), mixf(by, by * 0.75, fold) - Float(row) * 0.0, 0)
        var d = F3(cos(ang), sin(ang), 0)
        p -= d * (0.10 + 0.05 * Float(row)); p.z += 0.06 * Float(row)
        var n = F3(0, 0, 1)
        let up = curve(t - lag, [(0.5, 34), (0.98, 8), (1.15, 20), (1.40, -44), (1.6, -30)]) * rad
        let fwd = curve(t - lag, [(0.5, 78), (1.0, -10), (1.15, -20), (1.38, 62), (1.6, 40)]) * rad
        let hinge = F3(0.30, 0.45, 0)
        func turn(_ v: F3) -> F3 { rotY(rotZ(v, up), -fwd) }
        p = turn(p - hinge) + hinge; d = turn(d); n = turn(n)
        let speed = (curve(t - lag + 0.01, [(1.0, 0), (1.15, 0), (1.38, 1), (1.6, 0.6)]) - curve(t - lag - 0.01, [(1.0, 0), (1.15, 0), (1.38, 1), (1.6, 0.6)])) * 12
        if side < 0 { p.x = -p.x; d.x = -d.x; n.x = -n.x }
        r = .init(p: p, d: d, n: n, bend: -0.10 - 0.55 * speed * q)
    case .body(let y, let th):
        let w = 0.66 * sqrt(max(y > 0 ? 0.30 : 0.05, 1 - pow((y + 0.05) / 1.40, 2)))
        r = .init(p: F3(sin(th) * w, y + 0.28, cos(th) * w * 0.8), d: normalize(F3(sin(th) * 0.12, -1, 0.10)), n: normalize(F3(sin(th), 0.1, cos(th))), bend: -0.12)
    case .tail(let x):
        let sway = 0.10 * sin(t * 9 + x), a = (-90 + x * 24 * sm(t, 0.7, 1.05)) * rad + sway * 0.4
        r = .init(p: F3(x * 0.16, -1.05, -0.05), d: normalize(F3(cos(a), sin(a), -0.15 + curve(t, [(1.1, 0), (1.35, -0.9)]))), n: F3(0, 0, 1), bend: 0.05 + sway)
    }
    if let h = headPose(f, t) { r = h }
    let roll = curve(t, [(0.6, -0.16), (1.0, 0.03), (1.2, 0), (1.5, -0.12)])
    r.p = rotZ(r.p, roll) * 0.94 + body; r.d = rotZ(r.d, roll); r.n = rotZ(r.n, roll)
    return r
}

let headMid = F3(0.04, 1.42, 0.42)
/// The head tips back to sing, then leads into the beat.
func nod(_ t: Float) -> Float { curve(t, [(0.7, -0.35), (1.0, 0.30), (1.14, 0.22), (1.36, 0.55)]) }
func headPose(_ f: Feather, _ t: Float) -> Pose? {
    var p, d, n: F3, bend: Float = -0.10
    switch f.part {
    case .head(let a, let r):
        p = F3(cos(a) * r * 0.40, sin(a) * r * 0.37, sqrt(max(0, 1 - r * r)) * 0.30)
        d = normalize(F3(-0.85, p.y * 1.1 - 0.30, -0.12)); n = normalize(F3(p.x, p.y, p.z + 0.16)); p -= d * 0.12
    case .crest(let i):
        let a = mixf(172, 98, i) * rad + 0.10 * sin(t * 16 + i * 2), up = sm(t, 0.86, 1.04)
        d = F3(cos(mixf(3.0, a, up)), sin(mixf(3.0, a, up)), 0); p = F3(mixf(-0.26, 0.10, i), mixf(0.14, 0.32, i), 0.06) - d * 0.08; n = F3(0, 0, 1); bend = 0.1
    default: return nil
    }
    n = normalize(n - d * dot(n, d))
    let a = nod(t); return .init(p: rotZ(p, a) + headMid, d: rotZ(d, a), n: rotZ(n, a), bend: bend)
}

/// Loudness of the opening voice, bar by bar.
func voice(_ x: Float, _ t: Float) -> Float {
    let env = exp(-pow(x / mixf(0.9, 3.4, sm(t, 0.03, 0.34)), 2)), syl = 0.30 + 0.70 * curve(t, [(0.0, 0.0), (0.09, 0.75), (0.17, 0.35), (0.27, 1.0), (0.35, 0.65), (0.45, 1.0)])
    let w = abs(sin(x * 5.1 - t * 21) * 0.5 + sin(x * 11.7 + t * 17) * 0.32 + sin(x * 2.3 + t * 9) * 0.35)
    return 0.07 + 2.7 * env * syl * (0.16 + 0.84 * w) * sm(t, -0.02, 0.10)
}

func scene(_ t: Float) -> [(Float, Inst)] {
    var list: [(Float, Inst)] = []
    let eye = camera(t).eye, fwd = normalize(camera(t).look - eye)
    func add(_ i: Inst, _ bias: Float) { let mid = F3(i.p.x, i.p.y, i.p.z) + F3(i.d.x, i.d.y, i.d.z) * i.p.w * 0.3; list.append((dot(mid - eye, fwd) - bias, i)) }

    if t < 1.62 {
        for (idx, f) in feathers.enumerated() {
            let ax = abs(f.barX), start = 0.36 + ax * 0.022 + f.seed * 0.07
            let raw = (t - start) / 0.46, m = sm(raw, 0, 1), go = out(raw * 0.95) * 0.5 + m * 0.5
            let h = voice(f.barX, min(t, 0.45)) , b = pose(f, max(t, 0.5))
            let bar = F3(f.barX, -h / 2, 0)
            let arc = sin(.pi * min(1, max(0, go))), a = f.seed * 6.28
            var p = mix(bar, b.p, t: go)
            p += arc * F3(cos(a) * 0.9 + f.barX * 0.12, sin(a) * 0.9 + 0.3, 0.6 + 3.2 * rnd(idx, 21) * rnd(idx, 22))
            let twist = arc * (rnd(idx, 5) - 0.5) * 4.2
            let d = normalize(rotZ(normalize(mix(F3(0, 1, 0), b.d, t: m) + F3(0.001, 0, arc * 0.4)), twist))
            var n = mix(F3(0, 0, 1), b.n, t: m); n = rotY(n, arc * (rnd(idx, 6) - 0.5) * 2.4); n = normalize(n - d * dot(n, d))
            let shape = sm(raw, 0.06, 0.42), show = sm(t * 9.5 - ax * 0.42, 0, 0.5)
            let glow = mixf(2.2 * (0.45 + 0.55 * exp(-ax * 0.35)), 0, sm(raw, 0.0, 0.55))
            let c = mix(mix(ice, sky, t: min(1, ax / 5)), f.col, t: sm(raw, 0.0, 0.30))
            add(.init(p: F4(p, mixf(h, f.len, m)), d: F4(d, mixf(0.062, f.wid, shape)), n: F4(n, b.bend * m), col: F4(c, show),
                      k: F4(shape, glow, 0.05 * (f.seed - 0.5) * m, 0), e: F4(f.seed, 0, f.tip * m, f.layer)), f.layer * m)
        }
        // Head, from the app's artwork, turned to sing.
        let on = sm(t, 0.74, 0.90), roll = curve(t, [(0.6, -0.16), (1.0, 0.03), (1.2, 0), (1.5, -0.12)])
        if on > 0 {
            let up = rotZ(F3(0, 1, 0), nod(max(t, 0.5)) + roll), right = rotZ(F3(1, 0, 0), nod(max(t, 0.5)) + roll), mid = rotZ(headMid + F3(0, 0, 0.34), roll) * 0.94 + bodyAt(max(t, 0.5))
            let open = curve(t, [(0.88, 0), (1.02, 1), (1.16, 0.9), (1.34, 0.3)]), size: Float = 1.5
            add(.init(p: F4(mid + right * 0.32 - up * size / 2, size), d: F4(up, size), n: F4(0, 0, 1, 0), col: F4(1, 1, 1, on), k: F4(0, 0, 0, 2), e: F4((open * 7).rounded(), 0, 0, 0)), 1.0)
        }
    }

    // Dust thrown up by the burst.
    for i in 0..<240 {
        let born = 0.34 + 0.35 * rnd(i, 31), age = t - born
        guard age > 0, t < 1.6 else { continue }
        let a = rnd(i, 32) * 6.28, far = rnd(i, 33), sp = 1.2 + 5.5 * rnd(i, 34), z = -2 + 8.5 * pow(rnd(i, 35), 2)
        let go = 1 - exp(-age * 2.6), p = F3(cos(a) * sp * go + (rnd(i, 36) - 0.5) * 4, sin(a) * sp * go * 0.75 + 0.3 * age, z * go)
        let big = z > 3.0, size: Float = big ? 0.10 + 0.16 * far : 0.018 + 0.045 * far
        let fade = sm(age, 0, 0.12) * (1 - sm(t, 1.18, 1.45))
        add(.init(p: F4(p - F3(0, size / 2, 0), size), d: F4(0, 1, 0, size), n: F4(0, 0, 1, 0), col: F4(rnd(i, 37) > 0.7 ? lin(0xFFC79E) : ice, fade),
                  k: F4(0, big ? 0.35 : 2.4, 0, 1), e: F4(0, 0, big ? 1 : 0, 0)), 0)
    }

    // Loose feathers shaken free by the wingbeat.
    for i in 0..<12 {
        let t0 = 1.24 + 0.10 * rnd(i, 41), age = t - t0
        guard age > 0 else { continue }
        let gone = 1 - sm(t, 1.52, 1.72)
        guard gone > 0 else { continue }
        let x = (i % 2 == 0 ? 1 : -1) * (1.9 + 3.2 * rnd(i, 42)), z = -3 + 5.0 * rnd(i, 43), spin = (rnd(i, 44) - 0.5) * 9
        let p = F3(x + 0.3 * sin(age * 7 + Float(i)), 4.4 - 9 * out(age / 0.95) * (0.55 + 0.45 * rnd(i, 45)), z)
        let d = normalize(rotZ(F3(0, -1, 0.2), spin * age + rnd(i, 46) * 2 - 1)); var n = rotY(F3(0, 0, 1), spin * age * 0.8); n = normalize(n - d * dot(n, d))
        add(.init(p: F4(p, 0.9 + 0.7 * rnd(i, 47)), d: F4(d, 0.30), n: F4(n, 0.15), col: F4(mix(accent, sky, t: rnd(i, 48)), gone), k: F4(1, 0, 0.10, 0), e: F4(rnd(i, 49), 0, 0.5, 0)), 0)
    }

    // Five of them become the bars that open the app.
    let px: Float = 2 * 0.364 * 10 / 840, rest: [Float] = [0.35, 0.75, 1, 0.55, 0.3]
    for j in 0..<5 {
        let order = Float(abs(j - 2)) * 0.045 + (j > 2 ? 0.02 : 0), t0 = 1.22 + order, land = t0 + 0.42
        guard t > t0 else { continue }
        let go = out((t - t0) / 0.44), x = Float(j - 2)
        let m = 1 - sm(t, land - 0.17, land - 0.01), after = max(0, t - land + 0.10)
        let spring = 1 + 0.42 * exp(-13 * after) * sin(after * 25) * (t > land - 0.10 ? 1 : 0)
        let full = max(26, rest[j] * 170) * px * spring, len = mixf(full, 1.75, m), tilt = (1 - go) * (1.5 - x * 0.7) * (j % 2 == 0 ? 1 : -1)
        let d = normalize(rotZ(F3(0, 1, 0), tilt) + F3(0, 0, 0.5 * (1 - go))); var n = rotY(F3(0, 0, 1), (1 - go) * (1.4 - Float(j) * 0.5)); n = normalize(n - d * dot(n, d))
        let mid = F3(mixf(x * 1.5 + 0.8, x * 46 * px, go), mixf(5.0, 0, go), mixf(3.5, 0, go))
        add(.init(p: F4(mid - d * len / 2, len), d: F4(d, mixf(26 * px, 0.40, m)), n: F4(n, 0.18 * m), col: F4(accent, 1), k: F4(m, 0, 0.06 * m, 0), e: F4(rnd(j, 60), 1 - m, 0.45 * m, 0)), 1)
    }
    return list.sorted { $0.0 > $1.0 }
}

func camera(_ t: Float) -> (eye: F3, look: F3, roll: Float) {
    let k = curve(t, [(0, 0), (0.45, 0.42), (0.95, 1), (2, 1)])
    let yaw = (1 - k) * -0.62, dist = mixf(5.6, 10, k), high = (1 - k) * 0.9
    return (F3(sin(yaw) * dist, high, cos(yaw) * dist), F3((1 - k) * 0.35, 0, 0), (1 - k) * -0.10)
}
func uniforms(_ t: Float, _ size: SIMD2<Float>, _ jitter: SIMD2<Float>, _ frame: Int) -> U {
    let c = camera(t), f = normalize(c.look - c.eye), s = normalize(cross(f, rotZ(F3(0, 1, 0), c.roll))), u = cross(s, f)
    let view = float4x4(rows: [F4(s, -dot(s, c.eye)), F4(u, -dot(u, c.eye)), F4(-f, dot(f, c.eye)), F4(0, 0, 0, 1)])
    let y = 1 / Float(0.364), near: Float = 0.25, far: Float = 60
    let proj = float4x4(rows: [F4(y * size.y / size.x, 0, 0, 0), F4(0, y, 0, 0), F4(0, 0, far / (near - far), near * far / (near - far)), F4(0, 0, -1, 0)])
    let reveal = curve(t, [(1.13, 0), (1.30, 0.38), (1.52, 1), (2, 1)])
    let glow = curve(t, [(0, 0.05), (0.30, 0.35), (0.42, 0.30), (0.72, 0.65), (1.02, 1.15), (1.18, 1.0), (1.45, 0.2), (1.6, 0)])
    return U(vp: proj * view, eye: F4(c.eye, 1), a: F4(glow, reveal, 1 - sm(t, 1.16, 1.46), t),
             b: F4(curve(t, [(0.5, 0), (0.75, 0.35), (1.02, 1.0), (1.2, 1.1), (1.4, 0)]), sm(reveal, 0.05, 0.8), curve(t, [(0.34, 0), (0.46, 0.35), (0.60, 0.10), (1.0, 0.42), (1.2, 0.8), (1.4, 0)]), Float(frame)),
             jitter: jitter, size: size)
}

// MARK: Rendering

/// Beak, cheek and eye, shaded to sit on the feathered head. Uses the app's own parrot outlines.
func drawFace(_ c: CGContext, open: CGFloat) {
    let sp = CGColorSpace(name: CGColorSpace.sRGB)!, col = ParrotArt.rgb
    func shade(_ p: CGPath, _ colors: [UInt32], _ a: CGPoint, _ b: CGPoint) {
        c.saveGState(); c.addPath(p); c.clip()
        c.drawLinearGradient(CGGradient(colorsSpace: sp, colors: colors.map(col) as CFArray, locations: nil)!, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    func turn(_ deg: CGFloat, _ draw: () -> Void) { c.saveGState(); c.translateBy(x: 76, y: 50); c.rotate(by: deg * .pi / 180); c.translateBy(x: -76, y: -50); draw(); c.restoreGState() }
    if open > 0.05 { shade(ParrotArt.mouth, [0x3A0F1C, 0x0D0C1A], .init(x: 72, y: 50), .init(x: 95, y: 62)); shade(ParrotArt.tongue, [0xF4A6A0, 0xB9545A], .init(x: 80, y: 57), .init(x: 84, y: 71)) }
    turn(-14 + 38 * open) { shade(ParrotArt.beakBottom, [0xD85A12, 0x7E2A04], .init(x: 80, y: 54), .init(x: 88, y: 76)) }
    // Bare white cheek with the fine feather lines a macaw has.
    c.saveGState(); c.setShadow(offset: .zero, blur: 26, color: col(0x14167E)); c.beginTransparencyLayer(auxiliaryInfo: nil)
    shade(ParrotArt.cheek, [0xFFFFFF, 0xC9D3F6], .init(x: 66, y: 28), .init(x: 58, y: 70)); c.endTransparencyLayer(); c.restoreGState()
    c.saveGState(); c.addPath(ParrotArt.cheek); c.clip(); c.setStrokeColor(col(0x3C45C8)); c.setLineWidth(0.7); c.setAlpha(0.55)
    for k in 0..<4 { let y = 53 + CGFloat(k) * 4; c.move(to: .init(x: 44, y: y - 4)); c.addQuadCurve(to: .init(x: 80, y: y - 1), control: .init(x: 62, y: y + 5)); c.strokePath() }
    c.restoreGState()
    turn(-15 * open) {
        shade(ParrotArt.beakTop, [0xFFA057, 0xF0660F, 0x9C3503], .init(x: 92, y: 24), .init(x: 100, y: 62))
        c.saveGState(); c.addPath(ParrotArt.beakTop); c.clip(); c.setShadow(offset: .zero, blur: 14, color: col(0xFFFFFF)); c.setStrokeColor(col(0xFFE0C2)); c.setAlpha(0.8); c.setLineWidth(1.6); c.setLineCap(.round)
        c.move(to: .init(x: 80, y: 30)); c.addQuadCurve(to: .init(x: 109, y: 47), control: .init(x: 99, y: 29)); c.strokePath(); c.restoreGState()
    }
    c.setFillColor(col(0x0D0C1A)); c.fillEllipse(in: .init(x: 58.5, y: 37.5, width: 9.5, height: 9.5))
    c.setStrokeColor(col(0xF2B34C)); c.setLineWidth(1.3); c.strokeEllipse(in: .init(x: 58.5, y: 37.5, width: 9.5, height: 9.5))
    c.setFillColor(col(0xFFFFFF)); c.fillEllipse(in: .init(x: 63.4, y: 39.4, width: 2.6, height: 2.6))
}

final class Renderer {
    let dev = MTLCreateSystemDefaultDevice()!, q: MTLCommandQueue, w: Int, h: Int
    let feather, back, copy, bright, post: MTLRenderPipelineState
    let scene_, sum, b1, b2, b1o, b2o, small, shot: MTLTexture, heads: MTLTexture
    init(_ w: Int, _ h: Int, shader: String) throws {
        self.w = w; self.h = h; q = dev.makeCommandQueue()!
        let lib = try dev.makeLibrary(source: String(contentsOfFile: shader, encoding: .utf8), options: nil), d = dev
        func pipe(_ v: String, _ f: String, _ px: MTLPixelFormat, blend: Int) throws -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = lib.makeFunction(name: f)
            let c = p.colorAttachments[0]!; c.pixelFormat = px
            if blend > 0 { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = blend == 1 ? .oneMinusSourceAlpha : .one; c.destinationAlphaBlendFactor = c.destinationRGBBlendFactor }
            return try d.makeRenderPipelineState(descriptor: p)
        }
        func tex(_ w: Int, _ h: Int, _ f: MTLPixelFormat, shared: Bool = false) -> MTLTexture {
            let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            t.usage = [.renderTarget, .shaderRead, .shaderWrite]; t.storageMode = shared ? .shared : .private
            return d.makeTexture(descriptor: t)!
        }
        feather = try pipe("fv", "ff", .rgba16Float, blend: 1); back = try pipe("qv", "bg", .rgba16Float, blend: 0)
        copy = try pipe("qv", "cp", .rgba32Float, blend: 2); bright = try pipe("qv", "bright", .rgba16Float, blend: 0); post = try pipe("qv", "post", .bgra8Unorm, blend: 0)
        scene_ = tex(w, h, .rgba16Float); sum = tex(w, h, .rgba32Float); shot = tex(w, h, .bgra8Unorm, shared: true)
        small = tex(w / 4, h / 4, .rgba16Float); b1 = tex(w / 4, h / 4, .rgba16Float); b2 = tex(w / 4, h / 4, .rgba16Float); b1o = b1; b2o = b2
        // The head at eight beak openings.
        let n = 1024, td = MTLTextureDescriptor(); td.textureType = .type2DArray; td.pixelFormat = .bgra8Unorm_srgb; td.width = n; td.height = n; td.arrayLength = 8
        td.mipmapLevelCount = 8; td.usage = .shaderRead; td.storageMode = .shared
        heads = d.makeTexture(descriptor: td)!
        for i in 0..<8 {
            let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            c.translateBy(x: 0, y: CGFloat(n)); c.scaleBy(x: CGFloat(n) / 140, y: -CGFloat(n) / 140); c.translateBy(x: 0, y: 24)
            drawFace(c, open: CGFloat(i) / 7)
            heads.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, slice: i, withBytes: c.data!, bytesPerRow: n * 4, bytesPerImage: n * n * 4)
        }
        let cb = q.makeCommandBuffer()!, bl = cb.makeBlitCommandEncoder()!; bl.generateMipmaps(for: heads); bl.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    }

    func frame(_ t: Float, _ no: Int, sub: Int) -> [UInt8] {
        let cb = q.makeCommandBuffer()!, size = SIMD2(Float(w), Float(h))
        func pass(_ t: MTLTexture, clear: Bool, _ body: (MTLRenderCommandEncoder) -> Void) {
            let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = clear ? .clear : .load
            p.colorAttachments[0].clearColor = .init(red: 0, green: 0, blue: 0, alpha: 0); p.colorAttachments[0].storeAction = .store
            let e = cb.makeRenderCommandEncoder(descriptor: p)!; body(e); e.endEncoding()
        }
        let len = MemoryLayout<U>.stride
        for s in 0..<sub {
            let ts = t + (Float(s) + 0.5) / Float(sub) * 0.55 / 60 - 0.275 / 60
            var u = uniforms(ts, size, SIMD2(rnd(s, 1) - 0.5, rnd(s, 2) - 0.5) * 2 / size, no)
            let items = scene(ts).map(\.1)
            pass(scene_, clear: true) { e in
                e.setRenderPipelineState(back); e.setFragmentBytes(&u, length: len, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                guard !items.isEmpty else { return }
                e.setRenderPipelineState(feather); e.setVertexBuffer(dev.makeBuffer(bytes: items, length: items.count * MemoryLayout<Inst>.stride), offset: 0, index: 0)
                e.setVertexBytes(&u, length: len, index: 1); e.setFragmentTexture(heads, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 14 * 6, instanceCount: items.count)
            }
            var k = 1 / Float(sub)
            pass(sum, clear: s == 0) { e in e.setRenderPipelineState(copy); e.setFragmentBytes(&k, length: 4, index: 0); e.setFragmentTexture(scene_, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        }
        pass(small, clear: true) { e in e.setRenderPipelineState(bright); e.setFragmentTexture(sum, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        for (r, o) in [(Float(w) / 420, b1), (Float(w) / 70, b2)] { let g = MPSImageGaussianBlur(device: dev, sigma: r); g.edgeMode = .clamp; g.encode(commandBuffer: cb, sourceTexture: small, destinationTexture: o) }
        var u = uniforms(t, size, .zero, no)
        pass(shot, clear: true) { e in
            e.setRenderPipelineState(post); e.setFragmentBytes(&u, length: len, index: 0)
            for (i, t) in [sum, b1, b2].enumerated() { e.setFragmentTexture(t, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        cb.commit(); cb.waitUntilCompleted()
        if let e = cb.error { fatalError("\(e)") }
        var out = [UInt8](repeating: 0, count: w * h * 4)
        shot.getBytes(&out, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return out
    }
}

@main struct Film {
    static func main() throws {
        let a = CommandLine.arguments
        if a[1] == "stills" {
            let r = try Renderer(1200, 840, shader: "intro/scene.metal")
            for s in a.dropFirst(3) {
                var px = r.frame(Float(s)!, 0, sub: 10)
                let c = CGContext(data: &px, width: r.w, height: r.h, bitsPerComponent: 8, bytesPerRow: r.w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
                try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(a[2])/\(s).png"))
            }
        } else {
            let r = try Renderer(Int(a[2])!, Int(a[3])!, shader: "intro/scene.metal")
            for f in 0..<120 { FileHandle.standardOutput.write(Data(r.frame(Float(f) / 60, f, sub: 20))) }
        }
    }
}
