/**
 * Large text arrives the way the pictures do: as loose pixels that settle into words, while each
 * word floats up into place. The page is complete without this script, and the text is put back
 * exactly as it was when the last word has landed.
 */
const big = 'h2:not(.skip), .statement, .big p, .say p, .uses .title, .tries .soft, .stays p, .reply .a, .mine .a, .deep a, .which li, .promises dt, .fakes li b, .facts h3, .points h3';
const calm = '.lead, .cols p, .facts p, .points p';
const frames: string[] = [], steps = 9, cells = 12;

/** The same scattered pixels nine times, each with more of them filled in. */
function makeFrames() {
  const order = Array.from({ length: cells * cells }, (_, i) => i);
  for (let i = order.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [order[i], order[j]] = [order[j], order[i]]; }
  const canvas = document.createElement('canvas'), c = canvas.getContext('2d')!, size = 8;
  canvas.width = canvas.height = cells * size;
  for (let k = 1; k <= steps; k++) {
    c.clearRect(0, 0, canvas.width, canvas.height);
    order.slice(0, Math.round((order.length * k) / (steps + 1))).forEach((n) => c.fillRect((n % cells) * size, Math.floor(n / cells) * size, size, size));
    const url = canvas.toDataURL();
    new Image().src = url;
    frames.push(`url(${url})`);
  }
}

/** Wraps every word in a span of its own. Elements inside the text, such as em, stay where they are. */
function split(el: HTMLElement): HTMLElement[] {
  const walk = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), texts: Text[] = [], words: HTMLElement[] = [];
  while (walk.nextNode()) texts.push(walk.currentNode as Text);
  for (const text of texts) {
    const parts = text.data.split(/(\s+|(?<=-))/).filter(Boolean);
    text.replaceWith(...parts.map((part) => {
      if (/^\s+$/.test(part)) return part;
      const word = document.createElement('span');
      word.className = 'word';
      word.textContent = part;
      words.push(word);
      return word;
    }));
  }
  return words;
}

function reveal(el: HTMLElement) {
  const whole = el.matches(calm), words = whole ? [el] : split(el), hot = !!el.closest('.hot'), start = performance.now();
  const gap = Math.min(70, 620 / words.length), last = words.map(() => -1);
  words.forEach((w) => { w.style.setProperty('--at', `${Math.floor(Math.random() * cells)}`); if (whole) w.classList.add('whole'); });
  el.classList.remove('waits');
  const step = (now: number) => {
    let busy = false;
    words.forEach((word, i) => {
      const t = Math.min(1, Math.max(0, (now - start - i * gap) / 850)), rise = 1 - (1 - t) ** 3;
      if (last[i] === steps) return;
      busy = true;
      word.style.opacity = t ? '1' : '0';
      word.style.transform = `translateY(${((1 - rise) * (whole ? 1.6 : 0.62)).toFixed(3)}em)`;
      word.style.filter = rise < 0.96 ? `blur(${((1 - rise) * 0.09).toFixed(3)}em)` : '';
      const k = Math.min(steps, Math.floor(t * (steps + 1)));
      if (k === last[i]) return;
      last[i] = k;
      word.style.maskImage = word.style.webkitMaskImage = frames[k] ?? 'none';
      if (!hot && !whole) word.style.color = k < 5 ? 'var(--p3)' : '';
    });
    if (busy) { requestAnimationFrame(step); return; }
    if (whole) { el.classList.remove('whole'); el.removeAttribute('style'); } else { words.forEach((w) => w.replaceWith(...w.childNodes)); el.normalize(); }
  };
  requestAnimationFrame(step);
}

if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
  makeFrames();
  const seen = new IntersectionObserver((entries) => entries.forEach((e) => {
    if (!e.isIntersecting) return;
    seen.unobserve(e.target);
    reveal(e.target as HTMLElement);
  }), { rootMargin: '0px 0px -9% 0px', threshold: 0.15 });
  // Text that's already on the screen stays as it is, so nothing blinks while the page loads.
  document.querySelectorAll<HTMLElement>(`main :is(${big}, ${calm})`).forEach((el) => {
    if (el.closest('.prose, .stage, a.card, header') || el.getBoundingClientRect().top < innerHeight) return;
    el.classList.add('waits');
    seen.observe(el);
  });
  addEventListener('beforeprint', () => document.querySelectorAll('.waits').forEach((el) => el.classList.remove('waits')));
}
