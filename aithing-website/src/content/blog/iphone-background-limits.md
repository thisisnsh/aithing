---
title: Why your iPhone’s AI does its best work while charging
seoTitle: What an AI app can do in the background on iOS
description: iOS doesn’t let apps run whenever they like. What an on-device AI app can really do in the background, and how AI Thing plans around the limits.
date: 2026-12-24
kind: Inside AI Thing
art: moon
next: [small-model-big-library, which-iphones-can-run-local-ai, prompt-injection-no-hands]
---

An app with a server can work while you sleep. An app that keeps everything on your phone has to ask iOS for permission to run, and iOS is strict about it. That’s good for your battery. It also shapes what private AI can promise.

## Three chances to work

| When | How long | What AI Thing does |
| --- | --- | --- |
| You start an analysis, then leave | Until it’s done, with progress shown by iOS | Continues what you started |
| A few times a day | Seconds | Checks the calendar first, then new photos and files |
| Charging and not in use | Minutes | Reads text, looks for copies, prepares suggestions, gathers items for Things you made |

The first one is fairly new. Since iOS 26, an app can [finish a long task in the background](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados) if you started it. It can’t start one behind your back.

## The heavy part needs the GPU

Understanding a photo by its meaning takes serious computing. We measured it on a Mac: under a second per photo with the graphics processor, and 50 seconds without. In the background, only some iPhones let an app use the GPU at all.

So AI Thing splits the work. (Which iPhones have the memory for it is [another story](/blog/which-iphones-can-run-local-ai/).) The light part, such as reading text and spotting copies, happens whenever there’s a chance. The heavy part happens while you’re in the app, or in an analysis you started. Until a photo has been through both, you can still find it by the words in it.

## Rules we added ourselves

- **No language model runs in the background.** Tools you made and scheduled can gather what’s new, and the written part waits until you run them with the app open.
- **It pauses when the phone is hot,** and in Low Power Mode unless you pressed Check Now.
- **At most one notification a day, usually.** Something urgent, such as two events about to overlap, may come sooner. Nothing at night, and never with names or content on your lock screen.

## What this means for you

Things that run “daily” don’t run at 8:00 sharp. iOS picks the moment, and it picks a better one if your phone is charging. Plug it in overnight, and there’s more waiting for you in the morning.
