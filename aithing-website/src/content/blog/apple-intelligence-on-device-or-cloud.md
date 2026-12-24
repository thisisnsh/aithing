---
title: Is Apple Intelligence on your iPhone or in the cloud? Both
seoTitle: Does Apple Intelligence run on device or in the cloud
description: Some Apple Intelligence requests are handled on your phone, others on Apple’s servers and some by ChatGPT. How to see which, and what each one means for you.
date: 2026-12-24
kind: Explained
art: apple
next: [on-device-ai-vs-cloud-ai, can-you-use-chatgpt-offline, what-is-on-device-ai]
---

Apple Intelligence runs in up to three places, and your iPhone picks one for you. You can find out which.

## Place one: your iPhone

Apple builds a language model small enough for the phone, with [about 3 billion parameters](https://machinelearning.apple.com/research/introducing-third-generation-of-apple-foundation-models). [According to Apple](https://www.apple.com/legal/privacy/data/en/intelligence-engine/), summaries of notifications and mail are made on the device. Nothing is sent for those.

## Place two: Apple’s servers

If a request is too much for the phone, it goes to a system Apple calls **Private Cloud Compute**. Some Writing Tools and image requests do that.

This is still the cloud, but an unusual one. [Apple says](https://security.apple.com/blog/private-cloud-compute/) your data is used only to answer the request, isn’t stored, and can’t be read by Apple. It also publishes the software running there, so that outside researchers can check. For a cloud service, that’s about as careful as it gets.

It’s still a computer that isn’t yours, and it still needs a connection.

## Place three: ChatGPT

Siri and Writing Tools can pass a question to ChatGPT, or another service you’ve connected, if you’ve turned that on. Then that company answers it, and its rules apply. [What OpenAI’s are](/blog/is-it-safe-to-upload-documents-to-chatgpt/).

## See for yourself

Your iPhone keeps a log:

1. Open **Settings**, then **Privacy & Security**.
2. Tap **Apple Intelligence Report**.
3. Choose what it covers, the last 15 minutes or the last 7 days, and tap **Export Activity**.

The file lists the requests that went to Private Cloud Compute. It’s [described here](https://support.apple.com/guide/iphone/apple-intelligence-and-privacy-iphe3f499e0e/ios), it isn’t pretty to read, and few companies offer anything like it.

Or use the quick test. Turn on airplane mode and try the feature. If it works, it’s on the phone.

## How AI Thing differs

They’re made for different jobs. Apple Intelligence is woven into the system: it rewrites your text, summarizes your notifications, makes a picture. AI Thing looks after your things. It names your scans, lines up your duplicates, finds the clause in your lease.

And there’s one difference by design: **AI Thing never decides to use a cloud.** A question about your things is answered on the phone, or not at all. If you want a bigger model, you pick it yourself, and [it only gets what you hand it](/models/).

You can use both, side by side.
