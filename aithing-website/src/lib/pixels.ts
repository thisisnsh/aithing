/**
 * The pictures on this site. Each one is a small formula that gives every pixel a tone from 0
 * (background) to 4 (strongest). The page colors them with one accent, so they follow the theme.
 */
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const mix = (a: number, b: number, t: number) => a + (b - a) * clamp(t);
const hash = (x: number, y: number, s = 0) => { const n = Math.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453; return n - Math.floor(n); };
const smooth = (t: number) => t * t * (3 - 2 * t);
const noise = (x: number, y: number, s = 0) => {
  const i = Math.floor(x), j = Math.floor(y), u = smooth(x - i), v = smooth(y - j);
  return mix(mix(hash(i, j, s), hash(i + 1, j, s), u), mix(hash(i, j + 1, s), hash(i + 1, j + 1, s), u), v);
};
const fbm = (x: number, y: number, s = 0) => (noise(x, y, s) * 4 + noise(x * 2, y * 2, s) * 2 + noise(x * 4, y * 4, s)) / 7;
const circle = (x: number, y: number, cx: number, cy: number, r: number) => Math.hypot(x - cx, y - cy) - r;
const box = (x: number, y: number, cx: number, cy: number, w: number, h: number, r = 0) => {
  const dx = Math.abs(x - cx) - w / 2 + r, dy = Math.abs(y - cy) - h / 2 + r;
  return Math.hypot(Math.max(dx, 0), Math.max(dy, 0)) + Math.min(Math.max(dx, dy), 0) - r;
};
const line = (x: number, y: number, ax: number, ay: number, bx: number, by: number) => {
  const t = clamp(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2));
  return Math.hypot(x - ax - (bx - ax) * t, y - ay - (by - ay) * t);
};
const poly = (x: number, y: number, p: number[][]) => {
  let inside = false;
  for (let i = 0, j = p.length - 1; i < p.length; j = i++)
    if (p[i][1] > y !== p[j][1] > y && x < ((p[j][0] - p[i][0]) * (y - p[i][1])) / (p[j][1] - p[i][1]) + p[i][0]) inside = !inside;
  return inside;
};
const heart = (x: number, y: number, cx: number, cy: number, s: number) => {
  const u = (x - cx) / s, v = -(y - cy) / s + 0.12, a = u * u + v * v - 0.32;
  return a * a * a - u * u * v * v * v * 1.15;
};
const ridge = (x: number, s: number, rough = 3) => fbm(x * rough, s * 9.7, s);

/** Shrinks a wide picture toward the middle when the frame is narrower than it needs. */
const fit = (x: number, y: number, a: number, needs: number) => { const f = Math.min(1, a / needs); return [a / 2 + (x - a / 2) / f, 0.5 + (y - 0.5) / f]; };

/** x runs from 0 to a (width over height), y from 0 at the top to 1. `c` is the middle. */
type Draw = (x: number, y: number, a: number, c: number, n: number) => number;

const mountain: Draw = (x, y, a, c, n) => {
  const k = n * 0.13, px = c + (hash(n, 1) - 0.5) * 0.12 * Math.sign(n), py = 0.24 + hash(n, 2) * 0.05 * Math.sign(n);
  let v = mix(0.9, 0.05, y * 1.5);
  if (circle(x, y, px + a * 0.27, 0.22, 0.085) < 0) v = 2.9;
  const far = 0.6 - ridge(x + k, 3) * 0.22;
  if (y > far) v = mix(1.7, 1, (y - far) * 4);
  const peak = py + Math.abs(x - px) * 1.02 + (noise(x * 11, 5) - 0.5) * 0.07;
  if (y > peak) v = x + (noise(y * 9, 2) - 0.5) * 0.1 > px ? 3.1 : 2.2;
  if (y > peak && y < py + 0.16 + (noise(x * 16, 7) - 0.5) * 0.12) v = x > px ? 1.1 : 0;
  const hill = 0.83 - ridge(x + k, 8) * 0.13;
  if (y > hill) v = 4;
  return v;
};

const arts: Record<string, Draw> = {
  // Ideas
  heart: (x, y, a, c) => {
    const d = heart(x, y, c, 0.5, 0.62), away = clamp((x - c) / (a * 0.5));
    const loose = hash(Math.floor(x * 30), Math.floor(y * 30), 4) < away * 1.25 - 0.28;
    if (d < 0 && !loose) return mix(3.9, 2.2, (y - 0.12) * 1.1) - fbm(x * 5, y * 5) * 0.8;
    const drift = heart(x - 0.16 - away * 0.2, y + (hash(Math.floor(y * 30), 3) - 0.5) * 0.16, c, 0.5, 0.7);
    return drift < 0.01 && x > c && hash(Math.floor(x * 30), Math.floor(y * 30), 9) > 0.62 + away * 0.25 ? 2.6 : 0.12;
  },
  phone: (x, y, a, c) => {
    const d = box(x, y, c, 0.5, 0.46, 0.84, 0.09);
    if (d > 0.025) return 0.05;
    if (d > -0.012) return 4;
    const r = Math.hypot(x - c, y - 0.48);
    return clamp(3.3 - r * 7.4 + Math.sin(r * 58) * 0.75, 0.15, 3.6);
  },
  cloud: (x, y, a, c) => {
    const d = Math.min(circle(x, y, c - 0.24, 0.4, 0.17), circle(x, y, c + 0.02, 0.3, 0.23), circle(x, y, c + 0.28, 0.41, 0.16), box(x, y, c, 0.47, 0.72, 0.2, 0.1));
    if (d < 0) return mix(0.8, 2.6, (y - 0.08) * 1.9) + fbm(x * 6, y * 6) * 0.7;
    const col = Math.floor(x * 26);
    return y > 0.55 && Math.abs(x - c) < 0.36 && hash(col, Math.floor(y * 16 + hash(col, 1) * 9)) > 0.72 + (y - 0.55) * 0.5 ? 3 : 0.08;
  },
  chip: (x, y, a, c) => {
    const d = box(x, y, c, 0.5, 0.56, 0.56, 0.05);
    const pin = (u: number, v: number) => Math.abs(u) < 0.25 && (u * 9 + 50) % 1 > 0.5 && Math.abs(v) > 0.28 && Math.abs(v) < 0.4;
    if (d > 0) return pin(x - c, y - 0.5) || pin(y - 0.5, x - c) ? 3 : 0.08;
    const q = Math.max(Math.abs(x - c), Math.abs(y - 0.5));
    return q < 0.13 ? 0.1 + hash(Math.floor(x * 24), Math.floor(y * 24)) * 3.6 : 3.4 - q * 2;
  },
  key: (px, py, a, c) => {
    const [x, y] = fit(px, py, a, 1.42);
    const ring = Math.abs(circle(x, y, c - 0.38, 0.5, 0.16)) - 0.055;
    const bar = Math.min(box(x, y, c + 0.14, 0.5, 0.72, 0.1), box(x, y, c + 0.4, 0.6, 0.09, 0.15), box(x, y, c + 0.24, 0.58, 0.07, 0.11));
    if (Math.min(ring, bar) < 0) return mix(2.4, 3.9, (y - 0.3) * 2.2);
    return clamp(1.15 - Math.hypot(x - c + 0.38, y - 0.5) * 1.7, 0.05, 1.4);
  },
  plane: (x, y, a, c) => {
    const u = x - c, body = poly(u, y, [[0.5, 0.22], [-0.52, 0.5], [-0.17, 0.6], [-0.1, 0.84], [0.03, 0.68], [0.24, 0.77]]);
    const fold = poly(u, y, [[0.5, 0.22], [-0.17, 0.6], [-0.1, 0.84], [-0.05, 0.64]]);
    if (body) return fold ? 3.9 : y + u * 0.27 < 0.47 ? 2.2 : 3;
    const trail = Math.abs(y - 0.72 - Math.sin(u * 9) * 0.035) < 0.012 && u < -0.24 && Math.floor(x * 22) % 2 === 0;
    return trail ? 2.4 : fbm(x * 2.2, y * 5, 3) > 0.62 ? 0.75 : 0.08;
  },
  moon: (x, y, a, c) => {
    const d = circle(x, y, c, 0.46, 0.3), bite = circle(x, y, c + 0.15, 0.37, 0.27);
    if (d < 0 && bite > 0) return 2.7 + fbm(x * 8, y * 8) * 1.2;
    if (hash(Math.floor(x * 24), Math.floor(y * 24), 6) > 0.972) return 3;
    return clamp(1.1 - Math.abs(d) * 3.4, 0.05, 1.1);
  },
  door: (x, y, a, c) => {
    const open = box(x, y, c, 0.5, 0.34, 0.7), leaf = poly(x, y, [[c + 0.17, 0.15], [c + 0.38, 0.23], [c + 0.38, 0.93], [c + 0.17, 0.85]]);
    if (leaf) return circle(x, y, c + 0.33, 0.57, 0.022) < 0 ? 0 : 3.7;
    if (open < 0) return mix(0, 1.5, (0.85 - y) * 1.5);
    if (y > 0.85) return clamp(1.9 - Math.abs(x - c) * (2.8 - (y - 0.85) * 8), 0, 1.9) > 0.6 ? 0.35 : 3;
    return 2.5 + fbm(x * 4, y * 4) * 0.7;
  },
  house: (x, y, a, c) => {
    if (poly(x, y, [[c, 0.12], [c + 0.46, 0.47], [c - 0.46, 0.47]])) return 3.8;
    if (box(x, y, c, 0.66, 0.68, 0.42) < 0) {
      if (box(x, y, c, 0.63, 0.4, 0.24, 0.03) < 0) return box(x, y, c, 0.63, 0.33, 0.17) < 0 ? 0.2 + (Math.floor(y * 26) % 2 && x - c < hash(Math.floor(y * 26), 2) * 0.26 - 0.1 ? 2.4 : 0) : 4;
      return box(x, y, c, 0.79, 0.2, 0.035) < 0 ? 4 : 2.1;
    }
    return y > 0.87 ? 1.3 : clamp(0.9 - Math.hypot(x - c, y - 0.6) * 1.1, 0.05, 1);
  },
  stack: (px, py, a, c) => {
    const [x, y] = fit(px, py, a, 1.62);
    // Four squares whose areas match the download sizes of the four models.
    const sizes = [0.65, 1.13, 1.74, 3.05], k = 0.26;
    let left = c - 0.716;
    for (const [i, s] of sizes.entries()) {
      const w = Math.sqrt(s) * k;
      if (x > left && x < left + w && y < 0.8 && y > 0.8 - w) return 1.3 + i * 0.85 + fbm(x * 6, y * 6) * 0.5;
      left += w + 0.05;
    }
    return y > 0.8 && y < 0.825 ? 1.6 : 0.06;
  },
  shrink: (x, y, a, c) => {
    // One ball, drawn with fewer and fewer tones from left to right.
    const d = circle(x, y, c, 0.5, 0.38);
    if (d > 0) return y > 0.88 && Math.abs(x - c) < 0.4 ? 0.8 : 0.06;
    const light = clamp(0.25 + Math.hypot(x - c + 0.13, y - 0.36) * 1.5) * 4, part = Math.floor(((x - c) / 0.76 + 0.5) * 4);
    return part <= 0 ? light : Math.round(light / part) * part - 0.001;
  },
  fingerprint: (x, y, a, c) => {
    const s = 0.8, u = (x - c + s / 2) / s, v = (y - 0.1) / s;
    if (u < 0 || v < 0 || u >= 1 || v >= 1) return 0.05;
    return hash(Math.floor(u * 16), Math.floor(v * 16), 12) ** 1.4 * 4.2;
  },
  hay: (x, y, a, c) => {
    if (line(x, y, c - 0.34, 0.3, c + 0.32, 0.66) < 0.022) return 4;
    let v = 0.06;
    for (let i = 0; i < 90; i++) {
      const hx = hash(i, 1) * a, hy = 0.12 + hash(i, 2) * 0.8, t = hash(i, 3) * 3.1;
      if (line(x, y, hx, hy, hx + Math.cos(t) * 0.24, hy + Math.sin(t) * 0.24) < 0.009) v = 1 + hash(i, 4) * 0.8;
    }
    return v;
  },
  balance: (x, y, a, c) => {
    if (circle(x, y, c - 0.3, 0.46, 0.33) < 0) return 0.9 + fbm(x * 4, y * 4) * 1.5;
    if (circle(x, y, c + 0.42, 0.62, 0.17) < 0) return 3 + fbm(x * 5, y * 5);
    return y > 0.79 && y < 0.815 ? 2.2 : 0.06;
  },
  hook: (x, y, a, c) => {
    const mail = box(x, y, c - 0.12, 0.62, 0.62, 0.42, 0.03);
    const wire = Math.min(line(x, y, c + 0.34, 0, c + 0.34, 0.44), Math.abs(circle(x, y, c + 0.23, 0.46, 0.11)) + (y < 0.46 ? 1 : 0), line(x, y, c + 0.12, 0.46, c + 0.12, 0.36), line(x, y, c + 0.12, 0.36, c + 0.17, 0.42));
    if (wire < 0.018) return 4;
    if (mail < 0) return Math.abs(y - 0.41 - Math.min(Math.abs(x - c + 0.43), Math.abs(x - c - 0.19)) * 0.72) < 0.02 ? 0 : 2.3 + (y - 0.4) * 1.6;
    return 0.08;
  },
  leak: (x, y, a, c) => {
    const page = box(x, y, c - 0.18, 0.5, 0.54, 0.76, 0.02), gone = clamp((x - c + 0.12) / 0.6);
    const cell = hash(Math.floor(x * 28), Math.floor(y * 28), 2);
    if (page < 0 && cell > gone * 1.7) return Math.floor(y * 15) % 2 && Math.abs(x - c + 0.18) < 0.19 && y > 0.2 && y < 0.8 ? 3.6 : 1.7;
    return x > c - 0.05 && cell < 0.24 - gone * 0.14 && Math.abs(y - 0.5) < 0.4 ? 2.8 : 0.07;
  },
  open: (x, y, a, c) => {
    const w = 0.35, top = 0.45;
    if (poly(x, y, [[c - w, top], [c, top + 0.13], [c, 0.92], [c - w, 0.79]])) return 2.4;
    if (poly(x, y, [[c + w, top], [c, top + 0.13], [c, 0.92], [c + w, 0.79]])) return 3.5;
    if (poly(x, y, [[c - w, top], [c - w - 0.13, top - 0.14], [c - 0.13, top - 0.02], [c, top + 0.13]])) return 1.5;
    if (poly(x, y, [[c + w, top], [c + w + 0.13, top - 0.14], [c + 0.13, top - 0.02], [c, top + 0.13]])) return 1.9;
    return y < top && Math.abs(x - c) < 0.12 + (top - y) * 0.6 && hash(Math.floor(x * 26), Math.floor(y * 26), 5) > 0.55 + (top - y) * 0.75 ? 3 : 0.07;
  },
  bars: (x, y, a) => {
    const n = 6, u = (x / a) * (n + 1) - 0.5, i = Math.floor(u), h = [0.2, 0.27, 0.36, 0.36, 0.53, 0.72][i] ?? 0;
    if (i < 0 || i >= n || u - i > 0.72) return y > 0.88 && y < 0.905 ? 1.5 : 0.06;
    return y < 0.88 && y > 0.88 - h ? 1.2 + i * 0.5 : y > 0.88 && y < 0.905 ? 1.5 : 0.06;
  },
  apple: (x, y, a, c) => {
    // A small square inside a big one: what stays, and what goes out.
    const inner = box(x, y, c - 0.32, 0.5, 0.42, 0.56, 0.08), outer = box(x, y, c + 0.42, 0.5, 0.48, 0.56, 0.04);
    if (inner < 0) return 3.3 - fbm(x * 6, y * 6);
    if (outer < 0) return Math.floor((y - 0.22) / 0.14) % 2 ? 1.6 : 2.2;
    return Math.abs(y - 0.5) < 0.014 && x > c - 0.09 && x < c + 0.16 && Math.floor(x * 28) % 2 ? 3.4 : 0.06;
  },
  waves: (x, y) => 2 + Math.sin(Math.hypot(x - 0.3, y - 0.2) * 24) + Math.sin(Math.hypot(x - 1.5, y - 0.9) * 19),
  // Things
  mountain,
  page: (x, y, a, c) => {
    const sheet = (cx: number, cy: number, tone: number) => box(x, y, cx, cy, 0.46, 0.62, 0.02) < 0 ? tone : -1;
    const top = sheet(c - 0.12, 0.56, 0);
    if (top === 0) { const row = Math.floor((y - 0.33) / 0.052); return row >= 0 && row < 9 && row % 2 === 0 && x > c - 0.28 && x < c + (row === 0 ? -0.08 : hash(row, 3) * 0.12 - 0.02) ? (row === 4 ? 3 : 1.7) : box(x, y, c - 0.12, 0.56, 0.425, 0.585, 0.02) < 0 ? 0 : 3; }
    const mid = sheet(c + 0.03, 0.49, 2.6), back = sheet(c + 0.18, 0.42, 3.8);
    return mid > 0 ? mid : back > 0 ? back : 0.7;
  },
  calendar: (x, y, a, c) => {
    const one = box(x, y, c - 0.14, 0.4, 0.46, 0.34, 0.04), two = box(x, y, c + 0.14, 0.62, 0.46, 0.34, 0.04);
    if (one < 0 && two < 0) return 4;
    if (one < 0) return 2.1; if (two < 0) return 3;
    return Math.abs(((y * 7) % 1) - 0.5) < 0.06 ? 0.95 : 0.06;
  },
  mail: (x, y, a, c) => {
    if (box(x, y, c, 0.53, 0.94, 0.6, 0.04) > 0) return 0.7;
    const flap = 0.23 + (0.47 - Math.abs(x - c)) * 0.78;
    if (Math.abs(y - flap) < 0.02) return 0; if (y < flap) return 3;
    return circle(x, y, c, flap + 0.0, 0.075) < 0 ? 4 : 2.1;
  },
  people: (x, y, a, c) => {
    const one = circle(x, y, c - 0.19, 0.5, 0.33) < 0, two = circle(x, y, c + 0.19, 0.5, 0.33) < 0;
    return one && two ? 4 : one ? 1.6 + (y - 0.2) * 0.8 : two ? 2.5 + (y - 0.2) * 0.7 : 0.06;
  },
  ask: (x, y, a, c) => {
    const d = Math.min(box(x, y, c, 0.45, 0.94, 0.62, 0.16), poly(x, y, [[c - 0.34, 0.7], [c - 0.1, 0.7], [c - 0.38, 0.93]]) ? -1 : 1);
    if (d > 0) return 0.06;
    for (const i of [-1, 0, 1]) if (circle(x, y, c + i * 0.21, 0.45, 0.065) < 0) return 0;
    return mix(2.4, 3.8, y);
  },
  make: (x, y, a, c) => {
    const u = Math.floor((x - c) / 0.17 + 3), v = Math.floor(y / 0.17 - 0.05), key = `${u},${v}`;
    const blocks: Record<string, number> = { '1,4': 3, '2,4': 2.2, '3,4': 3.4, '4,4': 1.6, '2,3': 1.5, '3,3': 2.8, '1,3': 3.8, '3,2': 1.8, '2,0': 3 };
    const gap = ((x - c) / 0.17 + 3) % 1 < 0.08 || (y / 0.17 - 0.05) % 1 < 0.08;
    return blocks[key] && !gap ? blocks[key] : 0.07;
  },
  suitcase: (x, y, a, c) => {
    if (Math.abs(box(x, y, c, 0.27, 0.3, 0.2, 0.05)) < 0.025 && y < 0.3) return 4;
    if (box(x, y, c, 0.58, 0.86, 0.56, 0.06) > 0) return 0.06;
    return Math.abs(Math.abs(x - c) - 0.27) < 0.035 ? 4 : y > 0.56 && y < 0.585 ? 0.4 : 2.7 - fbm(x * 4, y * 4) * 0.8;
  },
  contract: (x, y, a, c) => {
    if (box(x, y, c + 0.05, 0.54, 0.62, 0.8, 0.02) < 0 && box(x, y, c, 0.5, 0.62, 0.8, 0.02) >= 0) return 3.6;
    if (box(x, y, c, 0.5, 0.62, 0.8, 0.02) >= 0) return 0.7;
    const row = Math.floor((y - 0.17) / 0.05), left = x - c + 0.23;
    const seal = circle(x, y, c + 0.15, 0.74, 0.085);
    if (seal < 0) return seal > -0.028 ? 3 : circle(x, y, c + 0.15, 0.74, 0.03) < 0 ? 3 : 1;
    const t = (x - c + 0.23) / 0.26, sign = 0.74 + Math.sin(t * 17) * 0.05 * (1 - t * 0.6) - t * 0.02;
    if (t > 0 && t < 1 && Math.abs(y - sign) < 0.024) return 4;
    if (t > 0 && t < 1.02 && y > 0.8 && y < 0.82) return 1.6;
    return row >= 0 && row < 9 && row % 2 === 0 && left > 0 && left < (row === 0 ? 0.22 : 0.34 + hash(row, 6) * 0.12) ? (row === 0 ? 3 : 1.7) : 0;
  },
  receipt: (x, y, a, c) => {
    const edge = 0.86 + ((x * 11) % 1 < 0.5 ? (x * 11) % 1 : 1 - ((x * 11) % 1)) * 0.09;
    if (Math.abs(x - c) > 0.25 || y < 0.1 || y > edge) return 0.8;
    const row = Math.floor((y - 0.2) / 0.05), left = x - c + 0.18;
    if (row < 0 || row > 11 || row % 2) return 0;
    return row === 10 ? (left > 0 && left < 0.36 && (left < 0.12 || left > 0.22) ? 3.4 : 0) : left > 0 && (left < 0.08 + hash(row, 1) * 0.12 || (left > 0.28 && left < 0.36)) ? 2 : 0;
  },
  table: (x, y, a, c) => {
    for (const [dx, dy, r] of [[-0.52, 0.3, 0.1], [0, 0.22, 0.1], [0.52, 0.3, 0.1]]) if (circle(x, y, c + dx, dy, r) < 0) return 2 + dx * 1.6 + 0.5;
    if (((x - c) / 0.62) ** 2 + ((y - 0.62) / 0.2) ** 2 < 1) return 3.4 - fbm(x * 5, y * 9) * 0.7;
    return y > 0.68 && Math.abs(Math.abs(x - c) - 0.3) < 0.03 ? 4 : 0.06;
  },
  shots: (x, y, a, c) => {
    for (let i = 5; i >= 0; i--) {
      const cx = c - 0.5 + i * 0.2;
      if (box(x, y, cx, 0.5 + Math.sin(i * 1.7) * 0.06, 0.3, 0.6, 0.05) < 0) return box(x, y, cx, 0.5 + Math.sin(i * 1.7) * 0.06, 0.265, 0.565, 0.04) < 0 ? 0.9 + (i % 4) * 0.85 : 0;
    }
    return 0.4;
  },
  sunrise: (x, y, a, c) => {
    if (y > 0.68) return Math.floor(y * 30) % 2 && Math.abs(x - c) < 0.12 + (y - 0.68) ? 1.2 : 3.4;
    const r = Math.hypot(x - c, y - 0.68);
    return r < 0.3 ? 3 : clamp(2.6 - r * 2.7 + (Math.sin(Math.atan2(y - 0.68, x - c) * 16) > 0 ? 0.55 : 0), 0.05, 2.4);
  },
  // Photos in the mess
  boat: (x, y, a, c) => {
    if (circle(x, y, c + 0.1, 0.44, 0.15) < 0 && y < 0.56) return 0.1;
    if (poly(x, y, [[c - 0.02, 0.22], [c - 0.02, 0.58], [c - 0.27, 0.58]])) return 4;
    if (poly(x, y, [[c + 0.02, 0.3], [c + 0.02, 0.58], [c + 0.17, 0.58]])) return 3.4;
    if (poly(x, y, [[c - 0.3, 0.62], [c + 0.26, 0.62], [c + 0.16, 0.73], [c - 0.2, 0.73]])) return 4;
    if (y < 0.56) return mix(2.9, 0.7, y * 1.7);
    return Math.floor(y * 24) % 2 && Math.abs(x - c - 0.1) < 0.2 + noise(y * 20, 1) * 0.2 ? 0.6 : 2.2;
  },
  beach: (x, y) => (y < 0.36 ? 0.5 : y < 0.6 + Math.sin(x * 7) * 0.03 ? 2.6 - (y - 0.36) * 3 : y < 0.64 + Math.sin(x * 7) * 0.03 ? 0 : 1.1 + noise(x * 30, y * 30) * 0.4),
  city: (x, y) => {
    const i = Math.floor(x * 8), u = (x * 8) % 1, h = 0.28 + hash(i, 5) * 0.4;
    if (y > h) return u > 0.2 && u < 0.8 && Math.floor(y * 26) % 3 === 0 && hash(Math.floor(x * 24), Math.floor(y * 26), 2) > 0.45 ? 0 : 3 + (i % 2);
    return mix(0.2, 2.4, y * 1.6);
  },
  tree: (x, y, a, c) => (circle(x, y, c, 0.38, 0.25) + fbm(x * 9, y * 9) * 0.09 < 0.04 ? 2.4 + fbm(x * 9, y * 9) * 1.7 : Math.abs(x - c) < 0.03 && y > 0.5 && y < 0.8 ? 4 : y > 0.78 ? 1.7 : 0.3),
  cake: (x, y, a, c) => {
    for (const d of [-0.15, 0, 0.15]) { if (circle(x, y, c + d, 0.25, 0.03) < 0) return 3; if (Math.abs(x - c - d) < 0.014 && y > 0.28 && y < 0.42) return 4; }
    if (box(x, y, c, 0.58, 0.54, 0.32, 0.04) < 0) return y < 0.5 + Math.abs(Math.sin(x * 18)) * 0.05 ? 0 : y > 0.6 && y < 0.64 ? 3.6 : 2.4;
    return y > 0.76 && y < 0.8 ? 4 : 1;
  },
  dog: (x, y, a, c) => {
    if (circle(x, y, c - 0.09, 0.4, 0.024) < 0 || circle(x, y, c + 0.09, 0.4, 0.024) < 0 || circle(x, y, c, 0.51, 0.04) < 0) return 4;
    if (box(x, y, c - 0.22, 0.42, 0.13, 0.3, 0.06) < 0 || box(x, y, c + 0.22, 0.42, 0.13, 0.3, 0.06) < 0) return 3.4;
    return circle(x, y, c, 0.42, 0.21) < 0 || box(x, y, c, 0.9, 0.42, 0.42, 0.12) < 0 ? 1.8 : 0.4;
  },
};

export type ArtName = string;
export const artNames = Object.keys(arts);

const bayer = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22, 3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21];

/** One digit per pixel, row by row. Tones in between are mixed with a checker pattern. */
export function pixels(name: ArtName, cols: number, rows: number, variant = 0): string {
  const draw = arts[name];
  if (!draw) throw new Error(`No picture called ${name}`);
  let out = '';
  const a = cols / rows;
  for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
    const v = draw((i + 0.5) / rows, (j + 0.5) / rows, a, a / 2, variant);
    out += clamp(Math.floor(v + (bayer[(j % 8) * 8 + (i % 8)] + 0.5) / 64), 0, 4);
  }
  return out;
}

/** The same picture as an image file, for places without a page around it. */
export function pixelSvg(name: ArtName, cols: number, rows: number, tones: string[], size = 10): string {
  const p = pixels(name, cols, rows);
  let body = '';
  for (let j = 0; j < rows; j++) for (let i = 0; i < cols;) {
    let n = 1; const t = p[j * cols + i];
    while (i + n < cols && p[j * cols + i + n] === t) n++;
    if (t !== '0') body += `<path d="M${i} ${j}h${n}v1h-${n}z" fill="${tones[+t]}"/>`;
    i += n;
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${cols * size}" height="${rows * size}" viewBox="0 0 ${cols} ${rows}" shape-rendering="crispEdges"><rect width="${cols}" height="${rows}" fill="${tones[0]}"/>${body}</svg>`;
}
