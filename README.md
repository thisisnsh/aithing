<div align="center">

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/phone-dark.webp">
<img src="docs/images/phone-light.webp" width="100%" alt="A phone made of pixels. Photos, mail, calendars and documents drift in from both sides and dissolve into it">
</picture>

# AI Thing

**Private super intelligence on your phone, for you.**

It knows your photos, files, plans, mail and people, and puts them to work for you. It works for nobody else, and keeps what it knows to itself.

Free · Open source · No sign-in · No server · Works offline

Coming soon on iOS · [Website](https://aithing.dev) · [Status](docs/MILESTONES.md) · [Architecture](docs/ARCHITECTURE.md) · [Report a bug](https://github.com/thisisnsh/aithing/issues/new)

</div>

## The smartest AI in the world has never met you

It can explain black holes and write you a sonnet. It can't say when your lease ends. To know that, it would need a copy of your life.

We turned it around. Your life stays where it is, and the intelligence moves in. AI Thing runs open models on your iPhone, lets them read what you choose, and shows where each answer came from.

## What it does

<table>
<tr>
<td width="25%" valign="top"><img src="docs/images/photos.svg" alt=""><br><b>Photos</b><br>Find any picture by describing it, and clear out the copies.</td>
<td width="25%" valign="top"><img src="docs/images/files.svg" alt=""><br><b>Files</b><br>Find a document by what it says, and give scans real names.</td>
<td width="25%" valign="top"><img src="docs/images/calendar.svg" alt=""><br><b>Calendar</b><br>Catch two plans that collide, and walk into the rest prepared.</td>
<td width="25%" valign="top"><img src="docs/images/mail.svg" alt=""><br><b>Mail</b><br>Find the people waiting for you, and the dates that matter.</td>
</tr>
<tr>
<td width="25%" valign="top"><img src="docs/images/people.svg" alt=""><br><b>People</b><br>See what’s coming up with someone, and whose birthday is next.</td>
<td width="25%" valign="top"><img src="docs/images/ask.svg" alt=""><br><b>Ask</b><br>Ask anything about your own life, and see where the answer came from.</td>
<td width="25%" valign="top"><img src="docs/images/make.svg" alt=""><br><b>Make your own</b><br>Turn a chore into a button, by describing it.</td>
<td width="25%" valign="top"><img src="docs/images/guests.svg" alt=""><br><b>Bigger models</b><br>Invite one in for questions that aren’t about you.</td>
</tr>
</table>

It also notices: two plans that collide, nine tries at one photo, a scan with no name. Then it offers to fix it, and waits for your yes.

### Every Thing in detail

A **Thing** is a job the app does. Each one is off until you turn it on, and reads only what you allow.

| Thing | What it does | What it can change, with your approval |
| --- | --- | --- |
| **Photos** | Finds pictures by what's in them, including text. Gathers identical copies, similar shots, blurry photos and old screenshots. Suggests albums from trips, events and looks | Create albums, add to them, delete photos (they go to Recently Deleted) |
| **Files** | Reads PDF, Word (.docx), text, Markdown, CSV, JSON and RTF in the folders you pick, including scans. Suggests names and folders. Can search Google Drive | Rename and move. It can't delete or overwrite files |
| **Calendar** | Finds overlaps and free times across calendars, gathers what belongs to an event, and finds dates in documents. Also covers Reminders, Google Calendar, Google Tasks and rain on your way | Create and move events, check off reminders. Google is read-only |
| **Mail** | Finds bookings, deadlines and people waiting for a reply in Gmail | Nothing. It's read-only |
| **People** | Shows what's coming up with someone, your latest emails, birthdays and who's coming to an event | Nothing. It never edits contacts |
| **Finance** | Puts bills, subscriptions and receipts together from files, photos and mail. Sums are worked out in code, not by a model | Nothing. It never pays, and has no access to bank accounts |
| **Notes** | Searches notes you hand over with a shortcut or the share sheet, and finds dates and to-dos in them | Nothing in Notes. A date can become an event |
| **Music** | Searches the library on your iPhone and picks songs for a moment | Create playlists |
| **Your own Things** | Combine up to six features of other Things with your own instructions. Run them by hand, by name in Ask, daily, or when something changes | What you allow, such as an album, a file name or an event. Never deleting |

**Things work together.** A flight in an email, a boarding pass in your screenshots and a hotel PDF are linked by their dates, places and booking numbers, and show up as one trip.

### Things to ask

- "When does my lease end?"
- "The dog asleep on the stairs"
- "Which hotel did we book?"
- "Am I free on Thursday?"
- "Who's still waiting for me?"
- "What did the plumber charge?"

## How it works

1. **It reads ahead.** Every photo and page you let it read becomes text and 256 numbers that describe its meaning, stored in an index on your iPhone. 20,000 photos take about 20 MB, plus the text found in them.
2. **You ask.** The model on your iPhone turns the question into dates and search words.
3. **Code searches.** Word matches and matches in meaning are combined, and weak ones are dropped. If you connected Google, it's searched at the same time.
4. **The model answers** from that handful of results, with numbered sources you can tap. If nothing fits, it says so.
5. **Changes are separate.** The model can only fill in a draft. You see the exact change and approve it, the app reads the item again, and stops if anything is different. Most changes can be undone from Activity.

Duplicates, overlaps, free times and sums are found by ordinary code. Suggestions don't need a language model at all.

## What leaves your iPhone

There's no AI Thing account or server. Your things are read and searched on your iPhone, and questions about them are answered there.

| When | Who gets something | What they get |
| --- | --- | --- |
| You download a model | Hugging Face | Which files, and your IP address |
| Usage statistics are on, as they are at first | Google Analytics and Crashlytics | Which features are used, what breaks, the iPhone model, iOS version, language, rough region and a random ID. Never your questions, names or content. You can turn it off |
| You connect Google | Google | Search words, which can come from your question. Results are read only by the model on your iPhone, and never indexed or sent to another model |
| You connect ChatGPT (beta) | OpenAI | What you type to it, and attachments you've reviewed |
| You add Ollama or another server | That server | What you type to it, and attachments you've reviewed |
| You set up "Rain on your way" | Apple Weather | The place you go to, rounded to a kilometer |

ChatGPT and other servers can't search your things. A conversation stays with the model you started it with. The app never asks for your location, shows ads or recognizes faces.

## Models

Models are files you download once, from inside the app. After that they work offline.

| Model | Download | What it's for |
| --- | --- | --- |
| **EmbeddingGemma 2**, by Google | 1.13 GB | Search by meaning, in photos and text. You want this one in any case |
| **Qwen3.5 0.8B**, by Alibaba Cloud | 0.65 GB | Quick answers. It missed things in our tests that 2B found |
| **Qwen3.5 2B**, by Alibaba Cloud | 1.74 GB | The one to start with. It also looks at photos you attach |
| **Qwen3.5 4B**, by Alibaba Cloud | 3.05 GB | The largest, for iPhones with plenty of memory. We haven't run it yet |

All four are 4-bit and run with [MLX](https://github.com/ml-explore/mlx-swift-lm). Each download is checked against a known SHA-256. You can also import other MLX models of the Qwen 3.5 and Gemma 4 families from a folder.

Without any model, you can still search by exact words, find identical copies and catch overlapping events.

For questions that aren't about you, connect **Ollama**, any server that follows the **OpenAI format**, or your **ChatGPT plan** (beta).

## What it can't do well

- **Be right every time.** Small models make mistakes, so every answer shows its sources.
- **Work around the clock.** iOS decides when apps may run in the background, so nothing happens at an exact time.
- **Work equally well in every language.** Sorting screenshots and finding dates in documents rely on English words for now.
- **Read other mail services.** Only Gmail works, not Outlook or iCloud Mail.
- **Run elsewhere.** There's no iPad, Mac or Android version of this app.

Google and ChatGPT haven't been tried with real accounts yet. [Requirement status](docs/REQUIREMENTS.md) says how each part was checked.

## Build it

You need an iPhone with iOS 26, and a Mac with Xcode 27 and its Metal Toolchain.

```bash
xcodebuild -downloadComponent MetalToolchain
git clone https://github.com/thisisnsh/aithing.git
open aithing/aithing-mobile/ios/AIThing/AIThing.xcodeproj
```

1. Choose your team under **Signing & Capabilities**.
2. Run it on your iPhone. The first build takes several minutes.
3. In the app, open **Settings > Models** and get **EmbeddingGemma 2** and **Qwen3.5 2B**.

To connect a Google account, you need [your own Google client ID](docs/ARCHITECTURE.md#setting-up-a-google-client).

The simulator works too, but models don't run there, so search matches words only.

<details>
<summary><b>Run the tests</b></summary>

Core tests need no simulator or models:

```bash
cd aithing-mobile/ios/AIThing/AIThingCore
swift test
```

Model tests run on a Mac. They need the models from the [catalog](aithing-mobile/ios/AIThing/AIThingCore/Sources/AIThingCore/Resources/catalog.json) in one folder, and are skipped without them. Use the Release configuration, because unoptimized answers take over 30 seconds.

```bash
cd aithing-mobile/ios/AIThing/AIThingRuntime
TEST_RUNNER_AITHING_MODELS=/path/to/models xcodebuild test -scheme AIThingRuntime \
  -configuration Release ENABLE_TESTABILITY=YES ONLY_ACTIVE_ARCH=YES -destination platform=macOS
```

</details>

## For developers and AI agents

Read [DECISIONS.md](docs/DECISIONS.md) first. It says why things are the way they are and which choices are settled. AI agents should also read [AGENTS.md](AGENTS.md).

The app is written in Swift and SwiftUI, and lives in `aithing-mobile/ios/AIThing`:

| Part | What's in it |
| --- | --- |
| `AIThingCore` | Swift package with the rules, index, linking, Things and providers. It uses only system libraries, so it's tested without a simulator |
| `AIThingRuntime` | Swift package that runs the models with MLX |
| `AIThing/Connectors` | Where data comes from: PhotoKit, folders, EventKit, Contacts, MusicKit, Google |
| `AIThing/Things` | How each Thing looks, and `Things.swift`, the only list of them |
| `AIThing/Shell` | Everything else on screen: Home, Ask, reviews, Settings |
| `AIThingShare` | The share extension for notes |

- **Storage:** one SQLite database with full-text search (FTS5) and vectors that are compared one by one. Sign-ins and API keys are in the Keychain.
- **Things are modules.** A `ThingModule` in the core has the features, tools and suggestions, and a `ThingInterface` in the app has the design. Shared code never names a Thing. See [Adding a Thing](docs/ADDING_A_THING.md).
- **Google** is reached only through its official MCP servers, with a fixed set of read-only tools.

These rules are enforced in code, not in a prompt:

| Rule | Where |
| --- | --- |
| A change needs an approval for exactly that change, used once | `ApprovalLedger` |
| Only registered tools exist, and their arguments are checked | `CapabilityRegistry` |
| Questions about personal data go only to models on the iPhone | `Engine.ask` |
| Other models get attachments only with consent for that text and that server | `DisclosurePolicy` |
| Files stay inside the folder you picked, and nothing is overwritten | `FileSource` |
| Unencrypted connections are for local addresses only | `EndpointPolicy` |

[ARCHITECTURE.md](docs/ARCHITECTURE.md) has the full picture, [ANALYTICS.md](docs/ANALYTICS.md) lists every event that is counted, and [TESTING.md](docs/TESTING.md) is the checklist for testing by hand. The website is in [`aithing-website`](aithing-website).

## Contributing

Bug reports and ideas are welcome. Code contributions aren't accepted right now. See [CONTRIBUTING.md](CONTRIBUTING.md).

Questions? Email [support@aithing.dev](mailto:support@aithing.dev).

## License

[GNU General Public License v3.0](LICENSE), with [an exception for Google Analytics](LICENSE-EXCEPTION.md). The original macOS app keeps its [MIT license](aithing-og/LICENSE). Each model has its own license, shown in the app.
