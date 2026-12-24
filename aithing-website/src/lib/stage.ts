/**
 * Moves the things on the stage. Every arrangement is a list of boxes in a small drawing space that is
 * scaled to fit: 780 by 412 on a wide screen, 360 by 400 on a phone. Boxes in one arrangement share
 * their edges and gaps, and fill the space above the row of pixels at the bottom.
 */
type Box = [id: string, x: number, y: number, w: number, h: number, scale: number, look?: string];
interface Layout { boxes: Box[]; then?: Box[]; rest?: 'shelf'; show?: string }

const wide = { w: 780, h: 412, full: 364, gap: 20, tray: 14 }, tall = { w: 360, h: 400, full: 360, gap: 12, tray: 8 };
/** The size of each kind of thing before it's scaled. The styles in Stage.astro say the same. */
const base: Record<string, [number, number]> = { photo: [84, 105], doc: [104, 126], shot: [78, 140], mail: [190, 58], event: [150, 50], person: [76, 94] };
const others = ['m1', 'm2', 'm3', 'm4', 'm6', 'm7', 'm8', 'm9'];

function layout(name: string, small: boolean): Layout {
  const { w: W, full: H, gap: G } = small ? tall : wide;
  /** Splits a length into equal parts with gaps, and gives the start and size of part i. */
  const part = (i: number, n: number, from = 0, length = W): [number, number] => { const size = (length - G * (n - 1)) / n; return [from + i * (size + G), size]; };
  const photo = (id: string, x: number, y: number, w: number, h: number, look = ''): Box => [id, x, y, w, h, Math.max(w / 84, h / 105), look];
  const rows = (ids: string[], x: number, w: number, y: number, h: number, scale: number, looks: string[] = []): Box[] => ids.map((id, i) => { const [top, size] = part(i, ids.length, y, h); return [id, x, top, w, size, scale, looks[i]]; });
  switch (name) {
    case 'lisbon': return small
      ? { boxes: [['pass', 0, 0, 130, H, 1.6], ['flight', 142, 0, 218, 82, 1.25], ['mHotel', 142, 94, 218, 82, 1.2], ['hotel', 142, 188, 218, 172, 2, 'plain']] }
      : { boxes: [['pass', 0, 0, 226, H, 2.6], ['flight', 246, 0, 534, 82, 1.7], ['mHotel', 246, 102, 534, 82, 1.7], ['hotel', 246, 204, 534, 160, 2.4, 'plain']] };
    case 'lease': return { rest: 'shelf', boxes: [small ? ['scan1', 62, 6, 236, 388, 2.27, 'read'] : ['scan1', 245, 0, 290, 412, 2.79, 'read']] };
    case 'boat': {
      const more = ['beach', 'city', 'tree', 'm1', 'cake', 'dog'];
      return small
        ? { boxes: [photo('boat', 74, 0, 212, 265, 'lead'), ...more.slice(0, 4).map((id, i): Box => { const [x, w] = part(i, 4); return photo(id, x, 279, w, 81, 'dim'); })] }
        : { boxes: [photo('boat', 0, 0, 291, H, 'lead'), ...more.map((id, i): Box => { const [x, w] = part(i % 3, 3, 311, 469), [y, h] = part(Math.floor(i / 3), 2, 0, H); return photo(id, x, y, w, h, 'dim'); })] };
    }
    case 'mountain': return small
      ? { boxes: [photo('m5', 62, 0, 236, H, 'lead'), ...others.map((id, i): Box => { const [y, h] = part(Math.floor(i / 2), 4, 0, H); return photo(id, i % 2 ? 310 : 0, y, 50, h, 'dim'); })] }
      : { boxes: [photo('m5', 244.5, 0, 291, H, 'lead'), ...others.map((id, i): Box => { const [x, w] = part(i % 2, 2, i < 4 ? 0 : 555.5, 224.5), [y, h] = part(Math.floor((i % 4) / 2), 2, 0, H); return photo(id, x, y, w, h, 'dim'); })] };
    case 'monday': {
      // One hour is 82 high (76 on a phone). A plan fills its hour, minus a small gap to the lines.
      const hour = small ? 76 : 82, left = small ? 46 : 66, [x1, w] = part(0, 2, left, W - left), [x2] = part(1, 2, left, W - left), k = small ? 1.02 : 1.6;
      const at = (id: string, x: number, h: number, look = '', long = w): Box => [id, x, 1 + h * hour + 5, long, hour - 10, k, look];
      return { show: 'hours', boxes: [at('dentist', x1, 1), at('review', x2, 1.5, 'clash')], then: [at('dentist', x1, 1, '', W - left), at('review', x1, 3, 'lead', W - left)] };
    }
    case 'scans': return { boxes: ['scan1', 'scan2', 'scan3', 'scan4'].map((id, i): Box => {
      const [x, w] = part(small ? i % 2 : i, small ? 2 : 4), [y, h] = small ? part(Math.floor(i / 2), 2, 0, H) : [36, 292];
      return [id, x, y, w, h, small ? 1.56 : 1.73, 'named'];
    }) };
    case 'reply': {
      const [x2, half] = part(1, 2);
      return small
        ? { boxes: [...rows(['mMia', 'mLand'], 0, W, 0, 180, 1.5, ['lead', 'lead']), ...rows(['mNews1', 'mSam'], 0, half, 192, 168, 0.86, ['dim', 'dim']), ...rows(['mNews2', 'mHotel'], x2, half, 192, 168, 0.86, ['dim', 'dim'])] }
        : { boxes: [['mMia', 0, 0, half, 132, 1.9, 'lead'], ['mLand', x2, 0, half, 132, 1.9, 'lead'], ...rows(['mNews1', 'mSam'], 0, half, 152, 212, 1.6, ['dim', 'dim']), ...rows(['mNews2', 'mHotel'], x2, half, 152, 212, 1.6, ['dim', 'dim'])] };
    }
    case 'sam': return small
      ? { boxes: [['sam', 129, 0, 102, 126, 1.34], ...rows(['dinner', 'bday', 'mSam'], 0, W, 138, 222, 1.35, ['lead', 'lead'])] }
      : { boxes: [['sam', 10, 44, 223, 276, 2.93], ...rows(['dinner', 'bday', 'mSam'], 266, W - 266, 0, H, 1.8, ['lead', 'lead'])] };
    case 'piles': {
      const [x1, w] = part(0, 3), [x2] = part(1, 3), [x3] = part(2, 3), top = small ? 34 : 48;
      const pair = (ids: string[], x: number, look = ''): Box[] => ids.map((id, i) => { const [px, pw] = part(i, 2, x, w), [py, ph] = part(i, 2, top, H - top); return small ? [id, x, py, w, ph, 1.24, look] : [id, px, top, pw, H - top, 1.46, look]; });
      return { show: 'piles', boxes: [...pair(['rec1', 'rec2'], x1), small ? ['pass', x2, top, w, H - top, 1.4] : ['pass', x2 + (w - 113) / 2, top, 113, H - top, 1.46], ...pair(['code1', 'code2'], x3, 'dim')] };
    }
    case 'receipts': return { boxes: ['rec1', 'rec2', 'scan2'].map((id, i): Box => { const [x, w] = part(i, 3); return [id, x, small ? 70 : 26, w, small ? 220 : 312, small ? (i < 2 ? 1.4 : 1.12) : 2.4, 'plain']; }) };
  }
  return { boxes: [] };
}

export function start(root: HTMLElement) {
  const field = root.querySelector<HTMLElement>('.field')!, tiles = [...field.querySelectorAll<HTMLElement>('.tile')];
  const buttons = [...root.querySelectorAll<HTMLButtonElement>('[data-case]')], texts = [...root.querySelectorAll<HTMLElement>('[data-text]')];
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  let current = '', timer = 0, intent = 0, seed = 0;
  /** The same mess for everyone at first. Every shuffle makes another one. */
  const shake = (i: number, n: number) => { const v = Math.sin(i * 91.7 + n * 47.3 + seed * 13.9) * 9871.13; return v - Math.floor(v) - 0.5; };

  interface Place { x: number; y: number; k: number; ky?: number; w?: number; h?: number; turn?: number; look: string; z: number }
  const place = (tile: HTMLElement, u: number, { x, y, k, ky = k, w, h, turn = 0, look, z }: Place) => {
    tile.style.width = w ? `${w}px` : '';
    tile.style.height = h ? `${h}px` : '';
    tile.style.setProperty('--k', String(w ? k * u : 1));
    tile.style.transform = `translate(${x * u}px, ${y * u}px) translate(-50%, -50%) rotate(${turn}deg) scale(${k * u}, ${ky * u})`;
    tile.style.zIndex = String(z);
    tile.dataset.look = look;
  };

  function draw(name: string, second = false) {
    const small = field.clientWidth < 560, v = small ? tall : wide, u = field.clientWidth / v.w;
    // From here on the height is set by hand. The ratio in the styles would hold on to the old width.
    field.style.aspectRatio = 'auto';
    field.style.height = `${v.h * u}px`;
    field.style.setProperty('--u', String(u));
    field.style.setProperty('--round', small ? '12' : '18');
    field.style.setProperty('--step', small ? '76' : '82');
    const plan = name ? layout(name, small) : { boxes: [] } as Layout;
    const boxes = new Map((second && plan.then ? plan.then : plan.boxes).map((s, i) => [s[0], { s, i }]));
    field.dataset.show = plan.show ?? '';
    const cols = small ? 6 : 8, lines = Math.ceil(tiles.length / cols), rest = tiles.length - boxes.size;
    const order = name ? tiles.map((_, i) => i) : tiles.map((_, i) => i).sort((a, b) => (seed ? shake(a, 9) - shake(b, 9) : a - b));
    let n = 0;
    tiles.forEach((tile, i) => {
      const hit = boxes.get(tile.dataset.id!), kind = Object.keys(base).find((c) => tile.classList.contains(c))!, [bw, bh] = base[kind];
      tile.style.transitionDelay = second || calm.matches ? '0ms' : `${hit ? 80 + hit.i * 40 : (i * 37) % 240}ms`;
      if (hit) { const [, x, y, w, h, k, look = ''] = hit.s; place(tile, u, { x: x + w / 2, y: y + h / 2, w: w / k, h: h / k, k, look: `on ${look}`, z: 50 + hit.i }); return; }
      const cell = v.w / cols, line = v.h / lines;
      if (!name) {
        // A mess, but one that stays inside its frame.
        const at = order.indexOf(i), k = small ? 0.62 : 1, turn = shake(i, 3) * 26, reach = (Math.abs(Math.cos(turn / 57.3)) * bw + Math.abs(Math.sin(turn / 57.3)) * bh) * k / 2, high = (Math.abs(Math.cos(turn / 57.3)) * bh + Math.abs(Math.sin(turn / 57.3)) * bw) * k / 2;
        const x = ((at % cols) + 0.5 + shake(i, 1) * 0.6) * cell, y = (Math.floor(at / cols) + 0.5 + shake(i, 2) * 0.5) * line;
        place(tile, u, { x: Math.min(v.w - reach, Math.max(reach, x)), y: Math.min(v.h - high, Math.max(high, y)), k, turn, look: 'mess', z: 1 + Math.floor((shake(i, 4) + 0.5) * 30) });
        return;
      }
      if (plan.rest === 'shelf') {
        // Everything else stands in neat rows behind the one that was found.
        const k = Math.min((cell - v.gap) / bw, (line - v.gap * 0.8) / bh);
        place(tile, u, { x: (n % cols + 0.5) * cell, y: (Math.floor(n / cols) + 0.5) * line, k, look: 'faint', z: 1 });
        n++;
        return;
      }
      // What isn't part of the answer turns into a pixel, in a row from edge to edge.
      place(tile, u, { x: v.tray / 2 + (n * (v.w - v.tray)) / (rest - 1), y: v.h - v.tray / 2, k: v.tray / bw, ky: v.tray / bh, look: `pixel tone${n % 3}`, z: 1 });
      n++;
    });
  }

  function show(name: string) {
    clearTimeout(timer);
    current = name;
    buttons.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.case === name)));
    texts.forEach((t) => { t.hidden = t.dataset.text !== name; });
    draw(name);
    if (name === 'monday') timer = window.setTimeout(() => draw(name, true), calm.matches ? 0 : 1500);
  }

  root.classList.add('ready');
  show('');
  let touched = false;
  const pick = (b: HTMLButtonElement) => { clearTimeout(intent); touched = true; if (b.dataset.case !== current) show(b.dataset.case!); };
  buttons.forEach((b) => {
    b.addEventListener('click', () => pick(b));
    // A mouse only has to rest on a question. The short wait keeps things still while it passes over others.
    b.addEventListener('pointerenter', (e) => { if (e.pointerType === 'mouse') { clearTimeout(intent); intent = window.setTimeout(() => pick(b), 110); } });
    b.addEventListener('pointerleave', () => clearTimeout(intent));
  });
  root.querySelector('[data-reset]')?.addEventListener('click', () => { touched = true; seed++; show(''); });
  let width = field.clientWidth;
  new ResizeObserver(() => { if (field.clientWidth !== width) { width = field.clientWidth; draw(current, current === 'monday'); } }).observe(field);
  // Shows how it works once, unless someone was faster.
  const seen = new IntersectionObserver(([e]) => { if (!e.isIntersecting) return; seen.disconnect(); setTimeout(() => { if (!touched) show(buttons[0].dataset.case!); }, calm.matches ? 0 : 1700); }, { threshold: 0.35 });
  seen.observe(field);
}
