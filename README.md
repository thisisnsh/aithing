<div align="center">

<img src="aithing-mobile/ios/AIThing/AIThing/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="96" alt="AI Thing icon">

# AI Thing

**Private & Local Intelligence for iPhone.**

Search, ask about and organize your photos, files, calendar, mail and contacts, with models that run on your phone.

[Website](https://aithing.dev) · [Status](docs/MILESTONES.md) · [Architecture](docs/ARCHITECTURE.md) · [Report a bug](https://github.com/thisisnsh/aithing/issues/new)

</div>

> [!NOTE]
> **In testing, not released yet.** You can build it from source today. [Milestones](docs/MILESTONES.md) lists what has and hasn't been tested.

## What it does

| | |
| --- | --- |
| **Search** | Find photos, documents and events by describing them. Text inside photos, screenshots and scans counts too. |
| **Ask** | Get answers from a model on your iPhone, with links to the items they came from. Attach a photo or document to ask about it. |
| **Organize** | Review duplicates and similar photos together. Get suggestions for albums, old screenshots, file names and folders, calendar conflicts, and dates found in documents or mail. |
| **People** | See who's coming to an event, find what you share with someone, and get reminded of birthdays. |
| **Make your own Things** | Combine features of the built-in Things with your own instructions, and run them by hand or when iOS allows. |

## How it treats your data

- **It stays on your iPhone by default.** There's no AI Thing account or server. The app counts which features are used and reports crashes, never with anything of yours in it, and you can turn that off.
- **Nothing changes without you.** You see the exact change first, approve it, and it's checked again before it happens.
- **Other models are optional.** You can connect Ollama, a server that follows the OpenAI format, or your ChatGPT plan (beta). They get what you type, plus attachments you've reviewed. They can't see your library.
- **Google is optional too.** Gmail, Calendar, Drive, Tasks and Contacts are read-only and searched when you ask, through Google's own servers. The results are read by the model on your iPhone and never indexed.

Models make mistakes. Answers list their sources so you can check them.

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

## In this repository

| Folder | What it is |
| --- | --- |
| [`aithing-mobile/ios`](aithing-mobile/ios) | The iPhone app |
| [`docs`](docs) | [Specification](docs/SPECIFICATION.md), [architecture](docs/ARCHITECTURE.md), [decisions](docs/DECISIONS.md), [adding a Thing](docs/ADDING_A_THING.md), [testing by hand](docs/TESTING.md), [milestones](docs/MILESTONES.md) and [requirement status](docs/REQUIREMENTS.md) |
| [`aithing-website`](aithing-website) | The website at [aithing.dev](https://aithing.dev) |
| [`aithing-og`](aithing-og) | The original macOS app and its website |

## Contributing

Bug reports and ideas are welcome. Code contributions aren't accepted right now. See [CONTRIBUTING.md](CONTRIBUTING.md).

Questions? Email [support@aithing.dev](mailto:support@aithing.dev).

## License

[GNU General Public License v3.0](LICENSE), with [an exception for Google Analytics](LICENSE-EXCEPTION.md). The original macOS app keeps its [MIT license](aithing-og/LICENSE). Each model has its own license, shown in the app.
