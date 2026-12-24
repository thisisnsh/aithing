import { defineConfig } from 'astro/config';
import mdx from '@astrojs/mdx';
import sitemap from '@astrojs/sitemap';

// Addresses of the old Mac site, which the Mac app still opens. Its pages are now
// in aithing-og. GitHub Pages can't redirect on the server, so Astro writes a small
// page at each address that sends people on.
const archive = 'https://github.com/thisisnsh/aithing/blob/main/aithing-og/aithing-website/src/content/og';
const old = [
  'getstarted', 'faq', 'latest', 'upgrade',
  'features/automations', 'features/byok-models', 'features/local-history',
  'features/multiple-agents', 'features/secure-files', 'features/selective-context',
  'features/v1/local-history', 'features/v1/managed-models', 'features/v1/multiple-agents',
  'features/v1/respond-anywhere', 'features/v1/secure-files', 'features/v1/selective-context',
  'versions/1.1', 'versions/1.2', 'versions/1.3', 'versions/1.4', 'versions/1.5', 'versions/1.6', 'versions/2.0',
];

export default defineConfig({
  site: 'https://aithing.dev',
  trailingSlash: 'always',
  redirects: {
    ...Object.fromEntries(old.map((path) => [`/${path}`, `${archive}/${path}.mdx`])),
    '/quickstart': `${archive}/getstarted.mdx`,
    // It had the steps for building the app, which are in the README.
    '/download': '/',
    // The iPhone app opens this address.
    '/privacy-ios': '/privacy/',
  },
  integrations: [mdx(), sitemap()],
  markdown: { shikiConfig: { themes: { light: 'github-light', dark: 'github-dark' }, wrap: true } },
});
