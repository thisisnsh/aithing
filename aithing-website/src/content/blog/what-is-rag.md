---
title: "What is RAG? An open-book exam for AI"
seoTitle: What is RAG? Retrieval-augmented generation, simply
description: RAG lets an AI answer from your documents by looking things up first. How it works, where it fails, and why it’s what makes small, private models useful.
date: 2026-12-24
kind: Explained
art: hay
lesson: 5
next: [small-model-big-library, embeddings-explained, is-it-safe-to-upload-documents-to-chatgpt]
---

Ask a language model when your lease ends, and it has two options. It can admit that it doesn’t know, or it can make up a date. It never read your lease, so there’s nothing else it could do.

**RAG gives it a third option: look it up first.** The letters stand for retrieval-augmented generation. In plain words, it’s an open-book exam. The model doesn’t have to know the answer. It has to find the right page and read.

## The three steps

1. **Find.** Search the documents for passages that might hold the answer, by [meaning](/blog/embeddings-explained/), by exact words, or both.
2. **Hand over.** Put the best few passages in front of the model, together with the question.
3. **Write.** The model answers from what’s in front of it, and says which passage it used.

There’s no training involved. If the document changes, the next answer changes. If you delete it, it’s gone.

## Why it matters for a small model

A model that fits on a phone knows little about the world. But understanding a paragraph is a much easier job than remembering the internet, and small models are decent at it.

So the search carries the weight. That’s how [a 1.7 GB model can answer questions about a whole phone](/blog/small-model-big-library/): it only ever reads a page or two at a time.

## Where it goes wrong

Usually in step one.

- **The right page wasn’t found.** The model then answers from the wrong one, or says it doesn’t know. The second is what you want.
- **The answer is spread out.** “How much did I spend on coffee this year?” needs every receipt. Search brings back the best few, never all of them.
- **The model misreads.** It has the correct clause in front of it and overlooks a “not”. This happens more with small models.
- **The passage lies.** Someone can plant instructions in a document, and the model may follow them. [That’s prompt injection](/blog/prompt-injection-no-hands/).

You can’t fix all of this. You can make it visible. An answer with a source you can open is worth more than a confident one without.

## Where should the documents be?

For RAG, something has to read every document and keep an index of what’s in it. If that’s a cloud service, then it has your documents, or something close to them.

It doesn’t have to be. The index can sit on your phone, next to the files it describes, and so can the model. That’s how AI Thing works. [Follow one question through it](/how-it-works/), or see what it does with [your files](/features/files/).
