---
title: Is it safe to upload documents to ChatGPT? What happens to them
seoTitle: Is it safe to upload documents to ChatGPT?
description: What OpenAI keeps when you upload a file, how to turn off training, how to really delete it, and which documents to leave out. With links to the rules.
date: 2026-12-24
kind: Guide
art: leak
next: [on-device-ai-vs-cloud-ai, what-is-rag, ollama-on-iphone]
---

For a recipe or a manual, yes. For your lease, your payslip or a client’s contract, it depends on your settings and on what you’ve promised to whom. Here’s what happens to a file, according to OpenAI’s own help pages as of December 2026.

## What happens to it

**It’s stored.** The file goes to OpenAI’s servers and stays with your account.

**It may be used for training,** if you have a personal account and haven’t turned that off. Accounts for business and education [aren’t used for training by default](https://help.openai.com/en/articles/7730893-data-controls-faq).

**Deleting the chat may not delete the file.** Deleted chats are removed within 30 days, with some exceptions, such as legal obligations. But files saved to your Library [aren’t removed along with the chat](https://help.openai.com/en/articles/8983778). You have to delete those separately.

**Connected apps can keep a copy.** If you connect Google Drive or Gmail, ChatGPT [may keep a synced index of the content](https://help.openai.com/en/articles/10408842), so it can answer faster.

None of this is a scandal. It’s how a cloud service works. It just isn’t what most people picture when they drop a PDF into a chat.

## Four settings to change first

1. **Turn off training.** Settings, then Data Controls, then “Improve the model for everyone”. This covers new chats. If you send feedback on an answer, that conversation can still be used.
2. **Use a Temporary Chat for anything personal.** It isn’t used for training and is kept for up to 30 days.
3. **Clear out your Library** now and then.
4. **Look at your connected apps** and remove what you don’t use.

## What to leave out

- **Other people’s secrets.** Client contracts, employee records, a friend’s medical letter. You may not have the right to share those at all.
- **Anything with a full identity on it:** passports, tax returns, payslips. Name, address, birthday and signature on one page is all an identity thief needs.
- **Passwords, and codes to recover an account.**

If you need help with such a document, cover the names first, or paste only the clause you’re asking about. “What does this paragraph mean?” works fine without your address.

## Or don’t send it

Many questions about a document don’t need a giant model. *When does it end? How much is it? What’s the notice period?* That’s finding and reading, and [a model on your phone](/blog/what-is-on-device-ai/) can do it.

This is what we’re building AI Thing for. It reads your documents on your iPhone, answers with the page it used, and works in airplane mode. [See how it handles paperwork](/use-cases/paperwork/).

It isn’t as clever as ChatGPT. So we suggest using both: the big model for things you’d say out loud on a train, and the small one for things you wouldn’t. In AI Thing you can connect ChatGPT too, and when you attach something, you see what’s about to be sent before it goes. [How that works](/models/).
