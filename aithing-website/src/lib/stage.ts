/** Moves the things on the stage. Positions are in a small drawing space that is scaled to fit. */
type Spot = [id: string, x: number, y: number, scale: number, turn?: number, look?: string];
interface Layout { spots: Spot[]; then?: Spot[]; rest?: 'dim'; show?: string }

const wide = { w: 780, h: 412, item: 1, tray: 14 }, tall = { w: 360, h: 400, item: 0.62, tray: 9 };
const others = ['m1', 'm2', 'm3', 'm4', 'm6', 'm7', 'm8', 'm9'];

function layout(name: string, small: boolean): Layout {
  const fan = (x: number, y: number, step: number, scale: number): Spot[] => others.map((id, i) => {
    const side = i % 2 ? 1 : -1, n = Math.floor(i / 2) + 1;
    return [id, x + side * (step * 0.85 + n * step * 0.62), y + n * n * 2.5, scale - n * 0.06 * scale, side * n * 5, `back back${n}`];
  });
  switch (name) {
    case 'lisbon': return small
      ? { spots: [['pass', 74, 128, 1.62], ['flight', 246, 48, 1.3], ['mHotel', 246, 128, 1.08], ['hotel', 246, 252, 1.4]] }
      : { spots: [['pass', 130, 205, 2.4], ['flight', 384, 92, 1.75], ['mHotel', 384, 240, 1.32], ['hotel', 658, 202, 2.3]] };
    case 'lease': return { rest: 'dim', spots: [small ? ['scan1', 180, 180, 2.5, 0, 'read'] : ['scan1', 390, 202, 3, 0, 'read']] };
    case 'boat': return small
      ? { spots: [['boat', 180, 118, 2, 0, 'lead'], ['beach', 48, 302, 0.92], ['city', 136, 302, 0.92, 0, 'dim1'], ['tree', 224, 302, 0.92, 0, 'dim2'], ['m1', 312, 302, 0.92, 0, 'dim3']] }
      : { spots: [['boat', 170, 202, 3.1, 0, 'lead'], ['beach', 400, 132, 1.35], ['city', 530, 132, 1.35, 0, 'dim1'], ['tree', 660, 132, 1.35, 0, 'dim1'], ['m1', 400, 292, 1.35, 0, 'dim2'], ['cake', 530, 292, 1.35, 0, 'dim3'], ['dog', 660, 292, 1.35, 0, 'dim3']] };
    case 'mountain': return small
      ? { spots: [...fan(180, 178, 38, 1.3), ['m5', 180, 172, 2, 0, 'lead']] }
      : { spots: [...fan(390, 208, 98, 2.1), ['m5', 390, 200, 3, 0, 'lead']] };
    case 'monday': return small
      ? { show: 'hours', spots: [['dentist', 126, 127, 1.04], ['review', 280, 160, 1.04, 0, 'clash']], then: [['dentist', 126, 127, 1.04], ['review', 126, 258, 1.04, 0, 'lead']] }
      : { show: 'hours', spots: [['dentist', 236, 140, 1.42], ['review', 466, 176, 1.42, 0, 'clash']], then: [['dentist', 236, 140, 1.42], ['review', 236, 284, 1.42, 0, 'lead']] };
    case 'scans': return small
      ? { spots: [['scan1', 96, 92, 1.36, 0, 'named'], ['scan2', 264, 92, 1.36, 0, 'named'], ['scan3', 96, 264, 1.36, 0, 'named'], ['scan4', 264, 264, 1.36, 0, 'named']] }
      : { spots: [['scan1', 110, 200, 1.75, 0, 'named'], ['scan2', 297, 200, 1.75, 0, 'named'], ['scan3', 484, 200, 1.75, 0, 'named'], ['scan4', 671, 200, 1.75, 0, 'named']] };
    case 'reply': return small
      ? { spots: [['mMia', 180, 66, 1.7, 0, 'lead'], ['mLand', 180, 182, 1.7, 0, 'lead'], ['mNews1', 96, 272, 0.84, 0, 'dim2'], ['mNews2', 264, 272, 0.84, 0, 'dim2'], ['mSam', 96, 322, 0.84, 0, 'dim2'], ['mHotel', 264, 322, 0.84, 0, 'dim2']] }
      : { spots: [['mMia', 206, 130, 1.9, 0, 'lead'], ['mLand', 574, 130, 1.9, 0, 'lead'], ['mNews1', 206, 256, 1.3, 0, 'dim2'], ['mNews2', 574, 256, 1.3, 0, 'dim2'], ['mSam', 206, 342, 1.3, 0, 'dim3'], ['mHotel', 574, 342, 1.3, 0, 'dim3']] };
    case 'sam': return small
      ? { spots: [['sam', 180, 74, 1.5], ['dinner', 98, 204, 1.08, 0, 'lead'], ['bday', 262, 204, 1.08, 0, 'lead'], ['mSam', 180, 288, 1.5]] }
      : { spots: [['sam', 170, 196, 2.8], ['dinner', 506, 82, 1.9, 0, 'lead'], ['bday', 506, 200, 1.9, 0, 'lead'], ['mSam', 526, 322, 1.7]] };
    case 'piles': return small
      ? { show: 'piles', spots: [['rec1', 66, 190, 1.05, -3], ['rec2', 84, 226, 1.05, 4], ['pass', 180, 206, 1.1], ['code1', 280, 190, 1.05, -4, 'dim1'], ['code2', 298, 226, 1.05, 5, 'dim1']] }
      : { show: 'piles', spots: [['rec1', 120, 212, 1.8, -3], ['rec2', 176, 236, 1.8, 4], ['pass', 390, 224, 1.8], ['code1', 610, 212, 1.8, -4, 'dim1'], ['code2', 664, 236, 1.8, 5, 'dim1']] };
    case 'receipts': return small
      ? { spots: [['rec1', 66, 170, 1.45], ['rec2', 180, 170, 1.45], ['scan2', 294, 170, 1.12]] }
      : { spots: [['rec1', 160, 202, 2.4], ['rec2', 380, 202, 2.4], ['scan2', 624, 202, 2.4]] };
  }
  return { spots: [] };
}

/** The same mess every time: a loose grid, shaken. */
const shake = (i: number, s: number) => { const n = Math.sin(i * 91.7 + s * 47.3) * 9871.13; return n - Math.floor(n) - 0.5; };

export function start(root: HTMLElement) {
  const field = root.querySelector<HTMLElement>('.field')!, tiles = [...field.querySelectorAll<HTMLElement>('.tile')];
  const buttons = [...root.querySelectorAll<HTMLButtonElement>('[data-case]')], texts = [...root.querySelectorAll<HTMLElement>('[data-text]')];
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const typed = root.querySelector<HTMLElement>('.typed')!, idle = typed.dataset.idle!, sheet = root.querySelector('.sheet-of')!;
  let current = '', timer = 0, typing = 0;

  const place = (tile: HTMLElement, x: number, y: number, sx: number, sy: number, turn: number, u: number, look: string, z: number) => {
    tile.style.transform = `translate(${x * u}px, ${y * u}px) translate(-50%, -50%) rotate(${turn}deg) scale(${sx * u}, ${sy * u})`;
    tile.style.zIndex = String(z);
    tile.dataset.look = look;
  };

  function draw(name: string, second = false) {
    const small = field.clientWidth < 560, v = small ? tall : wide, u = field.clientWidth / v.w;
    // From here on the height is set by hand. The ratio in the styles would hold on to the old width.
    field.style.aspectRatio = 'auto';
    field.style.height = `${v.h * u}px`;
    field.style.setProperty('--u', String(u));
    field.style.setProperty('--first', small ? '29' : '32');
    field.style.setProperty('--step', small ? '65.5' : '72');
    const plan = name ? layout(name, small) : { spots: [] } as Layout;
    const spots = new Map((second && plan.then ? plan.then : plan.spots).map((s, i) => [s[0], { s, i }]));
    field.dataset.show = plan.show ?? '';
    const cols = small ? 6 : 8, rows = Math.ceil(tiles.length / cols), rest = tiles.length - spots.size, perRow = small ? 19 : rest;
    let n = 0;
    tiles.forEach((tile, i) => {
      const hit = spots.get(tile.dataset.id!);
      tile.style.transitionDelay = second || calm.matches ? '0ms' : `${hit ? 120 + hit.i * 45 : (i * 37) % 260}ms`;
      if (hit) { const [, x, y, k, turn = 0, look = ''] = hit.s; place(tile, x, y, k, k, turn, u, `on ${look}`, 50 + hit.i); return; }
      if (!name || plan.rest === 'dim') {
        const x = ((i % cols) + 0.5 + shake(i, 1) * 0.7) * (v.w / cols), y = (Math.floor(i / cols) + 0.5 + shake(i, 2) * 0.6) * ((v.h - 20) / rows) + 6;
        place(tile, x, y, v.item, v.item, shake(i, 3) * 30, u, name ? 'faint' : 'mess', 1 + Math.floor((shake(i, 4) + 0.5) * 30));
        return;
      }
      // Everything that isn't part of the answer turns into a pixel and waits at the bottom.
      const row = Math.floor(n / perRow), inRow = Math.min(perRow, rest - row * perRow), step = v.tray + 5;
      const x = v.w / 2 + ((n % perRow) - (inRow - 1) / 2) * step, y = v.h - (small ? 26 : 16) + row * step;
      place(tile, x, y, v.tray / tile.offsetWidth, v.tray / tile.offsetHeight, 0, u, `pixel tone${(i * 7) % 3}`, 1);
      n++;
    });
  }

  /** Types the question into the bar, as a person would, and sends it. */
  function type(name: string, send: () => void) {
    clearInterval(typing);
    const text = name ? buttons.find((b) => b.dataset.case === name)!.textContent! : idle;
    sheet.classList.remove('sent');
    if (!name || calm.matches) { typed.textContent = text; send(); return; }
    let n = 0;
    typing = window.setInterval(() => {
      typed.textContent = text.slice(0, ++n);
      if (n < text.length) return;
      clearInterval(typing);
      sheet.classList.add('sent');
      window.setTimeout(() => { sheet.classList.remove('sent'); if (current === name) send(); }, 160);
    }, 24);
  }

  function show(name: string) {
    clearTimeout(timer);
    current = name;
    buttons.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.case === name)));
    type(name, () => {
      texts.forEach((t) => { t.hidden = t.dataset.text !== name; });
      draw(name);
      if (name === 'monday') timer = window.setTimeout(() => draw(name, true), calm.matches ? 0 : 1500);
    });
  }

  root.classList.add('ready');
  show('');
  let touched = false;
  buttons.forEach((b) => b.addEventListener('click', () => { touched = true; show(b.dataset.case!); }));
  root.querySelector('[data-reset]')?.addEventListener('click', () => { touched = true; show(''); });
  let width = field.clientWidth;
  new ResizeObserver(() => { if (field.clientWidth !== width) { width = field.clientWidth; draw(current, current === 'monday'); } }).observe(field);
  // Shows how it works once, unless someone was faster.
  const seen = new IntersectionObserver(([e]) => { if (!e.isIntersecting) return; seen.disconnect(); setTimeout(() => { if (!touched) show(buttons[0].dataset.case!); }, calm.matches ? 0 : 1700); }, { threshold: 0.35 });
  seen.observe(field);
}
