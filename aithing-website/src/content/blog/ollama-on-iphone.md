---
title: How to use Ollama from your iPhone
seoTitle: How to use Ollama on your phone step by step
description: Run a large open model on your Mac or PC and talk to it from your phone over Wi-Fi. The setup for Ollama, how to keep it safe and what to do if it fails.
date: 2026-12-24
kind: Guide
art: house
next: [open-models-explained, which-iphones-can-run-local-ai, is-it-safe-to-upload-documents-to-chatgpt]
---

Your computer has more memory than your phone, so it can run a bigger model. Your phone is in your hand. With Ollama, you can have both: the model runs on the computer, and you talk to it from the sofa. Nothing leaves your home.

## 1. Get Ollama and a model

Install [Ollama](https://ollama.com) on a Mac, a PC or a Linux machine. Then choose a model from [its library](https://ollama.com/library) and get it in Terminal:

```bash
ollama pull name-of-the-model
```

As a rule, pick one whose download is smaller than about half of your computer’s memory. [Why that is](/blog/how-an-llm-fits-on-a-phone/).

## 2. Let it answer other devices

Out of the box, Ollama only listens to the computer it’s on. To let your phone in, tell it to listen on your network. On a Mac:

```bash
launchctl setenv OLLAMA_HOST "0.0.0.0:11434"
```

Then quit Ollama and open it again. On Windows, add an environment variable called `OLLAMA_HOST` with the value `0.0.0.0:11434` and restart it. Linux is covered in [Ollama’s own guide](https://docs.ollama.com/faq).

## 3. Find your computer’s address

On a Mac, this prints it:

```bash
ipconfig getifaddr en0
```

It looks like `192.168.1.20`. Your address for Ollama is that, plus the port: `http://192.168.1.20:11434`. Open it in Safari on your iPhone. If it says “Ollama is running”, you’re nearly done.

## 4. Add it to an app

Use any iPhone app that can talk to Ollama or to an “OpenAI-compatible” server. The address for the second kind ends in `/v1`.

In AI Thing, open **Settings**, then **Connections**, and choose **Ollama**. Most of it is filled in, so you only change the address. We’ve tested this against a stand-in for Ollama and not yet with many real setups, so [tell us](https://github.com/thisisnsh/aithing/issues) if yours gives you trouble.

## Keep the door closed

**Ollama has no password.** Everyone who can reach that address can use it. On your own Wi-Fi, that’s your household. So:

- **Never forward the port on your router.** If you want to use it away from home, connect with a VPN to your home network.
- **Turn it off on networks you share,** such as in a café or a dorm.

## If it doesn’t work

- **Same network?** The phone and the computer have to be on the same Wi-Fi, and not a guest network.
- **Permission?** iOS asks if an app may find devices on your local network. If you said no, change it in Settings, under Privacy & Security, then Local Network.
- **Firewall?** Your computer may be blocking it. Allow Ollama.
- **Asleep?** So is the model.
- **Address changed?** Routers hand out new ones. You can reserve one for your computer in the router’s settings.

## Is this still private?

If the computer is yours, yes. Your question goes from one of your devices to another. It’s a guest in AI Thing all the same: a model on your server gets what you type and attach, and [can’t search your phone](/models/). For questions about your own things, the small model on the iPhone does the looking.
