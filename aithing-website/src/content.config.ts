import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';
import { z } from 'astro/zod';

const scene = z.enum(['alpine', 'dawn', 'lake', 'dunes', 'aurora', 'forest', 'city', 'coast']);

const features = defineCollection({
  loader: glob({ pattern: '*.md', base: './src/content/features' }),
  schema: z.object({
    name: z.string(),
    order: z.number(),
    title: z.string(),
    seoTitle: z.string().max(62),
    description: z.string().min(70).max(165),
    lead: z.string(),
    summary: z.string(),
    scene,
    faq: z.array(z.object({ q: z.string(), a: z.string() })),
    posts: z.array(z.string()).default([]),
  }),
});

const blog = defineCollection({
  loader: glob({ pattern: '*.md', base: './src/content/blog' }),
  schema: z.object({
    title: z.string(),
    seoTitle: z.string().max(62).optional(),
    description: z.string().min(70).max(165),
    date: z.coerce.date(),
    updated: z.coerce.date().optional(),
    kind: z.enum(['News', 'Guide', 'How it works']),
    scene,
    feature: z.string().optional(),
  }),
});

const og = defineCollection({
  loader: glob({ pattern: '**/*.mdx', base: './src/content/og', generateId: ({ entry }) => entry.replace(/\.mdx$/, '') }),
  schema: z.object({ title: z.string(), description: z.string(), icon: z.string().optional() }),
});

export const collections = { features, blog, og };
