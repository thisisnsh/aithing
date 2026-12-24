export const site = {
  name: 'AI Thing',
  url: 'https://aithing.dev',
  repo: 'https://github.com/thisisnsh/aithing',
  email: 'support@aithing.dev',
};

/** Pages that aren't in a collection. Their social images are made from this list. */
export const pages = {
  home: { path: '/', title: 'AI Thing: private super intelligence for your iPhone', description: 'A private AI that knows your photos, files, plans, mail and people. It runs on your iPhone, works offline and sends us nothing. Free and open source.', card: 'Private super intelligence on your phone, for you.', art: 'heart' },
  why: { path: '/private-super-intelligence/', title: 'What is private super intelligence? A plain definition', description: 'Private super intelligence is an AI that knows one person’s life, runs on that person’s own device and tells nobody. What it means, and how to spot a fake.', card: 'What is private super intelligence?', art: 'key' },
  features: { path: '/features/', title: 'What a private AI on your iPhone can do for you', description: 'Find any photo, name your scans, catch double bookings, see who’s waiting for a reply and ask about all of it. Seven things a private AI does on your iPhone.', card: 'It knows your things. Here’s what it does with them.', art: 'make' },
  uses: { path: '/use-cases/', title: 'Private AI for trips, receipts, paperwork and more', description: 'Six ordinary situations where an AI that knows your own things beats one that knows everything else: trips, receipts, meetings, paperwork and more.', card: 'For the ordinary Tuesdays', art: 'suitcase' },
  how: { path: '/how-it-works/', title: 'How on-device AI works: follow one question', description: 'What happens inside your iPhone when you ask a private AI a question, step by step, with real numbers from the model. And exactly what leaves the phone.', card: 'Follow one question through your phone', art: 'phone' },
  models: { path: '/models/', title: 'Run local AI models on iPhone: Qwen, Gemma, Ollama', description: 'The open AI models that run on your iPhone, drawn to scale. How to pick one, and how to bring in Ollama, your own server or ChatGPT when you need more.', card: 'A brain that fits in your pocket', art: 'stack' },
  learn: { path: '/learn/', title: 'On-device AI explained: a short course and glossary', description: 'How can a phone run AI without the internet? Seven short lessons in plain words, and a glossary of tokens, embeddings, quantization, RAG and the rest.', card: 'On-device AI, explained', art: 'chip' },
  download: { path: '/download/', title: 'Get AI Thing: free, private AI for iPhone', description: 'AI Thing is free, open source and in testing. Build it with Xcode and run your own private AI on an iPhone with iOS 26. What you need, step by step.', card: 'Meet yours', art: 'open' },
  help: { path: '/help/', title: 'Help and common questions about AI Thing', description: 'Which iPhones work, how much space the models take, whether it works offline, how to undo a change, and how to report a problem with AI Thing.', card: 'Help and common questions', art: 'ask' },
  about: { path: '/about/', title: 'Why we’re building AI Thing, a private AI for one', description: 'The most useful AI is the one that knows you. That’s also the last thing to hand to a company. Why AI Thing exists, and the promises it has to keep.', card: 'Somebody should be on your side', art: 'house' },
  blog: { path: '/blog/', title: 'Blog: private AI, local models and a tidier iPhone', description: 'Plain explanations of on-device AI, practical iPhone guides, and honest notes from building an AI that runs on the phone instead of a server.', card: 'Notes on AI that stays home', art: 'waves' },
  privacy: { path: '/privacy/', title: 'Privacy policy for AI Thing on iPhone', description: 'What AI Thing for iPhone reads, what it keeps on the phone, and the few cases where something is sent to Google, ChatGPT or a server you added.', card: 'What it reads, keeps and sends', art: 'key' },
} as const;

export const date = (d: Date) => d.toLocaleDateString('en-US', { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' });
export const minutes = (text = '') => Math.max(1, Math.round(text.split(/\s+/).length / 220));
