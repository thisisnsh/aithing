---
name: Mail
order: 4
title: The three emails that actually need you.
seoTitle: Private AI for Gmail on iPhone, read only | AI Thing
description: AI Thing checks your Gmail for bookings, deadlines and people waiting for a reply. It is read only, and your mail is read by a model on your iPhone.
lead: Tap once, and AI Thing looks through the last 30 days of Gmail for bookings, deadlines and people still waiting to hear from you. The model that reads them is on your phone.
summary: Pull bookings, deadlines and unanswered questions out of Gmail, without giving it away.
scene: city
faq:
  - q: Can it send, archive or delete email?
    a: No. It asks Google for read-only access, and the app has no tool that changes mail.
  - q: Does my email go to an AI company?
    a: No. Your search goes to Google, which already has your mail. The results come straight to your iPhone, where a model on the phone reads them. They’re never sent to ChatGPT or any other server.
  - q: Does it work with Outlook or iCloud Mail?
    a: Not yet. It works with Gmail, and you can connect several accounts.
posts: [prompt-injection-no-hands, on-device-ai-vs-cloud-ai]
---

## A short list instead of an inbox

An inbox sorts by time. You probably care more about what’s due. Check Mail turns a month of messages into a few lines: a hotel booked for January 9, a landlord waiting for an answer by the 5th, a friend who asked about Saturday.

If there’s a date in it, you can add it to your calendar. You see the event before it’s created, and the date has to appear in the message itself.

## Ask about your mail

“When does my hotel booking start?” searches your connected accounts, reads the best matches and answers with links to the messages. If you have more than one account, it says which one a message came from.

## Email is a stranger’s handwriting

Anyone can send you a message that tries to boss an AI around. So text from email is treated as information, never as an instruction, and the model that reads it has no power to do anything. [Here’s how that works](/blog/prompt-injection-no-hands/).

## Good to know

- Mail is searched live and never indexed. Answers based on it are deleted after 30 days, or when you disconnect the account.
- It can see the names of attachments, not what’s inside them.
- For now, connecting Google needs a client ID of your own, which takes a few minutes to set up. This part has been tested with recorded replies, not yet with many real accounts.
