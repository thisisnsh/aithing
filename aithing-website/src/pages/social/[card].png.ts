import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { getCollection } from 'astro:content';
import { Resvg } from '@resvg/resvg-js';
import satori from 'satori';
import sharp from 'sharp';
import { pages } from '../../lib/site';
import { pixelSvg } from '../../lib/pixels';

/** The picture shown when a page is shared: its pixel picture, the logo and a short title. */
export async function getStaticPaths() {
  const features = await getCollection('features'), uses = await getCollection('uses'), posts = await getCollection('blog');
  return [
    ...Object.entries(pages).map(([card, p]) => ({ params: { card }, props: { text: p.card, art: p.art } })),
    ...features.map((f) => ({ params: { card: `features-${f.id}` }, props: { text: f.data.title, art: f.data.art } })),
    ...uses.map((u) => ({ params: { card: `uses-${u.id}` }, props: { text: u.data.title, art: u.data.art } })),
    ...posts.map((p) => ({ params: { card: `blog-${p.id}` }, props: { text: p.data.title, art: p.data.art } })),
    { params: { card: 'og' }, props: { text: 'AI Thing for Mac, the original', art: 'sunrise' } },
  ];
}
const font = readFile(join(process.cwd(), 'node_modules/@fontsource/inter/files/inter-latin-700-normal.woff'));
const mark = 'M143 710 364 295 585 710zM467 343a49 49 0 1 0 98 0a49 49 0 1 0-98 0zM626 298h97v413h-97zM785 298h97v97h-97z';
const el = (type: string, props: object, ...children: unknown[]) => ({ type, props: { ...props, children } });

export async function GET({ props }: { props: { text: string; art: string } }) {
  const picture = pixelSvg(props.art, 39, 47, ['#fff1ec', '#ffc9b8', '#ff9474', '#ff4a1c', '#7d1f0a'], 12);
  const size = props.text.length > 56 ? 56 : 72;
  const card = el('div', { style: { display: 'flex', width: 1200, height: 630, background: '#fff', color: '#0d0d0f', fontFamily: 'Inter' } },
    el('div', { style: { display: 'flex', flexDirection: 'column', justifyContent: 'space-between', width: 700, padding: '64px 48px 60px 64px' } },
      el('div', { style: { display: 'flex', alignItems: 'center', fontSize: 32, letterSpacing: '-0.02em' } },
        el('svg', { viewBox: '130 280 765 445', width: 76, height: 44, style: { marginRight: 18 } }, el('path', { d: mark, fill: '#0d0d0f' })), 'AI Thing'),
      el('div', { style: { display: 'flex', fontSize: size, lineHeight: 1.06, letterSpacing: '-0.04em' } }, props.text)),
    el('img', { src: `data:image/svg+xml;base64,${Buffer.from(picture).toString('base64')}`, width: 468, height: 566, style: { margin: 32, marginLeft: 0, borderRadius: 44, objectFit: 'cover' } }));
  const svg = await satori(card as never, { width: 1200, height: 630, fonts: [{ name: 'Inter', data: await font, weight: 700, style: 'normal' }] });
  const png = await sharp(new Resvg(svg).render().asPng()).png({ palette: true, quality: 90 }).toBuffer();
  return new Response(new Uint8Array(png), { headers: { 'Content-Type': 'image/png' } });
}
