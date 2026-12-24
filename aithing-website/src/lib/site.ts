export const site = {
  name: 'AI Thing',
  url: 'https://aithing.dev',
  repo: 'https://github.com/thisisnsh/aithing',
  email: 'support@aithing.dev',
};

/** Pages that aren't in a collection. Their social images are made from this list.
    `topic` stands above the heading and says plainly what the page is about, for people who come from a search. */
export const pages = {
  home: { path: '/', title: 'Private super intelligence on your phone', description: 'A private AI that knows your photos, files, plans, mail and people. It runs on your phone and works offline. Free, open source and coming soon on iOS.', card: 'Private super intelligence on your phone, for you.', art: 'heart' },
  why: { path: '/private-super-intelligence/', title: 'What is private super intelligence', description: 'An AI that knows one person’s life, runs on that person’s own phone and tells nobody. What private super intelligence means and how to spot a fake.', card: 'What is private super intelligence?', art: 'key' },
  features: { path: '/features/', title: 'What private AI on your phone can do', description: 'Find any photo, name your scans, catch double bookings and see who is waiting for a reply. Seven things a private AI can do on your phone.', card: 'It knows your things. Here’s what it does with them.', topic: 'Private AI for iPhone', art: 'make' },
  uses: { path: '/use-cases/', title: 'Everyday uses for private AI on your phone', description: 'Six ordinary situations where an AI that knows your own things beats one that knows everything else. Trips, receipts, meetings, paperwork and more.', card: 'For the ordinary Tuesdays', topic: 'Everyday uses of private AI', art: 'suitcase' },
  how: { path: '/how-it-works/', title: 'How AI Thing works and what leaves your phone', description: 'What happens inside your phone when you ask a private AI a question, step by step with real numbers from the model. And exactly what leaves the phone.', card: 'Follow one question through your phone', topic: 'How AI Thing works', art: 'phone' },
  models: { path: '/models/', title: 'Run local AI models on your phone', description: 'The open AI models that run on your phone, drawn to scale. How to pick one and how to bring in Ollama, your own server or ChatGPT when you need more.', card: 'A brain that fits in your pocket', topic: 'Local AI models on iPhone', art: 'stack' },
  learn: { path: '/learn/', title: 'On-device AI explained in seven short lessons', description: 'How a phone can run AI without the internet. Seven short lessons in plain words and a glossary of tokens, embeddings, quantization, RAG and the rest.', card: 'On-device AI, explained', topic: 'On-device AI, explained', art: 'chip' },
  help: { path: '/help/', title: 'Help and common questions', description: 'Which phones work, how much space the models take, whether it works offline, how to undo a change and how to report a problem with AI Thing.', card: 'Help and common questions', art: 'ask' },
  about: { path: '/about/', title: 'Why we are building a private AI', description: 'The most useful AI is the one that knows you. That is also the last thing to hand to a company. Why AI Thing exists and the promises it has to keep.', card: 'Somebody should be on your side', topic: 'About AI Thing', art: 'house' },
  blog: { path: '/blog/', title: 'Blog about private AI and local models', description: 'Plain explanations of on-device AI, practical phone guides and honest notes from building an AI that runs on the phone instead of a server.', card: 'Notes on AI that stays home', topic: 'The AI Thing blog', art: 'waves' },
  privacy: { path: '/privacy/', title: 'Privacy policy', description: 'What AI Thing reads, what it keeps on the phone and the few cases where something is sent to Google, ChatGPT or a server you added.', card: 'What it reads, keeps and sends', topic: 'Privacy policy', art: 'key' },
} as const;

export const date = (d: Date) => d.toLocaleDateString('en-US', { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' });
export const minutes = (text = '') => Math.max(1, Math.round(text.split(/\s+/).length / 220));
