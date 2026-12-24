---
title: Which iPhones can run AI models? Look at the memory
seoTitle: Which iPhones can run local AI models? RAM by model
description: Memory decides which AI models an iPhone can run. The RAM of every iPhone since the 12, what fits in it, and why your app only gets a part of it.
date: 2026-12-24
kind: Guide
art: bars
next: [how-an-llm-fits-on-a-phone, why-local-ai-speed-is-about-memory, open-models-explained]
---

Storage decides if a model fits *on* your iPhone. Memory decides if it can *run*. A model has to be loaded into memory before it can say a word, and Apple doesn’t print that number on the box.

It can be read out of Apple’s developer tools, though. These are the figures that reporters found there.

## Memory by iPhone

| iPhone | Memory | What fits comfortably |
| --- | --- | --- |
| 12, 12 mini, 13, 13 mini | 4 GB | A model of up to 1B |
| 12 Pro, 13 Pro (and Max) | 6 GB | 1B, perhaps 2B |
| 14, 14 Plus, 14 Pro (and Max) | 6 GB | 1B, perhaps 2B |
| 15, 15 Plus | 6 GB | 1B, perhaps 2B |
| 15 Pro (and Max) | 8 GB | 2B |
| 16, all models | 8 GB | 2B |
| 17, 17e | 8 GB | 2B |
| iPhone Air, 17 Pro (and Max) | 12 GB | 4B |
| 18 Pro (and Max) | 12 GB | 4B |

*Memory as reported by MacRumors: [12 and 13](https://www.macrumors.com/2021/09/15/how-much-ram-in-iphone-13/), [15](https://www.macrumors.com/2023/09/12/iphone-15-pro-models-have-8gb-ram), [16](https://www.macrumors.com/2024/09/09/all-iphone-16-models-have-8gb-ram/), [17 and Air](https://www.macrumors.com/2025/09/09/iphone-17-pro-iphone-air-ram-amounts/), [18 Pro](https://www.macrumors.com/2026/09/09/iphone-18-pro-and-pro-max-ram/). The last column is our estimate for models at 4 bits. We haven’t tested every phone.*

## Why 8 GB doesn’t mean 8 GB

iOS shares memory between everything that’s running, and no app gets all of it. The limit depends on the phone and on what else is going on. If an app goes over it, iOS closes the app without asking.

So a sensible app checks how much it’s allowed to use at that moment, and leaves some room. AI Thing suggests the largest model that would need no more than two thirds of what’s available, and doesn’t suggest the 4B model on its own at all. You can still pick it.

## What a model needs

At 4 bits, count [a little over half a gigabyte per billion parameters](/blog/how-an-llm-fits-on-a-phone/), and then some for the conversation itself. In AI Thing:

| Model | Download | Memory while it runs (estimate) |
| --- | --- | --- |
| EmbeddingGemma 2, for search | 1.13 GB | 0.9 GB |
| Qwen3.5 0.8B | 0.65 GB | 0.9 GB |
| Qwen3.5 2B | 1.74 GB | 2 GB |
| Qwen3.5 4B | 3.05 GB | 3.5 GB |

[The Models page](/models/) shows them drawn to scale.

## Is it worth a new phone?

Probably not for this alone. Search by meaning needs less memory than writing, and it’s the part that finds your lease. A small model on an older phone can still tell you what’s in it.

If you’re buying one anyway and care about local AI, more memory will do more for you than a slightly faster chip. It decides which models you can run at all, and [its speed decides how fast they write](/blog/why-local-ai-speed-is-about-memory/).

AI Thing itself needs iOS 26. [What you need to build it today](https://github.com/thisisnsh/aithing#build-it).
