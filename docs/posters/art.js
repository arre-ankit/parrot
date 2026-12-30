// Seven flat drawings, no libraries. Each returns SVG text and fills the box you give it.
// Usage: draw('#hero .art', ring({ words: 'Tiny' })) or put data-art="ring" on an element.
const rnd = seed => () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
const svg = (w, h, body, fit = 'xMidYMax meet') => `<svg viewBox="0 0 ${w} ${h}" width="100%" height="100%" preserveAspectRatio="${fit}" fill="none">${body}</svg>`;
const SET = ['#fff', '#0d0c1a', '#b9dcf8', '#ff7a45', '#8f8df2'];

const sign = (k, c) => [`<circle r="11" fill="${c}"/>`, `<circle r="9" stroke="${c}" stroke-width="6"/>`, `<path d="M-13 0H13M0-13V13" stroke="${c}" stroke-width="6"/>`, `<path d="M-10-12 13 0-10 12z" fill="${c}"/>`, `<path d="M-10 11V-3M0 11V-11M10 11V3" stroke="${c}" stroke-width="6"/>`][k % 5];

// Many small things in a heap. Pass icons (SVG text drawn around 0,0) to use real logos.
export const pile = ({ count = 74, icons, colors = SET, seed = 7 } = {}) => {
  const r = rnd(seed), cols = 11, s = 84; let b = '';
  for (let i = 0; i < count; i++) {
    const row = Math.floor(i / cols), top = count - i <= cols, x = 40 + (i % cols) * 92 + (row % 2) * 40 + (r() - .5) * 26, y = 960 - row * 76 + (r() - .5) * 22 - (top ? r() * 60 : 0), c = colors[Math.floor(r() * colors.length)];
    b += `<g transform="translate(${x.toFixed()} ${y.toFixed()}) rotate(${((r() - .5) * 80).toFixed()})"><rect x="${-s / 2}" y="${-s / 2}" width="${s}" height="${s}" rx="20" fill="${c}"/>${icons ? icons[i % icons.length] : sign(Math.floor(r() * 5), c === '#0d0c1a' ? '#fff' : '#0d0c1a')}</g>`;
  }
  return svg(1000, 1000, b, 'xMidYMax slice');
};

// People, companies or tools around one idea.
export const ring = ({ count = 20, colors = ['#0d0c1a', '#0f5b43', '#c79a54', '#ec4d78', '#5a2a75', '#30336b', '#ff7a45'], center = '' } = {}) => {
  let b = '';
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2 - Math.PI / 2, near = (1 + Math.sin(a)) / 2, R = 28 + near * 42;
    b += `<g transform="translate(${(500 + Math.cos(a) * 400).toFixed(1)} ${(500 + Math.sin(a) * 360).toFixed(1)})"><circle r="${R.toFixed(1)}" fill="${colors[i % colors.length]}"/><g transform="scale(${(R / 34).toFixed(2)})">${sign(i, '#fff')}</g></g>`;
  }
  return svg(1000, 1000, b + center, 'xMidYMid meet');
};

// Something technical: a field of cubes, some of them lit to a height.
export const cubes = ({ size = 11, lit = { 27: 2, 38: 3, 60: 2, 72: 4, 95: 3 }, line = '#5b5953', glow = '#9be7f5' } = {}) => {
  const w = 60, h = 35; let b = '';
  for (let i = 0; i < size * size; i++) {
    const x = i % size, y = Math.floor(i / size), n = lit[i] || 0, k = 30 + n * 62, cx = 500 + (x - y) * w, cy = 260 + (x + y) * h - (n ? k - 30 : 0), on = n > 0;
    b += `<g transform="translate(${cx} ${cy})" stroke="${on ? glow : line}" stroke-width="2" stroke-linejoin="round"><path d="M${-w + 5} 0V${k}L0 ${h - 3 + k}V${h - 3}z" fill="${on ? glow : '#171717'}" fill-opacity="${on ? .45 : 1}"/><path d="M${w - 5} 0V${k}L0 ${h - 3 + k}V${h - 3}z" fill="${on ? glow : '#171717'}" fill-opacity="${on ? .25 : 1}"/><path d="M0 ${-h + 3} ${w - 5} 0 0 ${h - 3} ${-w + 5} 0z" fill="${on ? glow : '#1c1c1c'}"/></g>`;
  }
  return svg(1000, 1000, b, 'xMidYMid slice');
};

// A friendly crowd, standing along the bottom edge. look: where every eye points, in degrees (0 is right, 90 is down).
export const crowd = ({ count = 5, look = 0, ink = '#06323a', colors = ['#ee5030', '#a6c6b6', '#f1ae2b', '#0089a6', '#cf9c6e', '#7a50d0', '#b5dfee'], heights = [.42, .6, .38, .74, .48, .64, .4] } = {}) => {
  const w = 1000 / count, dx = Math.cos(look * Math.PI / 180), dy = Math.sin(look * Math.PI / 180); let b = '';
  const eye = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff"/><circle cx="${x + dx * r * .42}" cy="${y + dy * r * .42}" r="${r * .48}" fill="${ink}"/><circle cx="${x + dx * r * .42 + r * .14}" cy="${y + dy * r * .42 - r * .16}" r="${r * .13}" fill="#fff"/>`;
  for (let i = 0; i < count; i++) {
    const x = w * (i + .5), y = 1000 - 760 * heights[i % 7], c = colors[i % 7], e = w * .19;
    if (i % 3 === 0) b += `<path d="M${x - w * .12} ${y + 6}l${-w * .1} ${-w * .3}M${x} ${y + 6}v${-w * .32}M${x + w * .12} ${y + 6}l${w * .1} ${-w * .3}" stroke="${ink}" stroke-width="5" stroke-linecap="round"/>`;
    if (i % 3 === 1) b += `<circle cx="${x - w * .32}" cy="${y + w * .12}" r="${w * .13}" fill="${c}"/><circle cx="${x + w * .32}" cy="${y + w * .12}" r="${w * .13}" fill="${c}"/>`;
    b += `<path d="M${x - w * .505} 1001V${y + w * .5}a${w * .505} ${w * .505} 0 0 1 ${w * 1.01} 0V1001z" fill="${c}"/>` + (i === 3 ? eye(x, y + w * .45, e * 1.45) : eye(x - w * .2, y + w * .44, e) + eye(x + w * .2, y + w * .44, e));
    b += i === 2 ? `<ellipse cx="${x}" cy="${y + w * .82}" rx="${w * .09}" ry="${w * .11}" fill="${ink}"/>` : `<path d="M${x - w * .13} ${y + w * .76}q${w * .13} ${w * .17} ${w * .26} 0" stroke="${ink}" stroke-width="6" stroke-linecap="round"/>`;
  }
  return svg(1000, 1000, b, 'xMidYMax slice');
};

// A film countdown. n: the number, turn: how far the sweep has gone, in degrees.
export const countdown = ({ n = 3, turn = 142, ink = '#121212', bg = '#dcf64a' } = {}) => {
  const p = (a, r) => `${(500 + r * Math.sin(a * Math.PI / 180)).toFixed(1)} ${(500 - r * Math.cos(a * Math.PI / 180)).toFixed(1)}`, d = `M500 500L${p(0, 360)}A360 360 0 ${turn > 180 ? 1 : 0} 1 ${p(turn, 360)}z`, t = c => `<text x="500" y="696" text-anchor="middle" font-family="Anton" font-size="490" fill="${c}">${n}</text>`;
  return svg(1000, 1000, `<path d="M-900 500H1900M500 60V1900" stroke="${ink}" stroke-width="5"/><circle cx="500" cy="500" r="360" fill="${bg}"/>${t(ink)}<clipPath id="sweep"><path d="${d}"/></clipPath><path d="${d}" fill="${ink}"/><g clip-path="url(#sweep)">${t(bg)}</g><circle cx="500" cy="500" r="360" stroke="${ink}" stroke-width="12"/><circle cx="500" cy="500" r="402" stroke="${ink}" stroke-width="5"/>`, 'xMidYMid meet');
};

// Pages, cards or layers stacked in space. labels: short words, bottom to top.
export const layers = ({ labels = ['', '', '', ''], ink = 'currentColor', fills = ['#fff', '#b9dcf8', '#ffd0c2', '#dcf64a'] } = {}) => {
  let b = ''; const gap = 520 / Math.max(1, labels.length - 1);
  labels.forEach((l, i) => { const y = 760 - i * gap; b += `<g transform="translate(500 ${y})"><path d="M0-190 400 0 0 190-400 0z" fill="${fills[i % fills.length]}" stroke="${ink}" stroke-width="5" stroke-linejoin="round"/><path d="M-400 0V24L0 214 400 24V0L0 190z" fill="${ink}"/><g transform="matrix(.89 .425 -.89 .425 0 0)"><text x="-190" y="205" font-family="Instrument Sans" font-weight="600" font-size="62" letter-spacing="-2" fill="#121212">${l}</text></g></g>`; });
  return svg(1000, 1000, b, 'xMidYMid meet');
};

// Painted scenery. view: 'sea' (a boat), 'bridge' (a train) or 'path' (someone walking). time: 'day', 'dusk' or 'night'.
// Leaves the top 40% calm for words. mono: true makes it quiet enough to sit behind a logo.
export const scene = ({ view = 'sea', time = 'day', seed = 5, mono = false } = {}) => {
  const P = mono ? ['#1d4a43', '#1a433d', '#163b36', '#113029', '#1b4a44', '#2a5f56', '#2f665c', '#dfe9d8'] : { day: ['#1f6b78', '#4d93a0', '#2d7480', '#124a4c', '#2b8f92', '#d8efe6', '#f3e6bd', '#e4553a'], dusk: ['#ff9460', '#e0775a', '#a9584f', '#2f4a45', '#3f9a8a', '#ffe3bd', '#ffe9b8', '#0d2f33'], night: ['#142d78', '#2c4d9c', '#1c3a80', '#0b1d47', '#1d4f9a', '#cfe0ff', '#f4f0dc', '#ff6a45'] }[time];
  const [sky, far, mid, near, water, light, sun, hot] = P, r = rnd(seed), W = 1600; let b = `<rect width="${W}" height="1000" fill="${sky}"/>`;
  b += `<circle cx="1010" cy="380" r="58" fill="${sun}" ${mono ? 'opacity=".12"' : ''}/>`;
  for (let i = 0; i < 11; i++) { const x = r() * W, y = 330 + r() * 110, w = 70 + r() * 190; b += `<path d="M${x} ${y}h${w}m${-w * .7} 13h${w * .5}" stroke="${light}" stroke-width="5" stroke-linecap="round" opacity="${mono ? .1 : .5}"/>`; }
  // a range of hills with short brush strokes down the lit side
  const range = (base, tall, step, fill, ink, marks) => {
    let d = `M0 1000V${base}`, y = base, up = 1, strokes = '';
    for (let x = 0; x <= W + step; x += step) { const px = x - step, py = y; y = base - tall * (.25 + .75 * Math.abs(Math.sin(x / 210 + seed + base))) - r() * tall * .3; d += `L${x.toFixed()} ${y.toFixed()}`; if (marks) for (let k = 0; k < marks; k++) { const t = r(), sx = px + (x - px) * t, sy = py + (y - py) * t + 6 + r() * tall * .7; strokes += `M${sx.toFixed()} ${sy.toFixed()}l${(6 + r() * 16).toFixed()} ${(12 + r() * 26).toFixed()}`; } }
    return `<path d="${d}V1000z" fill="${fill}"/><path d="${strokes}" stroke="${ink}" stroke-width="3.5" stroke-linecap="round" opacity="${mono ? .5 : .55}"/>`;
  };
  b += range(610, 170, 42, far, light, 1) + range(630, 95, 34, mid, far, 2) + `<rect y="622" width="${W}" height="400" fill="${water}"/>`;
  let w1 = '', w2 = '';
  for (let i = 0; i < 230; i++) { const t = r() ** .7, y = 634 + t * 360, x = r() * W, w = 14 + t * 60, m = `M${x.toFixed()} ${y.toFixed()}q${(w / 4).toFixed()} ${(-3 - t * 7).toFixed()} ${(w / 2).toFixed()} 0t${(w / 2).toFixed()} 0`; i % 3 ? (w1 += m) : (w2 += m); }
  b += `<path d="${w1}" stroke="${mid}" stroke-width="5" stroke-linecap="round" opacity=".6"/><path d="${w2}" stroke="${light}" stroke-width="4" stroke-linecap="round" opacity="${mono ? .15 : .75}"/>`;
  if (view === 'sea') {
    for (let i = 0; i < 9; i++) { const t = i / 9, y = 735 + t * 265, s = 26 + t * 250; b += `<path d="M${800 - s} ${y + 26}Q${800 - s * .5} ${y - 4} ${800 - s * .32} ${y + 14}M${800 + s} ${y + 26}Q${800 + s * .5} ${y - 4} ${800 + s * .32} ${y + 14}" stroke="${light}" stroke-width="${5 + t * 9}" stroke-linecap="round" opacity="${mono ? .3 : .95}"/>`; }
    b += `<path d="M764 706h72l-13 38h-46z" fill="${near}"/><path d="M780 676h40v30h-40z" fill="${light}"/><path d="M792 650h15v26h-15z" fill="${hot}"/><path d="M764 706h72" stroke="${hot}" stroke-width="8"/>`;
  }
  if (view === 'bridge') {
    let legs = ''; for (let x = 20; x < W; x += 195) legs += `M${x} 1000V612M${x + 28} 1000V612M${x + 28} 760Q${x + 111} 590 ${x + 195} 760`;
    b += `<path d="${legs}" stroke="${near}" stroke-width="17"/><path d="M0 604H${W}" stroke="${light}" stroke-width="22"/><path d="M0 617H${W}" stroke="${near}" stroke-width="9"/>`;
    for (let i = 0; i < 5; i++) b += `<rect x="${560 + i * 98}" y="556" width="92" height="38" rx="${i === 4 ? 12 : 5}" fill="${hot}"/><path d="M${572 + i * 98} 571h68" stroke="${light}" stroke-width="10" stroke-dasharray="14 7"/>`;
  }
  if (view === 'path') {
    b += `<path d="M784 640h32L1090 1000H510z" fill="${sun}"/>`; let planks = '';
    for (let i = 1; i < 17; i++) { const t = (i / 17) ** 1.9, y = 640 + 360 * t; planks += `M${784 - 274 * t} ${y}H${816 + 274 * t}`; }
    b += `<path d="${planks}" stroke="${mid}" stroke-width="4" opacity=".6"/>`;
    for (const q of [-1, 1]) { let p = `M${800 + q * 16} 626L${800 + q * 300} 880`; for (let i = 1; i < 9; i++) { const t = (i / 9) ** 1.6; p += `M${800 + q * (16 + 274 * t)} ${640 + 360 * t}V${626 + 250 * t}`; } b += `<path d="${p}" stroke="${near}" stroke-width="7" stroke-linecap="round"/>`; }
    b += `<path d="M786 806l4-66q10-16 22 0l4 66M794 800v44M807 800v44" fill="${near}" stroke="${near}" stroke-width="9" stroke-linejoin="round" stroke-linecap="round"/><circle cx="801" cy="718" r="13" fill="${near}"/>`;
  }
  // pines leaning in from both edges of the picture
  const pine = (x, y, h) => { let p = ''; for (let k = 0; k < 6; k++) { const t = k / 6, w = h * (.1 + t * .24), yy = y - h + h * t * .92; p += `M${x} ${yy - h * .1}L${x + w} ${yy + h * .13}L${x + w * .3} ${yy + h * .1}L${x} ${yy + h * .16}L${x - w * .3} ${yy + h * .1}L${x - w} ${yy + h * .13}z`; } return p; };
  let trees = ''; for (let i = 0; i < 15; i++) for (const q of [0, 1]) { const t = i / 15, x = 470 * t; trees += pine(q ? W - x : x, 690 + t * 40 - (1 - t) * 60 + r() * 20, (1 - t) * 190 + 50); }
  b += `<path d="M0 590Q300 640 520 ${view === 'path' ? 690 : 720}L0 830zM${W} 590Q${W - 300} 640 ${W - 520} ${view === 'path' ? 690 : 720}L${W} 830z" fill="${near}"/><path d="${trees}" fill="${near}"/>`;
  return svg(W, 1000, b, 'xMidYMid slice');
};


// ---- Parrot, from Sources/Parrot/ParrotArt.swift ----
const BLUE = { body: '#2a2ee8', wing: '#1b1eb4', cheek: '#fff', beak: '#e8590c', low: '#c24505' }, WHITE = { body: '#fff', wing: '#b9dcf8', cheek: '#d9ecfb', beak: '#ff7a2e', low: '#e8590c' };
const COLORS = { blue: BLUE, white: WHITE, ink: { ...BLUE, body: '#0d0c1a', wing: '#2b2947' }, sky: { ...WHITE, body: '#b9dcf8', wing: '#7fb6e6', cheek: '#fff' }, orange: { body: '#ff7a45', wing: '#e8590c', cheek: '#fff', beak: '#0d0c1a', low: '#2b2947' } };
const p = (d, f) => `<path d="${d}" fill="${f}"/>`;
export const head = (c = 'blue', open = .9) => { const k = COLORS[c]; return p('M 40 20 C 30 8 18 2 6 4 C 10 16 20 26 36 30 Z', k.body) + p('M 46 17 C 40 4 30 -8 16 -12 C 16 2 24 16 40 26 Z', k.wing) + p('M 54 16 C 54 2 48 -12 36 -20 C 32 -6 36 10 46 22 Z', k.body)
  + (open > .05 ? p('M 72 42 C 84 44 93 49 95 55 C 95 63 90 69 84 72 C 78 72 74 70 71 66 Z', '#0d0c1a') + p('M 76 62 C 80 56 88 56 92 61 C 90 67 86 70 82 71 C 78 70 76 67 76 62 Z', '#f4a6a0') : '')
  + `<g transform="rotate(${-14 + 38 * open} 76 50)">${p('M 76 54 C 86 54 97 59 100 67 C 97 77 82 78 73 68 C 72 62 73 57 76 54 Z', k.low)}</g>` + p('M 14 62 C 10 34 28 14 50 14 C 70 14 82 28 82 46 C 82 64 70 78 52 80 C 34 82 18 78 14 62 Z', k.body) + p('M 56 28 C 70 26 80 36 80 48 C 80 62 70 70 60 68 C 50 66 46 58 46 48 C 46 38 48 30 56 28 Z', k.cheek)
  + `<g transform="rotate(${-15 * open} 76 50)">${p('M 72 25 C 94 18 116 32 116 62 C 116 66 112 67 110 63 C 105 53 94 49 79 50 C 74 44 71 34 72 25 Z', k.beak)}</g><circle cx="62" cy="42" r="6" fill="#0d0c1a"/><circle cx="64" cy="40" r="2" fill="#fff"/>`; };
const plume = (deg, l, w, f, x = -22, y = 170) => `<path transform="translate(${x} ${y}) rotate(${deg})" d="M0 0C${w * .72} ${l * .28} ${w * .8} ${l * .94} 0 ${l}C${-w * .8} ${l * .94} ${-w * .72} ${l * .28} 0 0" fill="${f}"/>`;
export const bird = (c = 'blue', open = .9, tail = ['#b9dcf8', '#8f8df2', '#fff', '#ff7a45', '#b9dcf8']) => { const k = COLORS[c]; return tail.map((f, i) => plume(62 - i * 16, 110 + 18 * Math.sin(i * 1.3 + .6), 24, f)).join('')
  + p('M 16 52 C 0 84 -22 118 -30 158 C -34 184 -14 198 12 192 C 50 184 78 146 80 104 C 81 84 82 66 80 50 Z', k.body) + p('M 14 82 C -8 104 -40 152 -52 206 C -18 196 26 164 40 126 C 46 104 36 82 14 82 Z', k.wing) + p('M 16 84 C -2 100 -24 134 -32 172 C -4 164 26 142 36 116 C 40 98 32 84 16 84 Z', k.body) + head(c, open); };
export const bars = (x, y, hs, w, gap, f) => hs.map((h, i) => `<rect x="${x + i * gap}" y="${y - h / 2}" width="${w}" height="${h}" rx="${w / 2}" fill="${f}"/>`).join('');
export const bust = (c = 'blue', open = 1) => p('M 14 56 C 4 90 -12 120 -16 230 L 96 230 C 98 140 84 104 80 50 Z', COLORS[c].body) + p('M8 92C-10 114-18 140-22 230L26 230C40 170 42 126 36 110C30 94 20 88 8 92Z', COLORS[c].wing) + head(c, open);
// A flock singing along the bottom edge.
export const flock = () => { const L = [['sky', 90, 640, 2.5, .3], ['orange', 420, 560, 2.9, 1], ['white', 800, 480, 3.3, .8], ['ink', 1230, 590, 2.8, .4], ['sky', 1580, 540, 2.9, 1]];
  return svg(2000, 1000, L.map(([c, x, y, s, o]) => `<g transform="translate(${x} ${y}) scale(${s})">${p('M 14 56 C 4 90 -12 120 -16 230 L 96 230 C 98 140 84 104 80 50 Z', COLORS[c].body)}${p('M8 92C-10 114-18 140-22 230L26 230C40 170 42 126 36 110C30 94 20 88 8 92Z', COLORS[c].wing)}${head(c, o)}</g>`).join(''), 'xMidYMax slice'); };
// One big bird on a branch, singing.
export const singer = ({ c = 'white', song = '#b9dcf8', branch = '#1b1eb4', x = 300, y = 170, s = 3.1, tail } = {}) => svg(1000, 1000, `<path d="M-400 ${y + 208 * s}C200 ${y + 212 * s} 700 ${y + 196 * s} 1500 ${y + 176 * s}" stroke="${branch}" stroke-width="30" stroke-linecap="round"/><g transform="translate(${x} ${y}) scale(${s})">${bird(c, .95, tail)}${[14, 24, 42, 52].map(q => `<rect x="${q}" y="184" width="7" height="25" rx="3.5" fill="#ff7a2e"/>`).join('')}${bars(134, 46, [22, 56, 86, 44, 26], 9, 16.5, song)}</g>`, 'xMidYMid slice');
// The talk key, pressed.
export const key = () => svg(1000, 1000, `<rect x="190" y="235" width="620" height="620" rx="120" fill="#0d0c1a"/><rect x="190" y="185" width="620" height="620" rx="120" fill="#fff"/><g transform="translate(500 495) scale(13)" stroke="#0d0c1a" stroke-width="2.6"><path d="M-4-4V4H4V-4ZM-4-4H-8A4 4 0 1 1-4-8ZM4-4V-8A4 4 0 1 1 8-4ZM4 4H8A4 4 0 1 1 4 8ZM-4 4V8A4 4 0 1 1-8 4Z"/></g>`);
// Words arriving at a cursor.
export const typed = () => svg(1000, 1000, `<rect x="110" y="210" width="1100" height="900" rx="60" fill="#fff"/>${[[190, 330, 520], [190, 450, 640], [190, 570, 330]].map(([x, y, w]) => `<rect x="${x}" y="${y}" width="${w}" height="46" rx="23" fill="#0d0c1a"/>`).join('')}<rect x="556" y="535" width="18" height="116" rx="9" fill="#2a2ee8"/>`, 'xMidYMid slice');

const ALL = { flock, singer, key, typed,  scene, pile, ring, cubes, crowd, countdown, layers };
export const draw = (where, art) => { document.querySelector(where).innerHTML = art; };
document.querySelectorAll('[data-art]').forEach(e => { e.innerHTML = ALL[e.dataset.art](JSON.parse(e.dataset.opt || '{}')); });
// The logo, in one place. Set window.MARK in the page to the inside of a 64 by 64 SVG that uses currentColor.
const MARK = c => `<g transform="translate(4 15) scale(.5)">${head(c, .9)}</g>`;
document.querySelectorAll('[data-mark]').forEach(e => { e.innerHTML = `<svg viewBox="0 0 64 64" width="100%" height="100%" style="display:block;overflow:visible">${MARK(e.dataset.mark || 'blue')}</svg>`; });
