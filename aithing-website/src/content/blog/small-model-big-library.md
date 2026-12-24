---
title: How a 1.7 GB model answers questions about your whole phone
seoTitle: How a small on-device model answers big questions
description: A small model can’t read 20,000 photos. It doesn’t have to. How AI Thing splits a question into search and writing so it can run on an iPhone.
date: 2026-12-24
kind: Inside AI Thing
art: stack
lesson: 6
next: [prompt-injection-no-hands, embeddings-explained, why-local-ai-speed-is-about-memory]
---

The model that writes AI Thing’s answers is Qwen3.5 2B, a 1.74 GB download. That’s small. It can’t hold your photo library in its head, and it doesn’t know much about the world. So we don’t ask it to do either. This is how it still manages to know when your lease ends. (New to all this? Start with [what on-device AI is](/blog/what-is-on-device-ai/).)

## Search first, write second

When you ask “When does my lease end?”, this happens:

1. **The model rewrites the question.** It turns your words into search words and dates. It has to answer in a fixed format, so a bad reply can be spotted. If it fails, your question is used as you typed it.
2. **Plain code runs the search.** Everything you turned on is searched. We tried letting the model choose where to look, and small models choose badly.
3. **Weak matches are thrown out.** Better to find nothing than to hand the model something unrelated.
4. **The model writes the answer** from a few numbered results. Those numbers are the sources you can tap.

This pattern has a name, [retrieval-augmented generation](/blog/what-is-rag/). The model never sees most of your phone. It sees a handful of items that probably hold the answer.

## Two kinds of search at once

**Words** are matched with SQLite’s full-text search. It’s great for names, numbers and anything you’d put in quotes.

**Meaning** is matched with EmbeddingGemma 2, which turns text and pictures into 256 numbers each. Things that mean something similar get [similar numbers](/blog/embeddings-explained/). This is how “cancel the apartment” finds a page that says “notice period”.

Those numbers take about 1 KB per item, so 20,000 photos need about 20 MB. At that size there’s no need for a special database. The app loads them into memory and compares them all.

## Where to draw the line

How similar is similar enough? We measured. Related text scored between 0.68 and 0.76, and unrelated text reached 0.64, so the cutoff for text is 0.65. For photos it’s 0.6. That came from a small set of samples, so expect these numbers to move as the app meets real libraries.

## Why not use an even smaller model?

There is one: Qwen3.5 0.8B, at 0.65 GB. We asked both the same six questions about made-up data. The 2B model got one answer incomplete. The 0.8B model missed both events it should have found. It also obeyed an instruction we had hidden in a file, which is [a story of its own](/blog/prompt-injection-no-hands/).

You can still choose the small one. The app says what you’d be giving up.

## What this can’t do

One round of search means some questions don’t work well. “How much did I spend on coffee this year?” needs every receipt and exact arithmetic, and a small language model is the wrong tool for sums. If AI Thing learns to do that, the math will be done in code.

The details are in the [architecture notes](https://github.com/thisisnsh/aithing/blob/main/docs/ARCHITECTURE.md), and so is the code.
