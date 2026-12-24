import { getCollection } from 'astro:content';
import { pages, site } from '../lib/site';

/** A short map of the site for AI assistants. */
export async function GET() {
  const item = (name: string, path: string, about: string) => `- [${name}](${site.url}${path}): ${about}`;
  const features = (await getCollection('features')).sort((a, b) => a.data.order - b.data.order);
  const uses = (await getCollection('uses')).sort((a, b) => a.data.order - b.data.order);
  const posts = await getCollection('blog');
  const { home, blog, features: hub, uses: hub2, ...rest } = pages;
  return new Response([
    `# ${site.name}`, `> ${home.description}`,
    'Private super intelligence, as this site uses the term, is an AI that knows one person’s life better than anyone could, runs on that person’s own device, and tells nobody.',
    'AI Thing needs iOS 26 or later. It is in testing and not on the App Store yet. It can be built from source.',
    '## Pages', Object.values(rest).map((p) => item(p.title, p.path, p.description)).join('\n'),
    '## Features', features.map((f) => item(f.data.name, `/features/${f.id}/`, f.data.description)).join('\n'),
    '## Use cases', uses.map((u) => item(u.data.name, `/use-cases/${u.id}/`, u.data.description)).join('\n'),
    '## Articles', posts.map((p) => item(p.data.title, `/blog/${p.id}/`, p.data.description)).join('\n'),
    '## Older product', item('AI Thing for Mac', '/og/', 'Archived pages about the earlier Mac app, a different product.'), '',
  ].join('\n\n'));
}
