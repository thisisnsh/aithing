---
title: AI Thing is moving from Mac to iPhone
seoTitle: AI Thing is moving from the Mac to your phone
description: AI Thing started as an AI sidekick for the Mac. It has been rebuilt for the phone, with the model on the device and no account. What changed and what didn’t.
date: 2026-12-24
kind: News
art: sunrise
next: [what-is-on-device-ai, on-device-ai-vs-cloud-ai, small-model-big-library]
---

AI Thing began in 2025 as a small notch on the edge of a Mac screen. You brought your own API keys, connected agents such as Google Workspace or GitHub, and gave it work to do.

The new AI Thing is a different app with the same idea behind it: AI should help with your things without needing a copy of them. It runs on iPhone, and so does its model. We call the idea [private super intelligence](/private-super-intelligence/).

## What changed

**The model moved in.** The Mac app sent your request to a model you paid for. The iPhone app downloads [an open model](/blog/open-models-explained/) and runs it on the phone. Search and answers work in airplane mode.

**It knows where to look.** Instead of a box to paste things into, there are five Things: Photos, Files, Calendar, Mail and People. Each one does a job, and each stays off until you turn it on.

**It notices things.** You don’t have to think of a question. AI Thing tells you that two events overlap, that nine photos look alike, or that a scan could use a better name.

## What didn’t change

- **It’s free and open source.** The iPhone app is licensed under GPL-3.0, and [the code is on GitHub](https://github.com/thisisnsh/aithing).
- **You can bring other models.** Ollama, any server that follows the OpenAI format, and your ChatGPT plan can be connected.
- **You decide what is shared.** Now it’s stricter. Another model can’t search your things at all. It gets what you type and what you attach, after you’ve looked at it.

## What’s gone

There is no account. The Mac app asked you to sign in. The iPhone app has no sign-in and no server. It counts which features are used, never what is in them, and you can turn that off.

## Where it stands

The app is built and in testing. It isn’t on the App Store yet. If you have a Mac with Xcode, you can [build it and run it on your iPhone today](https://github.com/thisisnsh/aithing#build-it). Some parts have had less real use than others, and the [status page](https://github.com/thisisnsh/aithing/blob/main/docs/REQUIREMENTS.md) says which.

If you used the Mac app, [its pages are on GitHub](https://github.com/thisisnsh/aithing/tree/main/aithing-og/aithing-website).
