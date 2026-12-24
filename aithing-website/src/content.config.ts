import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';
import { z } from 'astro/zod';
import { artNames } from './lib/pixels';
import { cases } from './lib/cases';

const art = z.string().refine((a) => artNames.includes(a), 'No picture with this name in lib/pixels.ts');

/** A page about something the app does. Features and use cases share a layout. */
const thing = z.object({
  name: z.string(),
  order: z.number(),
  art,
  title: z.string(),
  /** The part of the title that's set lighter and in color. */
  stress: z.string(),
  seoTitle: z.string().max(60),
  description: z.string().min(70).max(165),
  summary: z.string(),
  lead: z.string(),
  /** Questions for the stage, from lib/cases.ts. */
  cases: z.array(z.string().refine((c) => c in cases, 'No case with this name in lib/cases.ts')),
  /** Things people could type. */
  tries: z.array(z.string()),
  points: z.array(z.object({ title: z.string(), text: z.string() })),
  /** What happens to the data. */
  stays: z.string(),
  limits: z.array(z.string()),
  faq: z.array(z.object({ q: z.string(), a: z.string() })),
  posts: z.array(z.string()),
  /** Features list use cases here, and use cases list features. */
  related: z.array(z.string()),
});
const things = (folder: string) => defineCollection({ loader: glob({ pattern: '*.yaml', base: `./src/content/${folder}` }), schema: thing });

const blog = defineCollection({
  loader: glob({ pattern: '*.{md,mdx}', base: './src/content/blog' }),
  schema: z.object({
    title: z.string(),
    seoTitle: z.string().max(62).optional(),
    description: z.string().min(70).max(165),
    date: z.coerce.date(),
    updated: z.coerce.date().optional(),
    kind: z.enum(['Explained', 'Guide', 'Inside AI Thing', 'News']),
    art,
    /** Its place in the course on /learn/. */
    lesson: z.number().optional(),
    /** Posts to read next. */
    next: z.array(z.string()).default([]),
  }),
});

const og = defineCollection({
  loader: glob({ pattern: '**/*.mdx', base: './src/content/og', generateId: ({ entry }) => entry.replace(/\.mdx$/, '') }),
  schema: z.object({ title: z.string(), description: z.string(), icon: z.string().optional() }),
});

export const collections = { features: things('features'), uses: things('uses'), blog, og };
