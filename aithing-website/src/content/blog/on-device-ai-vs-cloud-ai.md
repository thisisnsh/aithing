---
title: On-device AI or cloud AI? What changes when the model is on your phone
seoTitle: On-device AI vs cloud AI, in plain words
description: Where an AI model runs decides who sees your data, what works offline, and how good the answers are. A plain comparison, and questions to ask any AI app.
date: 2026-12-24
kind: Guide
scene: aurora
---

When you ask an AI a question, a computer somewhere does the work. With cloud AI, it’s in a data center. With on-device AI, it’s the one in your hand. That one difference decides a lot.

## The comparison

| | Cloud AI | On-device AI |
| --- | --- | --- |
| **Who receives your question** | The company that runs the model | Nobody |
| **Works offline** | No | Yes, once the model is downloaded |
| **Quality** | The largest models there are | Small models that make more mistakes |
| **Cost** | Often a subscription | Storage and battery |
| **Speed** | Depends on your connection | Depends on your phone |
| **When it’s wrong about you** | Your data may already be elsewhere | It stayed on the phone |

Neither one wins every row.

## When the cloud is the better choice

For general knowledge, long documents, hard code or careful writing, use a big model. A model that fits on a phone has a fraction of the size and knows a fraction as much. If the question isn’t personal, sending it somewhere costs you little.

## When your phone is the better choice

Some questions are only useful with your personal life attached: your photos, your contracts, your calendar, your mail. To answer those, a cloud service needs access to all of that. A model on your phone doesn’t have to move anything.

These questions also need less brilliance than you’d think. “When does the lease end?” is hard to *find* and easy to *answer*. Good search does most of the work.

## Five questions to ask any AI app

1. **Where does the model run?** “Private” and “secure” don’t answer this. “On your device” does.
2. **Does it work in airplane mode?** This is the quickest test. Try it.
3. **What’s sent when I connect another service?** Look for a list, not a promise.
4. **Is there an account?** If an app runs on your phone, ask why it needs to know who you are.
5. **Can anyone check?** Open source code means you don’t have to take their word for it.

## How AI Thing answers them

The model runs on your iPhone, and works in airplane mode. There’s no account. The code is [open](https://github.com/thisisnsh/aithing). If you connect Google, ChatGPT or your own server, [this list](/how-it-works/#what-leaves) shows what each one gets.

You can still use a big model when you want one. It just can’t go looking through your things.
