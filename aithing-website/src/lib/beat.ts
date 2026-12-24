/**
 * The logo at the end of every page, in pixels, with a heartbeat. Each beat starts at the dot of the
 * i, runs through the logo in the accent color and fades out beyond it. The cursor lights it up too.
 */
const logo = 'M143 710 364 295 585 710zM467 343a49 49 0 1 0 98 0a49 49 0 1 0-98 0zM626 298h97v413h-97zM785 298h97v97h-97z';
const box = { x: 143, y: 294, w: 739, h: 417 }, dot = { x: 516, y: 343 }, every = 2600;

export function start(canvas: HTMLCanvasElement) {
  const c = canvas.getContext('2d')!, calm = matchMedia('(prefers-reduced-motion: reduce)');
  let cols = 0, rows = 0, cell = 10, on = new Uint8Array(0), warm = new Float32Array(0), hx = 0, hy = 0, colors: string[] = [], seen = false, last = 0;
  const beats: { x: number; y: number; at: number; much: number }[] = [];
  let next = 0;

  const readColors = () => { const s = getComputedStyle(canvas); colors = ['--ink', '--p1', '--p2', '--p3'].map((name) => { canvas.style.color = `var(${name})`; return s.color; }); canvas.style.color = ''; };
  const fit = () => {
    const w = canvas.parentElement!.clientWidth, h = canvas.parentElement!.clientHeight, dpr = Math.min(2, devicePixelRatio || 1);
    cell = w < 700 ? 6 : 10;
    cols = Math.ceil(w / cell); rows = Math.ceil(h / cell);
    canvas.width = cols * cell * dpr; canvas.height = rows * cell * dpr;
    canvas.style.width = `${cols * cell}px`; canvas.style.height = `${rows * cell}px`;
    c.setTransform(cell * dpr, 0, 0, cell * dpr, 0, 0);
    // The logo, drawn tiny: every pixel that's mostly covered is part of it.
    const small = document.createElement('canvas'), s = small.getContext('2d')!, wide = Math.round(Math.min(cols * 0.86, 84)), k = wide / box.w, high = box.h * k;
    small.width = cols; small.height = rows;
    const ox = Math.round((cols - wide) / 2), oy = Math.round((rows - high) / 2);
    s.setTransform(k, 0, 0, k, ox - box.x * k, oy - box.y * k);
    s.fill(new Path2D(logo));
    const alpha = s.getImageData(0, 0, cols, rows).data;
    on = Uint8Array.from({ length: cols * rows }, (_, i) => (alpha[i * 4 + 3] > 120 ? 1 : 0));
    warm = new Float32Array(cols * rows);
    hx = ox + (dot.x - box.x) * k; hy = oy + (dot.y - box.y) * k;
  };

  function draw(now: number) {
    c.clearRect(0, 0, cols, rows);
    const paths = colors.map(() => new Path2D());
    // Two quick beats and a rest, as a heart does.
    const t = (now % every) / 1000, thump = calm.matches ? 0 : Math.exp(-((t - 0.12) ** 2) / 0.006) + 0.6 * Math.exp(-((t - 0.42) ** 2) / 0.008);
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const n = j * cols + i;
      let glow = warm[n];
      for (const b of beats) {
        const age = (now - b.at) / 1000, far = Math.hypot(i - b.x, j - b.y), gap = far - age * 52;
        if (gap > 3 || gap < -16) continue;
        glow += b.much * (gap > 0 ? 1 - gap / 3 : 1 + gap / 16) * Math.max(0, 1 - far / 105);
      }
      warm[n] *= 0.92;
      if (on[n]) {
        const size = Math.min(1, 0.74 + thump * 0.12 + glow * 0.3);
        paths[glow > 0.42 ? 3 : 0].rect(i + (1 - size) / 2, j + (1 - size) / 2, size, size);
      } else if (glow > 0.1) {
        const size = Math.min(0.62, glow * 0.62);
        paths[glow > 0.66 ? 2 : 1].rect(i + (1 - size) / 2, j + (1 - size) / 2, size, size);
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
  canvas.parentElement!.addEventListener('pointermove', (e) => {
    if (calm.matches || e.pointerType !== 'mouse') return;
    const [x, y] = place(e);
    for (let j = Math.max(0, Math.floor(y - 6)); j < Math.min(rows, y + 6); j++) for (let i = Math.max(0, Math.floor(x - 6)); i < Math.min(cols, x + 6); i++) {
      const near = 1 - Math.hypot(i + 0.5 - x, j + 0.5 - y) / 6;
      if (near > 0) warm[j * cols + i] = Math.max(warm[j * cols + i], near * 1.1);
    }
  });
  canvas.parentElement!.addEventListener('pointerdown', (e) => { const [x, y] = place(e); beats.push({ x, y, at: performance.now(), much: 1 }); });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { readColors(); draw(performance.now()); });
  new ResizeObserver(() => { fit(); draw(performance.now()); }).observe(canvas.parentElement!);
  new IntersectionObserver(([e]) => { const was = seen; seen = e.isIntersecting; if (seen && !was) requestAnimationFrame(step); }).observe(canvas);
  readColors(); fit(); draw(performance.now());
}
