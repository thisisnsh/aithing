/**
 * The living picture on the home page. Photos, mail and plans drift in and become part of it, its
 * light turns toward the cursor, and it changes from a mind to a heart to a phone and back.
 */
import { bayer } from './bayer';

const table = Float32Array.from({ length: 4096 }, (_, i) => { const n = Math.sin(i * 127.1 + 11.7) * 43758.5453; return n - Math.floor(n); });
const at = (x: number, y: number) => table[((y & 63) << 6) | (x & 63)];
const noise = (x: number, y: number) => {
  const i = Math.floor(x), j = Math.floor(y), u = x - i, v = y - j, a = u * u * (3 - 2 * u), b = v * v * (3 - 2 * v);
  const top = at(i, j) + (at(i + 1, j) - at(i, j)) * a, low = at(i, j + 1) + (at(i + 1, j + 1) - at(i, j + 1)) * a;
  return top + (low - top) * b;
};
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const ease = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2);

/** Distance to the edge of each shape, negative inside. One unit is roughly its radius. */
const orb = (u: number, v: number) => Math.hypot(u, v) - 0.94;
const heart = (u: number, v: number) => {
  const k = 1.72, x = Math.abs(u) / k, y = -v / k + 0.54;
  if (x + y > 1) return (Math.hypot(x - 0.25, y - 0.75) - Math.SQRT2 / 4) * k;
  const m = 0.5 * Math.max(x + y, 0);
  return Math.min(Math.hypot(x, y - 1), Math.hypot(x - m, y - m)) * Math.sign(x - y) * k;
};
const phone = (u: number, v: number) => {
  const x = Math.abs(u) - 0.53 + 0.17, y = Math.abs(v) - 1.02 + 0.17;
  return Math.hypot(Math.max(x, 0), Math.max(y, 0)) + Math.min(Math.max(x, y), 0) - 0.17;
};
const shapes = [orb, heart, phone];
/** How long each shape stays, and how long it takes to become the next one. */
const stay = [9, 4.6, 4.6], turn = 1.7, round = stay.reduce((a, b) => a + b + turn, 0);

/** What a phone is full of. Each digit is a tone, and a dot is nothing. */
const icons = [
  ['4444444444444', '4000000000004', '4000000033004', '4000000033004', '4000300000004', '4003330000004', '4033333003004', '4333333333334', '4333333333334', '4444444444444'],
  ['4444444444444', '4422222222244', '4242222222424', '4224222224224', '4222422242224', '4222244422224', '4222222222224', '4222222222224', '4444444444444'],
  ['..4.....4..', '44444444444', '44444444444', '40000000004', '40303030304', '40000000004', '40303030304', '40000000004', '40303030304', '40000000004', '44444444444'],
  ['...333...', '..33333..', '..33333..', '..33333..', '...333...', '.........', '..44444..', '.4444444.', '444444444', '444444444'],
  ['444444444', '400000004', '403333004', '400000004', '402222204', '400000004', '402222204', '400000004', '402222004', '400000004', '444444444'],
  ['.33333333333.', '3333333333333', '3330330330333', '3333333333333', '.33333333333.', '...333.......', '...33........', '...3.........'],
];

export function start(canvas: HTMLCanvasElement) {
  const c = canvas.getContext('2d')!, calm = matchMedia('(prefers-reduced-motion: reduce)');
  let cols = 0, rows = 0, size = 11, image: ImageData, tones = new Uint8Array(0), heat = new Float32Array(0), colors: number[][] = [];
  let px = -99, py = -99, near = false, hx = -0.2, hy = -0.25, pulse = 0, last = 0, seen = true;
  const rings: { x: number; y: number; t: number }[] = [], flights = Array.from({ length: 10 }, (_, k) => ({ k, ox: 0, oy: 0, was: 0 }));

  const readColors = () => {
    const probe = document.createElement('i'), one = document.createElement('canvas').getContext('2d', { willReadFrequently: true })!;
    probe.hidden = true;
    document.body.append(probe);
    colors = [0, 1, 2, 3, 4].map((i) => { probe.style.color = `var(--p${i})`; one.fillStyle = getComputedStyle(probe).color; one.fillRect(0, 0, 1, 1); return [...one.getImageData(0, 0, 1, 1).data]; });
    probe.remove();
  };
  const fit = () => {
    const box = canvas.parentElement!, w = box.clientWidth, h = box.clientHeight;
    size = w < 700 ? 6 : 8;
    cols = Math.ceil(w / size); rows = Math.ceil(h / size);
    canvas.width = cols; canvas.height = rows;
    canvas.style.width = `${cols * size}px`; canvas.style.height = `${rows * size}px`;
    image = c.createImageData(cols, rows); tones = new Uint8Array(cols * rows); heat = new Float32Array(cols * rows);
  };

  function draw(now: number) {
    const t = now / 1000, cx = cols / 2, cy = rows * 0.42, R = Math.min(cols * 0.35, rows * 0.37);
    // Which shape, and how far along the way to the next one.
    let clock = calm.matches ? 0 : t % round, from = 0;
    while (clock > stay[from] + turn) { clock -= stay[from] + turn; from++; }
    const to = (from + 1) % 3, raw = clamp((clock - stay[from]) / turn), e = ease(raw), loose = Math.sin(raw * Math.PI);
    const a = shapes[from], b = shapes[to], glass = (from === 2 ? 1 - e : 0) + (to === 2 ? e : 0);
    // The light leans toward the cursor, and wanders when there is none.
    const dx = near ? (px - cx) / R : Math.cos(t * 0.5) * 0.42, dy = near ? (py - cy) / R : Math.sin(t * 0.73) * 0.34 - 0.1;
    const far = Math.hypot(dx, dy) || 1, pull = Math.min(far, 0.5) / far;
    hx += (dx * pull - hx) * 0.07; hy += (dy * pull - hy) * 0.07;
    pulse *= 0.95;
    const breath = 1 + Math.sin(t * 0.9) * 0.018 + pulse * 0.05;

    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const k = j * cols + i, u = (i + 0.5 - cx) / R / breath, v = (j + 0.5 - cy) / R / breath, edge = Math.hypot(u, v);
      let tone: number;
      if (edge > 2.6) tone = 0.09;
      else {
        let d = a(u, v);
        if (e > 0) d += (b(u, v) - d) * e;
        d += (noise(u * 2.2 + t * 0.35, v * 2.2 - t * 0.2) - 0.5) * (0.12 * (1 - glass) + loose * 0.3) + (at(i * 7, j * 13) - 0.5) * loose * 0.55;
        if (d < 0) {
          const flow = noise(u * 1.9 + t * 0.24, v * 1.9 - t * 0.17) * 0.65 + noise(u * 4.3 - t * 0.31, v * 4.3 + t * 0.22) * 0.35;
          const light = Math.exp(-((u - hx) ** 2 + (v - hy) ** 2) / 0.24);
          tone = 2.35 + (flow - 0.5) * 2.7 + clamp(1 + d * 2.4) * 1.05 + v * 0.55 - light * (2.9 + pulse);
          if (glass > 0.5 && (d > -0.085 || (Math.abs(u) < 0.17 && Math.abs(v + 0.8) < 0.055))) tone = 4;
          tone = clamp(tone, 0.02, 4) + 10;
        } else tone = 0.09 + 1.5 * Math.exp(-d * 3.4) + Math.max(0, Math.sin(d * 8.5 - t * 1.7)) * 0.42 * Math.exp(-d * 1.5) + pulse * Math.exp(-d * 2);
      }
      for (const r of rings) { const gap = Math.abs(Math.hypot(i - r.x, j - r.y) - r.t * 30); if (gap < 1.7) tone += (1.7 - gap) * 1.3 * Math.max(0, 1 - r.t / 1.3); }
      const inside = tone >= 9.9, value = inside ? tone - 10 : tone;
      const level = clamp(Math.floor(value + (bayer[(j & 7) * 8 + (i & 7)] + 0.5) / 64), 0, 4);
      // 9 is nothing at all, so the page shows through.
      tones[k] = level === 0 && !inside ? 9 : level;
    }

    // Things drift in from both sides, and dissolve into the shape.
    const many = calm.matches ? 6 : cols < 80 ? 5 : flights.length;
    for (const f of flights.slice(0, many)) {
      const art = icons[f.k % icons.length], w = art[0].length, h = art.length, time = 17 + (f.k % 3) * 2.4;
      const life = calm.matches ? 0.3 + f.k * 0.06 : (t / time + f.k * 0.381) % 1, trip = Math.floor(t / time + f.k * 0.381);
      const side = f.k % 2 ? 1 : -1, lane = at(f.k * 5 + trip, f.k * 11) * 0.76 + 0.06;
      const sx = cx + side * (cols / 2 + w), sy = rows * lane, p = life ** 1.15;
      let x = sx + (cx + side * R * 0.72 - sx) * p, y = sy + (cy - sy) * p * p + Math.sin(t * 0.8 + f.k * 2) * 1.4;
      const away = Math.hypot(x - px, y - py), push = near ? clamp(1 - away / 17) * 6 : 0;
      f.ox += (((x - px) / (away || 1)) * push - f.ox) * 0.12; f.oy += (((y - py) / (away || 1)) * push - f.oy) * 0.12;
      x += f.ox; y += f.oy;
      if (f.was > 0.9 && life < 0.1) pulse = Math.min(1, pulse + 0.7);
      f.was = life;
      const melt = clamp((life - 0.8) / 0.2);
      for (let m = 0; m < h; m++) for (let n = 0; n < w; n++) {
        const tone = art[m][n];
        if (tone === '.') continue;
        const q = clamp(melt * 1.8 - at(n * 3 + f.k, m * 5) * 0.8), g = q * q;
        if (q >= 1) continue;
        const i = Math.round(x - w / 2 + n + (cx - x) * g * 0.7), j = Math.round(y - h / 2 + m + (cy - y) * g * 0.7);
        if (i >= 0 && j >= 0 && i < cols && j < rows) tones[j * cols + i] = +tone;
      }
    }

    // Where the cursor has been, pixels lose their place for a moment.
    const beat = Math.floor(t * 11), data = image.data;
    for (let k = 0; k < tones.length; k++) {
      let tone = tones[k];
      if (heat[k] > 0.02) {
        const r = at(k * 3 + beat * 17, (k >> 5) + beat * 5);
        if (r < heat[k]) { const jump = Math.floor((at(k + beat * 7, k >> 6) - 0.5) * 11) + Math.floor((r / heat[k] - 0.5) * 9) * cols; tone = tones[(k + jump + tones.length) % tones.length]; if (tone === 9 && r < heat[k] * 0.3) tone = 2; }
        heat[k] *= 0.93;
      }
      if (tone === 9) { data[k * 4 + 3] = 0; continue; }
      const rgb = colors[tone];
      data[k * 4] = rgb[0]; data[k * 4 + 1] = rgb[1]; data[k * 4 + 2] = rgb[2]; data[k * 4 + 3] = 255;
    }
    c.putImageData(image, 0, 0);
  }

  const step = (now: number) => {
    if (!seen || calm.matches) return;
    if (now - last > 30) { for (const r of rings) r.t += Math.min(0.1, (now - last) / 1000); while (rings[0]?.t > 1.4) rings.shift(); last = now; draw(now); }
    requestAnimationFrame(step);
  };
  const place = (e: PointerEvent) => { const box = canvas.getBoundingClientRect(); px = (e.clientX - box.left) / size; py = (e.clientY - box.top) / size; };
  const stir = (reach: number, much: number) => {
    for (let j = Math.max(0, Math.floor(py - reach)); j < Math.min(rows, py + reach); j++) for (let i = Math.max(0, Math.floor(px - reach)); i < Math.min(cols, px + reach); i++) {
      const gone = Math.hypot(i - px, j - py) / reach;
      if (gone < 1) heat[j * cols + i] = Math.max(heat[j * cols + i], (1 - gone * gone) * much);
    }
  };
  addEventListener('pointermove', (e) => { if (!seen) return; place(e); near = e.pointerType === 'mouse' || near; if (!calm.matches) stir(6.5, 0.85); }, { passive: true });
  document.documentElement.addEventListener('pointerleave', () => { near = false; });
  canvas.parentElement!.addEventListener('pointerdown', (e) => { place(e); if (!calm.matches) { rings.push({ x: px, y: py, t: 0 }); stir(9, 1); } });
  const again = () => { if (calm.matches) draw(4000); };
  addEventListener('theme', () => { readColors(); again(); });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { readColors(); again(); });
  new ResizeObserver(() => { fit(); draw(calm.matches ? 4000 : performance.now()); }).observe(canvas.parentElement!);
  new IntersectionObserver(([e]) => { const was = seen; seen = e.isIntersecting; if (seen && !was) requestAnimationFrame(step); }).observe(canvas);
  readColors(); fit(); draw(calm.matches ? 4000 : performance.now());
  requestAnimationFrame(step);
}
