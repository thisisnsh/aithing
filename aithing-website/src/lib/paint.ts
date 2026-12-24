/** Paints every canvas made by Pixels.astro. */
const calm = matchMedia('(prefers-reduced-motion: reduce)');
let tones: string[] = [];

/** The accent tones as the browser resolves them, so canvases match the rest of the page. */
function readTones() {
  const probe = document.createElement('i');
  probe.hidden = true;
  document.body.append(probe);
  tones = [0, 1, 2, 3, 4].map((i) => { probe.style.color = `var(--p${i})`; return getComputedStyle(probe).color; });
  probe.remove();
}

class Picture {
  private cols: number;
  private rows: number;
  private want: Uint8Array;
  private mess: Uint8Array;
  /** When each pixel is back in its place. */
  private until: Float64Array;
  private running = false;
  constructor(private canvas: HTMLCanvasElement) {
    const p = canvas.dataset.p!;
    this.cols = +canvas.dataset.cols!;
    this.rows = p.length / this.cols;
    this.want = Uint8Array.from(p, Number);
    this.mess = this.want.slice();
    for (let i = this.mess.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [this.mess[i], this.mess[j]] = [this.mess[j], this.mess[i]]; }
    this.until = new Float64Array(p.length);
  }
  /** Covers the parent with whole device pixels, so every square has the same size. */
  fit() {
    const box = this.canvas.parentElement!, dpr = devicePixelRatio || 1;
    const size = Math.max(1, Math.ceil(Math.max((box.clientWidth * dpr) / this.cols, (box.clientHeight * dpr) / this.rows)));
    if (this.canvas.width !== size * this.cols) {
      this.canvas.width = size * this.cols; this.canvas.height = size * this.rows;
      this.canvas.style.width = `${(size * this.cols) / dpr}px`; this.canvas.style.height = `${(size * this.rows) / dpr}px`;
    }
    this.draw();
  }
  draw(now = performance.now()): boolean {
    const c = this.canvas.getContext('2d')!, s = this.canvas.width / this.cols;
    let moving = false;
    for (let t = 0; t < 5; t++) {
      c.fillStyle = tones[t];
      for (let i = 0; i < this.want.length; i++) {
        const loose = this.until[i] > now;
        moving ||= loose;
        if ((loose ? this.mess[(i + ((now / 90) | 0) * 7) % this.mess.length] : this.want[i]) === t) c.fillRect((i % this.cols) * s, ((i / this.cols) | 0) * s, s, s);
      }
    }
    return moving;
  }
  private run() {
    if (this.running) return;
    this.running = true;
    const step = (now: number) => { if (this.draw(now)) requestAnimationFrame(step); else this.running = false; };
    requestAnimationFrame(step);
  }
  change(p: string) { this.mess = this.want; this.want = Uint8Array.from(p, Number); this.settle(); this.draw(); }
  settle() {
    if (calm.matches) return;
    const now = performance.now();
    this.until.forEach((_, i) => { this.until[i] = now + 150 + Math.random() * 750 + ((i % this.cols) / this.cols) * 350; });
    this.run();
  }
  stir(event: PointerEvent) {
    if (calm.matches || event.pointerType !== 'mouse') return;
    const box = this.canvas.getBoundingClientRect(), now = performance.now();
    const x = ((event.clientX - box.left) / box.width) * this.cols, y = ((event.clientY - box.top) / box.height) * this.rows;
    for (let i = 0; i < this.until.length; i++) {
      const far = Math.hypot((i % this.cols) - x, ((i / this.cols) | 0) - y);
      if (far < 4.5) this.until[i] = Math.max(this.until[i], now + 120 + Math.random() * 480);
    }
    this.run();
  }
}

const pictures = new Map<Element, Picture>();
readTones();
const sizes = new ResizeObserver((entries) => entries.forEach((e) => pictures.get(e.target.querySelector(':scope > .pixels')!)?.fit()));
const views = new IntersectionObserver((entries) => entries.forEach((e) => { if (e.isIntersecting) { pictures.get(e.target)!.settle(); views.unobserve(e.target); } }), { threshold: 0.25 });
document.querySelectorAll<HTMLCanvasElement>('canvas.pixels').forEach((canvas) => {
  const picture = new Picture(canvas);
  pictures.set(canvas, picture);
  sizes.observe(canvas.parentElement!);
  if (canvas.dataset.still === undefined) {
    views.observe(canvas);
    canvas.parentElement!.addEventListener('pointermove', (e) => picture.stir(e));
  }
});
/** Shows another picture of the same size on a canvas. */
export function redraw(canvas: HTMLCanvasElement, p: string) { const picture = pictures.get(canvas); if (picture) { picture.change(p); } else canvas.dataset.p = p; }
/** Lets a picture fall into place again, such as when a menu opens. */
export function settle(canvas: Element) { pictures.get(canvas)?.settle(); }
const repaint = () => { readTones(); pictures.forEach((p) => p.draw()); };
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', repaint);
