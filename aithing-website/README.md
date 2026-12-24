# aithing.dev

The website for AI Thing, built with [Astro](https://astro.build) and hosted on GitHub Pages.

```sh
npm install
npm run dev      # http://localhost:4321
npm run build    # builds to dist/, then checks links, images, titles and descriptions
```

A push to `main` that changes this folder builds and publishes the site
([website.yml](../.github/workflows/website.yml)).

## Where things are

| To change | Edit |
| --- | --- |
| A blog post | `src/content/blog/`. A new file is a new post, listed everywhere by itself |
| A feature or use case | `src/content/features/`, `src/content/uses/` |
| The questions on the stage | `src/lib/cases.ts` for the words, `src/lib/stage.ts` for where things go |
| The course and the glossary | `lesson` in a post, and `src/data/glossary.ts` |
| Other pages | `src/pages/` |
| The privacy policy | `src/pages/privacy.mdx`. The app links to `/privacy-ios`, which leads here |
| Titles and descriptions for search engines | `src/lib/site.ts` |
| Colors, type and spacing | `src/styles/global.css` |
| The pixel pictures | `src/lib/pixels.ts`. Each one is a small formula. They take the accent color, `--pix`, from `global.css` |
| The search with real numbers | `src/data/fingerprints.json`, made with EmbeddingGemma 2, the model the app uses |

The old Mac site is in [`aithing-og/aithing-website`](../aithing-og/aithing-website) and is no longer published.
Its addresses, such as `/getstarted`, redirect to those files on GitHub, because the Mac app still opens them.
The list is in `astro.config.mjs`.

## Setting up GitHub Pages

1. In the repository, open **Settings > Pages** and set **Source** to **GitHub Actions**.
2. On the same page, set **Custom domain** to `aithing.dev`.
3. At the DNS provider, replace the `A` record of `aithing.dev` with `185.199.108.153`,
   `185.199.109.153`, `185.199.110.153` and `185.199.111.153`, and point the `CNAME` of `www`
   to `thisisnsh.github.io`. Leave the `MX` records alone, since they carry the mail.
4. When GitHub has checked the domain, turn on **Enforce HTTPS**.

## Rules for the pages

- Pages load nothing from other companies, and set no cookies. The privacy policy says so.
- Say only what the app does today. [REQUIREMENTS.md](../docs/REQUIREMENTS.md) has the status.
