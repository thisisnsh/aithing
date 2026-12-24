/**
 * The logo in the footer, in pixels, with a heartbeat. Each beat starts at the dot of the i, runs
 * through the logo in the accent color, and fades out behind the links. The cursor lights it up too.
 */
const logo = 'M143 710 364 295 585 710zM467 343a49 49 0 1 0 98 0a49 49 0 1 0-98 0zM626 298h97v413h-97zM785 298h97v97h-97z';
const box = { x: 143, y: 294, w: 739, h: 417 }, dot = { x: 516, y: 343, r: 49 }, every = 2600;
/** In pixels of the screen: how fast a beat runs, how far it gets, and how long its tail is. */
const speed = 440, reach = 950, tail = 100, light = 44;

/** Fills `area` with the canvas and draws the logo at `slot`. */
export function start(canvas: HTMLCanvasElement, area: HTMLElement, slot: HTMLElement) {
  const c = canvas.getContext('2d')!, calm = matchMedia('(prefers-reduced-motion: reduce)');
  /** 1 is the logo, 2 its dot, which always has the accent color. */
  let cols = 0, rows = 0, cell = 4, on = new Uint8Array(0), warm = new Float32Array(0), hx = 0, hy = 0, colors: string[] = [], seen = false, last = 0, next = 0;
  const beats: { x: number; y: number; at: number; much: number }[] = [];

  const readColors = () => { const s = getComputedStyle(canvas); colors = ['--ink', '--p1', '--p2', '--p3'].map((name) => { canvas.style.color = `var(${name})`; return s.color; }); canvas.style.color = ''; };
  const fit = () => {
    const a = area.getBoundingClientRect(), b = slot.getBoundingClientRect(), dpr = Math.min(2, devicePixelRatio || 1);
    cell = 4;
    // The grid starts just outside the footer, so that one of its lines meets the logo's corner.
    const x = b.left - a.left, y = b.top - a.top, ox = Math.ceil(x / cell), oy = Math.ceil(y / cell), left = x - ox * cell, up = y - oy * cell;
    cols = Math.ceil((a.width - left) / cell); rows = Math.ceil((a.height - up) / cell);
    canvas.width = cols * cell * dpr; canvas.height = rows * cell * dpr;
    canvas.style.width = `${cols * cell}px`; canvas.style.height = `${rows * cell}px`;
    canvas.style.transform = `translate(${left}px, ${up}px)`;
    c.setTransform(cell * dpr, 0, 0, cell * dpr, 0, 0);
    // The logo, drawn tiny: every pixel that's mostly covered is part of it.
    const small = document.createElement('canvas'), s = small.getContext('2d')!, k = Math.floor(b.width / cell) / box.w;
    small.width = cols; small.height = rows;
    s.setTransform(k, 0, 0, k, ox - box.x * k, oy - box.y * k);
    s.fill(new Path2D(logo));
    hx = ox + (dot.x - box.x) * k; hy = oy + (dot.y - box.y) * k;
    const alpha = s.getImageData(0, 0, cols, rows).data, near = (dot.r + 12) * k;
    on = Uint8Array.from({ length: cols * rows }, (_, i) => (alpha[i * 4 + 3] <= 120 ? 0 : Math.hypot((i % cols) + 0.5 - hx, Math.floor(i / cols) + 0.5 - hy) < near ? 2 : 1));
    warm = new Float32Array(cols * rows);
  };

  function draw(now: number) {
    c.clearRect(0, 0, cols, rows);
    const paths = colors.map(() => new Path2D());
    // Two quick beats and a rest, as a heart does.
    const t = (now % every) / 1000, thump = calm.matches ? 0 : Math.exp(-((t - 0.12) ** 2) / 0.006) + 0.6 * Math.exp(-((t - 0.42) ** 2) / 0.008);
    const front = 20 / cell, back = tail / cell, end = reach / cell;
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const n = j * cols + i;
      let glow = warm[n];
      for (const b of beats) {
        const far = Math.hypot(i - b.x, j - b.y), gap = far - ((now - b.at) / 1000) * (speed / cell);
        if (gap > front || gap < -back) continue;
        glow += b.much * (gap > 0 ? 1 - gap / front : 1 + gap / back) * Math.max(0, 1 - far / end);
      }
      warm[n] *= 0.92;
      if (on[n]) {
        const size = Math.min(1, 0.76 + thump * (on[n] === 2 ? 0.24 : 0.1) + glow * 0.3);
        paths[on[n] === 2 || glow > 0.42 ? 3 : 0].rect(i + (1 - size) / 2, j + (1 - size) / 2, size, size);
      } else if (glow > 0.1) {
        // Small and pale, so that the links stay easy to read.
        const size = Math.min(0.56, glow * 0.6);
        paths[glow > 0.72 ? 2 : 1].rect(i + (1 - size) / 2, j + (1 - size) / 2, size, size);
      }
    }
    paths.forEach((p, k) => { c.fillStyle = colors[k]; c.fill(p); });
  }

  const step = (now: number) => {
    if (!seen || calm.matches) return;
    if (now - last > 24) {
      last = now;
      if (now > next) { const from = Math.floor(now / every) * every; beats.push({ x: hx, y: hy, at: from + 120, much: 1 }, { x: hx, y: hy, at: from + 420, much: 0.55 }); next = from + every; }
      while (beats[0] && now - beats[0].at > 2600) beats.shift();
      draw(now);
    }
    requestAnimationFrame(step);
  };
  const place = (e: PointerEvent) => { const r = canvas.getBoundingClientRect(); return [(e.clientX - r.left) / cell, (e.clientY - r.top) / cell]; };
  area.addEventListener('pointermove', (e) => {
    if (calm.matches || e.pointerType !== 'mouse') return;
    const [x, y] = place(e), round = light / cell, most = (e.target as Element).closest('nav') ? 0.6 : 1.1;
    for (let j = Math.max(0, Math.floor(y - round)); j < Math.min(rows, y + round); j++) for (let i = Math.max(0, Math.floor(x - round)); i < Math.min(cols, x + round); i++) {
      const near = 1 - Math.hypot(i + 0.5 - x, j + 0.5 - y) / round;
      if (near > 0) warm[j * cols + i] = Math.max(warm[j * cols + i], near * most);
    }
  });
  area.addEventListener('pointerdown', (e) => { const [x, y] = place(e); beats.push({ x, y, at: performance.now(), much: 1 }); });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { readColors(); draw(performance.now()); });
  new ResizeObserver(() => { fit(); draw(performance.now()); }).observe(area);
  new IntersectionObserver(([e]) => { const was = seen; seen = e.isIntersecting; if (seen && !was) requestAnimationFrame(step); }).observe(area);
  readColors(); fit(); draw(performance.now());
}
