// Draws the landscapes used across the site, so no photo needs a license.
// Run `npm run scenes` after changing one. The results are committed.
import sharp from 'sharp';
import { mkdir } from 'node:fs/promises';

// Drawn with a margin, then cropped, so blurs don't fade at the edges.
const W = 900, H = 1125, PAD = 160, OUT = new URL('../src/assets/scenes/', import.meta.url).pathname;

const random = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

/** A ridge line by midpoint displacement. `rough` near 1 is jagged, near 0 is smooth. */
function ridge(seed, y, height, rough, shift = 0) {
  const r = random(seed);
  let points = [r() - 0.5, r() - 0.5, r() - 0.5, r() - 0.5];
  for (let scale = 0.5; points.length < 400; scale *= rough) {
    points = points.flatMap((p, i) => i === points.length - 1 ? [p] : [p, (p + points[i + 1]) / 2 + (r() - 0.5) * scale]);
  }
  const step = (W * 1.3) / (points.length - 1);
  return points.map((p, i) => [i * step - W * 0.15 + shift, y - p * height]);
}
const line = (points) => points.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L');
const area = (points, fill, bottom = H) => `<path d="M${line(points)}L${W * 1.2} ${bottom}L${-W * 0.2} ${bottom}Z" fill="${fill}"/>`;
const gradient = (id, stops, attrs = 'x1="0" y1="0" x2="0" y2="1"') =>
  `<linearGradient id="${id}" ${attrs}>${stops.map(([at, c, o = 1]) => `<stop offset="${at}" stop-color="${c}" stop-opacity="${o}"/>`).join('')}</linearGradient>`;
const mix = (a, b, t) => '#' + [1, 3, 5].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - t) + parseInt(b.slice(i, i + 2), 16) * t).toString(16).padStart(2, '0')).join('');
const blur = (id, n) => `<filter id="${id}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="${n}"/></filter>`;

const sky = (stops) => `<defs>${gradient('sky', stops)}${blur('soft', 40)}${blur('mist', 24)}</defs><rect width="${W}" height="${H}" fill="url(#sky)"/>`;
const sun = (x, y, r, color, glow) => `<circle cx="${x}" cy="${y}" r="${r * 3.4}" fill="${glow}" opacity=".55" filter="url(#soft)"/><circle cx="${x}" cy="${y}" r="${r}" fill="${color}"/>`;

/** Ranges from far to near, each a little darker, with mist lying between them. */
function ranges(seed, { from, to, top, bottom, count, height, rough, mist, shift = 0 }) {
  let out = '';
  for (let i = 0; i < count; i++) {
    const t = i / (count - 1), y = top + (bottom - top) * t, color = mix(from, to, t);
    const id = `r${seed}${i}`;
    out += `<defs>${gradient(id, [[0, color], [1, mix(color, mist, 0.55 * (1 - t))]])}</defs>`;
    out += area(ridge(seed + i * 17, y, height * (1 - t * 0.35), rough, shift * (0.4 + t)), `url(#${id})`);
  }
  return out;
}

/** A big peak with snow lit from one side. */
function peak(seed, cx, topY, baseY, half, rock, shade, snow, snowShade) {
  const r = random(seed), side = (dir) => {
    const pts = [];
    for (let i = 0; i <= 26; i++) {
      const t = i / 26;
      pts.push([cx + dir * half * t ** 1.08 + (i ? (r() - 0.5) * 26 : 0), topY + (baseY - topY) * t ** 0.92 + (i ? (r() - 0.5) * 34 : 0)]);
    }
    return pts;
  };
  const left = side(-1), right = side(1), spine = [];
  for (let i = 0; i <= 14; i++) spine.push([cx + (r() - 0.42) * 90 * (i / 14) + 40 * (i / 14), topY + (baseY - topY) * (i / 14)]);
  const face = (edge, fill) => `<path d="M${line(edge)}L${line([...spine].reverse())}Z" fill="${fill}"/>`;
  const cap = (edge, fill, depth) => {
    const e = edge.slice(0, depth), s = spine.slice(0, Math.round(depth * 0.62)), a = e.at(-1), b = s.at(-1), teeth = [];
    for (let i = 1; i < 9; i++) { const t = i / 9; teeth.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + (i % 2 ? -1 : 1) * (18 + r() * 46)]); }
    return `<path d="M${line(e)}L${line(teeth)}L${line([...s].reverse())}Z" fill="${fill}"/>`;
  };
  return face(left, rock) + face(right, shade) + cap(left, snow, 15) + cap(right, snowShade, 13);
}

const trees = (seed, y, size, color, count) => {
  const r = random(seed); let out = '';
  for (let i = 0; i < count; i++) {
    const x = (i + r()) * (W / count), h = size * (0.6 + r() * 0.8), w = h * 0.3, b = y + r() * size * 0.25;
    let d = `M${x} ${b - h}`;
    for (let k = 1; k <= 5; k++) d += `L${x + (w * k) / 5} ${b - h + (h * k) / 5}L${x + (w * k) / 9} ${b - h + (h * k) / 5 - 2}`;
    for (let k = 5; k >= 1; k--) d += `L${x - (w * k) / 9} ${b - h + (h * k) / 5 - 2}L${x - (w * k) / 5} ${b - h + (h * k) / 5}`;
    out += `<path d="${d}Z" fill="${color}"/>`;
  }
  return out + `<rect y="${y - 4}" width="${W}" height="${H}" fill="${color}"/>`;
};
const ripples = (seed, top, color, n = 70) => {
  const r = random(seed); let out = '';
  for (let i = 0; i < n; i++) { const t = r() ** 1.4, w = 30 + t * 190; out += `<rect x="${r() * W - w / 2}" y="${top + t * (H - top)}" width="${w}" height="${1.5 + t * 4}" rx="3" fill="${color}" opacity="${0.1 + r() * 0.3}"/>`; }
  return out;
};
const haze = (y, h, color, o) =>
  `<defs>${gradient(`h${y | 0}`, [[0, color, 0], [0.5, color, o], [1, color, 0]])}</defs><rect y="${y - h * 1.6}" width="${W}" height="${h * 3.2}" fill="url(#h${y | 0})"/>`;

const alpine = (shift = 0, sunX = 690) => sky([[0, '#4f8fcb'], [0.45, '#a9d0ea'], [0.7, '#e9f2f4']]) + sun(sunX, 190, 34, '#fffdf2', '#ffffff')
  + ranges(40, { from: '#9dbfd6', to: '#7fa8c4', top: 560, bottom: 640, count: 2, height: 260, rough: 0.55, mist: '#e4eff4', shift })
  + peak(12, 400 + shift, 250, 900, 560, '#5f83a3', '#38597a', '#ffffff', '#c3d7ea')
  + haze(850, 90, '#e4eff4', 0.75) + ranges(77, { from: '#4c7a6b', to: '#1f4a3f', top: 900, bottom: 1010, count: 3, height: 150, rough: 0.5, mist: '#b9d3cf', shift: shift * 1.6 })
  + trees(5, 1080, 120, '#12342d', 26);

const scenes = {
  alpine: alpine(), 'alpine-2': alpine(-34, 676), 'alpine-3': alpine(46, 704),
  dawn: sky([[0, '#5b5f97'], [0.35, '#c98aa6'], [0.6, '#f7c59f'], [0.8, '#fbe3c4']]) + sun(300, 520, 46, '#fff4dc', '#ffe0a8')
    + ranges(201, { from: '#c793a6', to: '#3b2f55', top: 560, bottom: 980, count: 6, height: 250, rough: 0.55, mist: '#f3c9b0' }),
  lake: sky([[0, '#33416e'], [0.3, '#a86a86'], [0.5, '#f39c6b'], [0.58, '#ffd08a']]) + sun(560, 560, 44, '#fff1c9', '#ffc46b')
    + ranges(310, { from: '#8d5f7d', to: '#4a3358', top: 590, bottom: 640, count: 3, height: 150, rough: 0.52, mist: '#e79a78' })
    + `<defs>${gradient('water', [[0, '#f0a06f'], [0.25, '#a4627f'], [1, '#262a4f']])}</defs><rect y="690" width="${W}" height="${H}" fill="url(#water)"/><rect x="520" y="690" width="80" height="300" fill="#ffe6ad" opacity=".5" filter="url(#mist)"/>`
    + ripples(8, 696, '#ffd9a3') + trees(19, 1110, 90, '#17162e', 18),
  dunes: sky([[0, '#e7a977'], [0.4, '#f6cf9c'], [0.6, '#fbe6c5']]) + sun(650, 260, 52, '#fff8e6', '#fff0c4')
    + [[600, '#e9b277', '#d18f56', 1], [720, '#dd9a5c', '#b9713e', 2], [850, '#c9793f', '#94502b', 3]].map(([y, light, dark, s]) => {
      const x = [180, 620, 330][s - 1], t = y - 130;
      return `<path d="M-60 ${y + 60}C${x - 260} ${y + 30} ${x - 120} ${t + 20} ${x} ${t}C${x + 170} ${t + 60} ${x + 330} ${y + 60} ${W + 60} ${y + 20}V${H}H-60Z" fill="${light}"/><path d="M${x} ${t}C${x + 170} ${t + 60} ${x + 330} ${y + 60} ${W + 60} ${y + 20}V${H}H${x - 40}C${x + 120} ${y + 190} ${x - 70} ${y + 40} ${x} ${t}Z" fill="${dark}" opacity=".75"/>`;
    }).join(''),
  aurora: sky([[0, '#050b1f'], [0.5, '#0d2b45'], [0.8, '#17495a']])
    + (() => { const r = random(3); let s = ''; for (let i = 0; i < 170; i++) s += `<circle cx="${r() * W}" cy="${r() * 700}" r="${0.6 + r() * 1.7}" fill="#fff" opacity="${0.25 + r() * 0.7}"/>`; return s; })()
    + `<defs>${blur('glow', 30)}${gradient('au', [[0, '#7affc6', 0], [0.6, '#4df0b0', 0.85], [1, '#2ad0a0', 0]])}${gradient('ap', [[0, '#a58bff', 0], [0.7, '#8f7bff', 0.7], [1, '#5fe0c0', 0]])}</defs><g filter="url(#glow)" transform="translate(-270 0) scale(1.6 1)"><path d="M-50 180C200 60 300 330 520 210S820 90 960 190V560C800 430 700 600 520 540S180 420 -50 580Z" fill="url(#au)"/><path d="M-50 60C220 -20 420 180 640 70S880 20 960 60V330C760 260 640 380 430 320S120 260 -50 360Z" fill="url(#ap)"/></g>`
    + ranges(402, { from: '#1b4a5c', to: '#040a16', top: 740, bottom: 930, count: 4, height: 230, rough: 0.56, mist: '#1f5a68' }) + trees(30, 1070, 170, '#02060e', 22),
  forest: sky([[0, '#b9cfc9'], [0.6, '#e6ede6']])
    + [['#a9c2b8', 560, 170, 34], ['#83a598', 690, 200, 28], ['#557f71', 830, 240, 22], ['#2c5449', 970, 280, 17], ['#12302a', 1110, 330, 12]].map(([c, y, s, n], i) => trees(60 + i, y, s, c, n) + (i < 4 ? haze(y + 70, 60, '#e3ece6', 0.6 - i * 0.1) : '')).join(''),
  city: sky([[0, '#1b1f4b'], [0.45, '#6a4c93'], [0.7, '#e0719c'], [0.85, '#ffb38a']])
    + [['#7a4a86', 0, 640, 260, 14], ['#43306b', 1, 760, 330, 11], ['#171636', 2, 900, 420, 9]].map(([c, s, y, h, n]) => {
      const r = random(90 + s); let out = '';
      for (let i = 0; i < n; i++) {
        const w = W / n, bh = h * (0.35 + r() * 0.65), x = i * w, top = y - bh + 200, bw = w * (0.86 + r() * 0.2);
        out += `<rect x="${x}" y="${top}" width="${bw}" height="${H}" fill="${c}"/>`;
        if (s) for (let gy = top + 18; gy < H; gy += 26) for (let gx = x + 10; gx < x + bw - 14; gx += 20) if (r() > 0.62) out += `<rect x="${gx}" y="${gy}" width="9" height="13" rx="1.5" fill="#ffd79a" opacity="${0.35 + r() * 0.6}"/>`;
      }
      return out;
    }).join(''),
  coast: sky([[0, '#74b9d8'], [0.42, '#d6eef2']]) + `<defs>${gradient('sea', [[0, '#5fb3c4'], [0.4, '#2f8ba6'], [1, '#0f5273']])}</defs><rect y="470" width="${W}" height="${H}" fill="url(#sea)"/>` + ripples(21, 480, '#ffffff', 90)
    + `<path d="M${line(ridge(510, 520, 200, 0.5).filter(([x]) => x > 470).map(([x, y]) => [x, y - (x - 470) * 0.35]))}L${W} ${H}L640 ${H}C600 960 690 860 620 780S560 640 470 600Z" fill="#7d8f63"/><path d="M470 600C560 640 600 700 620 780S600 960 640 ${H}H${W}V760C780 720 640 640 470 560Z" fill="#c9b18a"/><path d="M455 606C545 648 588 706 606 784S584 960 622 ${H}" fill="none" stroke="#fff" stroke-width="16" opacity=".8" stroke-linecap="round"/>`,
};

await mkdir(OUT, { recursive: true });
const grain = await sharp({ create: { width: W, height: H, channels: 3, background: '#808080', noise: { type: 'gaussian', mean: 128, sigma: 9 } } }).png().toBuffer();
await Promise.all(Object.entries(scenes).map(async ([name, body]) => {
  const svg = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${W + 2 * PAD}" height="${H + 2 * PAD}" viewBox="${-PAD} ${-PAD} ${W + 2 * PAD} ${H + 2 * PAD}">${body}</svg>`);
  const picture = await sharp(svg).extract({ left: PAD, top: PAD, width: W, height: H }).png().toBuffer();
  await sharp(picture).composite([{ input: grain, blend: 'soft-light' }]).removeAlpha().webp({ quality: 82 }).toFile(`${OUT}${name}.webp`);
}));
console.log(`Drew ${Object.keys(scenes).length} scenes`);
