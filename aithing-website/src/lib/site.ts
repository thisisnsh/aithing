export const site = {
  name: 'AI Thing',
  url: 'https://aithing.dev',
  repo: 'https://github.com/thisisnsh/aithing',
  email: 'help@aithing.dev',
};

/** Pages that aren't in a collection. Their social images are made from this list. */
export const pages = {
  home: { path: '/', title: 'AI Thing: private AI for what’s on your iPhone', description: 'A free, open source iPhone app that finds, tidies and answers questions about your photos, files, calendar, mail and contacts. The AI runs on your phone.', card: 'Find anything on your iPhone. Keep it on your iPhone.', scene: 'lake' },
  features: { path: '/features/', title: 'Features: what AI Thing does on your iPhone', description: 'Clean up photos, name scans, catch overlapping events, pull dates out of mail, and ask questions across all of it. See everything AI Thing can do.', card: 'Everything AI Thing can do', scene: 'alpine' },
  how: { path: '/how-it-works/', title: 'How AI Thing works: on-device AI, explained', description: 'How a model on your iPhone searches your photos and files, answers with sources, and asks before changing anything. What is stored, and what is ever sent.', card: 'How private AI works on an iPhone', scene: 'forest' },
  models: { path: '/models/', title: 'Run AI models on your iPhone: Qwen, Gemma, Ollama', description: 'The open models AI Thing runs on an iPhone, how big they are and what each is good at. Or connect Ollama, your own server or your ChatGPT plan.', card: 'The models, and where they run', scene: 'aurora' },
  download: { path: '/download/', title: 'Get AI Thing for iPhone: free and open source', description: 'AI Thing is in testing and not on the App Store yet. Build it from source with Xcode and run it on your own iPhone with iOS 26. Here is how.', card: 'Get AI Thing for iPhone', scene: 'dawn' },
  help: { path: '/help/', title: 'Help and common questions about AI Thing', description: 'Which iPhones work, how much space the models take, whether it works offline, how to undo a change, and how to report a problem with AI Thing.', card: 'Help and common questions', scene: 'coast' },
  about: { path: '/about/', title: 'About AI Thing: why it exists and who can use it', description: 'AI Thing is a free, open source project that started on the Mac and was rebuilt for iPhone, so personal AI doesn’t need a copy of your personal life.', card: 'Personal AI without giving up your personal life', scene: 'dunes' },
  blog: { path: '/blog/', title: 'Blog: private AI, iPhone tips and how it’s built', description: 'Guides to finding and tidying things on your iPhone, and honest notes on building an AI app that runs on the phone instead of a server.', card: 'Notes on private AI', scene: 'city' },
  privacy: { path: '/privacy/', title: 'Privacy policy for AI Thing on iPhone', description: 'What AI Thing for iPhone reads, what it keeps on the phone, and the few cases where something is sent to Google, ChatGPT or a server you added.', card: 'What AI Thing reads, keeps and sends', scene: 'forest' },
} as const;

export const date = (d: Date) => d.toLocaleDateString('en-US', { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' });
export const minutes = (text = '') => Math.max(1, Math.round(text.split(/\s+/).length / 220));
