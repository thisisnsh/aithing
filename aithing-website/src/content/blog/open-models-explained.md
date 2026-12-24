---
title: Open models, open weights, open source. What’s the difference?
seoTitle: Open-weight vs open-source AI models, explained
description: Open models are why a private AI can exist at all. What you get when a lab opens one, what stays secret, and how to read a name like Qwen3.5-2B-4bit.
date: 2026-12-24
kind: Explained
art: open
next: [how-an-llm-fits-on-a-phone, ollama-on-iphone, which-iphones-can-run-local-ai]
---

A private AI needs a model you can keep. If the only way to use one is to send it your questions, there’s nothing private about it. So everything on this site depends on something the labs didn’t have to do: some of them give their models away.

## What “open” can mean

**Closed.** You can use the model through the company’s app or service. The file never leaves the building. The models behind ChatGPT, Claude and Gemini work this way.

**Open weights.** You can download the finished model and run it yourself. The weights are the numbers inside it. How they came to be, such as the data and the recipe, is mostly kept secret. Most models people call “open source” are this.

**Open source, by the strict definition.** You also get the training code, and enough information about the data to build something like it. The Open Source Initiative [wrote that definition](https://opensource.org/ai/open-source-ai-definition), and few well-known models meet it. Even this one is disputed: [critics say](https://www.schneier.com/?p=69572) it should require the data itself.

It’s like bread. Closed is a café. Open weights is a loaf to take home. Open source is the recipe.

## Is a loaf enough?

For privacy, yes. Once the file is on your phone, it can’t report to anyone. A model is numbers. It has no connection of its own, and it can’t start one. The *app* around it could, which is why it matters that you can read the app’s code.

For trust in what it says, less so. You can’t look up what it was trained on, or why it leans one way on a question. Labs in different countries also have different ideas of what a model shouldn’t say. For “when does my lease end”, this hardly matters. For politics and history, keep it in mind.

## Read the license

“Open” doesn’t always mean you may do as you like. Some licenses forbid certain uses or large companies. **Apache 2.0** and **MIT** are the relaxed ones: use it, change it, sell it. All four models AI Thing offers are under Apache 2.0.

## How to read a model’s name

Take **Qwen3.5-2B-4bit**.

- **Qwen3.5** is the family and its version. This one is from Alibaba Cloud. Gemma is from Google.
- **2B** is the size: about two billion numbers. More is usually smarter, and always heavier.
- **4bit** is how precisely each number is stored. [Fewer bits, smaller file](/blog/how-an-llm-fits-on-a-phone/).
- **Instruct** or **it** means it has been taught to follow requests. For chatting, you want that.
- **MLX** or **GGUF** is the file format. MLX is Apple’s, for its own chips. GGUF is common on computers, and Ollama uses it.

## Why this is good news

New open models keep coming, and they keep getting better at the same size. If the model is a file you picked, that’s an upgrade you can simply take. What your AI knows about you is stored separately, so [you change the brain and keep the memory](/models/).
