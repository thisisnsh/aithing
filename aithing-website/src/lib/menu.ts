import { getCollection } from 'astro:content';
import { site } from './site';

export interface Link { name: string; text: string; path: string; art: string }
/** `path` is where the name itself leads, `links` fill the menu, and `main` gets the large picture in it. */
export interface Group { name: string; path: string; links: Link[]; main: Link }

/** What the header and the footer show. Six links and a main one in each group keep the menus the same size. */
export async function menu(): Promise<Group[]> {
  const things = async (kind: 'features' | 'uses', base: string) => (await getCollection(kind)).sort((a, b) => a.data.order - b.data.order)
    .map(({ id, data }): Link => ({ name: data.name, text: data.summary, path: `${base}${id}/`, art: data.art }));
  const features = await things('features', '/features/'), own = '/features/custom-things/';
  return [
    { name: 'Privacy', path: '/private-super-intelligence/', links: [
      { name: 'On device', text: 'Follow one question through your phone.', path: '/how-it-works/', art: 'phone' },
      { name: 'No server', text: 'We don’t have one. See what can leave your phone.', path: '/how-it-works/#what-leaves', art: 'cloud' },
      { name: 'Works offline', text: 'Turn on airplane mode, and it still knows.', path: '/#offline', art: 'plane' },
      { name: 'Open source', text: 'Read the code, or let someone you trust read it.', path: site.repo, art: 'open' },
      { name: 'Our promises', text: 'Five things you can hold us to.', path: '/about/#promises', art: 'contract' },
      { name: 'Privacy policy', text: 'What the app reads, keeps and sends.', path: '/privacy/', art: 'key' },
    ], main: { name: 'Private super intelligence', text: 'What it means, and how to spot a fake.', path: '/private-super-intelligence/', art: 'heart' } },
    { name: 'Features', path: '/features/', links: features.filter((f) => f.path !== own),
      main: { name: 'Models', text: 'The brains it runs on. Pick one, or bring your own.', path: '/models/', art: 'stack' } },
    { name: 'Uses', path: '/use-cases/', links: await things('uses', '/use-cases/'), main: features.find((f) => f.path === own)! },
    { name: 'Learn', path: '/learn/', links: [
      { name: 'Glossary', text: 'Tokens, embeddings and the rest, in plain words.', path: '/learn/#glossary', art: 'bars' },
      { name: 'Blog', text: 'Guides, explanations and notes from building this.', path: '/blog/', art: 'waves' },
      { name: 'Which iPhones', text: 'What each one can run, by its memory.', path: '/blog/which-iphones-can-run-local-ai/', art: 'phone' },
      { name: 'Ollama', text: 'Use a large model on your computer from your phone.', path: '/blog/ollama-on-iphone/', art: 'house' },
      { name: 'Help', text: 'Short answers, and where to write to us.', path: '/help/', art: 'ask' },
      { name: 'About', text: 'Why we’re building this.', path: '/about/', art: 'people' },
    ], main: { name: 'Lessons', text: 'How AI fits on a phone, in seven short lessons.', path: '/learn/', art: 'chip' } },
  ];
}

/** The group a page belongs to: the one that lists it, or else the one it's filed under. */
export const groupOf = (groups: Group[], here: string) =>
  groups.find((g) => [g, g.main, ...g.links].some((l) => l.path === here)) ?? groups.find((g) => here.startsWith(g.path) || (g.name === 'Learn' && here.startsWith('/blog/')));
