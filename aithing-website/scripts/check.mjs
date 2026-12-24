// Checks the built site: links, images, titles, descriptions and headings.
import { readdir, readFile, stat } from 'node:fs/promises';
import { join } from 'node:path';

const dist = new URL('../dist/', import.meta.url).pathname;
const repo = new URL('../../', import.meta.url).pathname, onGitHub = 'https://github.com/thisisnsh/aithing/blob/main/';
const files = (await readdir(dist, { recursive: true })).filter((f) => f.endsWith('.html'));
const problems = [], titles = new Map(), descriptions = new Map(), html = new Map();
for (const f of files) html.set(f, await readFile(join(dist, f), 'utf8'));
const exists = (p) => stat(p).then((s) => s.isFile(), () => false);
const text = (s = '') => s.replace(/&#39;/g, "'").replace(/&amp;/g, '&').replace(/&quot;/g, '"');

for (const [file, page] of html) {
  const problem = (what) => problems.push(`${file}: ${what}`);
  if (/http-equiv="refresh"/.test(page)) {
    const to = page.match(/url=([^"]+)"/)?.[1].replace('https://aithing.dev', '');
    if (!to || !(await exists(to.startsWith(onGitHub) ? join(repo, to.slice(onGitHub.length)) : join(dist, to, 'index.html')))) problem(`redirects to ${to}, which doesn't exist`);
    continue;
  }
  const isHidden = /name="robots" content="noindex/.test(page);
  for (const [, url] of page.matchAll(/(?:href|src)="([^"]+)"/g)) {
    if (/^(https?:|mailto:|data:)/.test(url)) continue;
    const [path, hash] = text(url).split('#');
    if (path && !path.startsWith('/')) { problem(`relative link ${url}`); continue; }
    const target = !path ? file : path.endsWith('/') ? join(path, 'index.html').slice(1) : path.slice(1);
    if (!(await exists(join(dist, decodeURI(target))))) problem(`broken link ${url}`);
    else if (hash && target.endsWith('.html') && !html.get(target)?.includes(`id="${decodeURIComponent(hash)}"`)) problem(`no such heading ${url}`);
  }
  for (const [img] of page.matchAll(/<img [^>]*>/g)) if (!/ alt[=\s>]/.test(img)) problem(`image without alt: ${img.slice(0, 90)}`);
  const h1 = page.match(/<h1[\s>]/g)?.length ?? 0;
  if (h1 !== 1) problem(`${h1} h1 headings`);
  if (isHidden) continue;
  const title = text(page.match(/<title>(.*?)<\/title>/)?.[1]), about = text(page.match(/name="description" content="(.*?)"/)?.[1]);
  if (title.length < 20 || title.length > 74) problem(`title has ${title.length} characters`);
  if (!/^[\p{L}\d\s-]+ \| AI Thing$/u.test(title)) problem(`punctuation in the title, or no “| AI Thing” at its end: ${title}`);
  // Only the post that compares iPhones needs the word.
  if (/iphone/i.test(title + about) && !file.includes('which-iphones')) problem('says iPhone instead of phone in the title or description');
  if (about.length < 70 || about.length > 165) problem(`description has ${about.length} characters`);
  if (titles.has(title)) problem(`same title as ${titles.get(title)}`);
  if (descriptions.has(about)) problem(`same description as ${descriptions.get(about)}`);
  titles.set(title, file); descriptions.set(about, file);
  if (!page.includes('rel="canonical"')) problem('no canonical address');
  const image = page.match(/og:image" content="https:\/\/aithing\.dev([^"]+)"/)?.[1];
  if (!image || !(await exists(join(dist, image)))) problem(`no social image at ${image}`);
  for (const [, json] of page.matchAll(/<script type="application\/ld\+json">(.*?)<\/script>/gs)) try { JSON.parse(json); } catch { problem('broken structured data'); }
}
console.log(`Checked ${files.length} pages, ${titles.size} of them for search engines.`);
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
