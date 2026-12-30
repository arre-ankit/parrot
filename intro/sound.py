# The film's sound, timed to the picture. Usage: python3 intro/sound.py out.wav
import math, random, struct, sys, wave
R = 48000; N = 2 * R; random.seed(7)
L = [0.0] * N; Rr = [0.0] * N
def sm(t, a, b): x = min(1, max(0, (t - a) / (b - a))); return x * x * (3 - 2 * x)
def put(i, v, pan):
    a = (pan + 1) * math.pi / 4; L[i] += v * math.cos(a); Rr[i] += v * math.sin(a)
def whoosh(t0, t1, freq, amp, gain, pan, q=0.7):
    lo = bp = 0.0
    for i in range(int(t0 * R), min(N, int(t1 * R))):
        t = i / R; f = 2 * math.sin(math.pi * min(9000, freq(t)) / R)
        hp = random.uniform(-1, 1) - lo - q * bp; bp += f * hp; lo += f * bp
        put(i, bp * amp(t) * gain, pan(t))
def bell(t0, f, gain, pan, decay):
    for i in range(int(t0 * R), N):
        t = i / R - t0; e = min(1, t / 0.003)
        v = math.sin(2 * math.pi * f * t) * math.exp(-t * decay) + 0.35 * math.sin(2 * math.pi * f * 2.76 * t) * math.exp(-t * decay * 2.4) + 0.12 * math.sin(2 * math.pi * f * 5.4 * t) * math.exp(-t * decay * 4)
        put(i, v * e * gain, pan)
# The voice: soft notes on each syllable, climbing.
for k, (t, f) in enumerate([(0.03, 293.66), (0.09, 440), (0.18, 369.99), (0.26, 587.33), (0.34, 659.26)]): bell(t, f, 0.10 + 0.015 * k, (-1) ** k * 0.35, 7)
# Bars let go: a short rise, then a deep soft drop.
whoosh(0.10, 0.62, lambda t: 300 + 5200 * sm(t, 0.12, 0.47), lambda t: sm(t, 0.12, 0.45) ** 2 * (1 - sm(t, 0.45, 0.60)), 0.16, lambda t: 0)
ph = 0
for i in range(int(0.44 * R), N):
    t = i / R - 0.44; ph += 2 * math.pi * (42 + 58 * math.exp(-t * 14)) / R; put(i, math.sin(ph) * min(1, t / 0.006) * math.exp(-t * 4.6) * 0.50, 0)
# Feathers flutter into place, left and right.
for side, rate in ((-0.8, 27), (0.8, 31)):
    whoosh(0.46, 1.10, lambda t: 2600 - 1300 * sm(t, 0.5, 1.0), lambda t: sm(t, 0.46, 0.62) * (1 - sm(t, 0.80, 1.08)) * (0.35 + 0.65 * max(0, math.sin(2 * math.pi * rate * t)) ** 2), 0.10, lambda t: side)
# The wings open: D major with an open ninth, swelling to the full spread.
for f, g, pan in [(73.42, .16, 0), (110, .12, -.2), (146.83, .11, .2), (220, .085, -.5), (293.66, .07, .5), (369.99, .06, -.6), (659.26, .035, .7), (880, .022, -.7)]:
    for det in (-0.0022, 0.0019):
        p = random.random() * 6.28
        for i in range(int(0.46 * R), N):
            t = i / R; e = sm(t, 0.46, 1.08) ** 1.5 * (1 - 0.55 * sm(t, 1.25, 1.6)); w = 2 * math.pi * f * (1 + det) * t + p; b = 0.25 + 0.75 * sm(t, 0.6, 1.1)
            put(i, (math.sin(w) + b * 0.45 * math.sin(2 * w) + b * 0.22 * math.sin(3 * w) + b * 0.10 * math.sin(4 * w)) * e * g * 0.5, pan)
# One wingbeat past your head.
g = lambda c, s: (lambda t: math.exp(-((t - c) / s) ** 2))
whoosh(1.05, 1.75, lambda t: 260 + 1500 * g(1.36, 0.10)(t), g(1.35, 0.10), 0.62, lambda t: -0.45, 0.9)
whoosh(1.05, 1.75, lambda t: 220 + 1300 * g(1.38, 0.10)(t), g(1.37, 0.10), 0.62, lambda t: 0.45, 0.9)
ph = 0
for i in range(int(1.27 * R), N):
    t = i / R - 1.27; ph += 2 * math.pi * (38 + 40 * math.exp(-t * 16)) / R; put(i, math.sin(ph) * min(1, t / 0.02) * math.exp(-t * 7) * 0.34, 0)
# Five bars land, five notes.
for t, f, pan in [(1.630, 587.33, 0), (1.675, 739.99, -.3), (1.695, 880, .3), (1.720, 1174.66, -.55), (1.740, 1479.98, .55)]: bell(t, f, 0.13, pan, 8)
# A room around it all.
def room(x, sizes):
    out = [0.0] * N
    for s in sizes:
        buf = [0.0] * s; j = 0; low = 0.0
        for i in range(N):
            y = buf[j]; low += 0.35 * (y - low); buf[j] = x[i] + low * 0.80; out[i] += y; j = (j + 1) % s
    return out
a = room(L, (1687, 1933, 2297, 2657)); b = room(Rr, (1741, 1999, 2203, 2731))
for i in range(N):
    fade = 1 - sm(i / R, 1.90, 2.0); L[i] = math.tanh((L[i] + 0.10 * a[i]) * 1.1) * fade; Rr[i] = math.tanh((Rr[i] + 0.10 * b[i]) * 1.1) * fade
k = 0.80 / max(max(map(abs, L)), max(map(abs, Rr)))
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(R)
    w.writeframes(b''.join(struct.pack('<hh', int(L[i] * k * 32767), int(Rr[i] * k * 32767)) for i in range(N)))
