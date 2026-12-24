# AI Thing

**Private & Local Intelligence.**

AI Thing is being rebuilt as an iPhone app that helps you search, understand and organize what you already have: photos, files, calendar and mail. It's local-first. Models run on your iPhone by default, and there's no AI Thing account or server.

> [!NOTE]
> **In testing.** The iOS app is built but not released. Gmail and Google Calendar are turned off, and ChatGPT sign-in is in beta. See [milestones](docs/MILESTONES.md) for what has and hasn't been tested.

## What it does

- **Search** your photos, documents and calendar in plain words. Text inside photos, screenshots and scans counts too.
- **Ask** questions and get answers from a model on your iPhone, with the items they came from.
- **Organize** duplicates, blurry photos, trips, vague file names, calendar conflicts and dates found in documents. Every change is shown first and needs your approval.
- **Make your own Things**: saved searches with instructions, run by hand or when iOS allows.
- **Use other models if you want to**: Ollama, servers that follow the OpenAI format, or your ChatGPT plan. They only get what you type, and attachments you approve.

## Repository

| Folder | What it is |
| --- | --- |
| [`aithing-mobile/ios`](aithing-mobile/ios) | The iOS app |
| [`docs`](docs) | Specification, architecture, milestones and requirement status |
| [`aithing-website`](aithing-website) | Website and docs for [aithing.dev](https://aithing.dev) |
| [`aithing-og`](aithing-og) | The original macOS app |

## Building

You need a Mac with Xcode 27 or later and its Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`). The app needs iOS 26. The first build takes several minutes, because it compiles MLX.

```bash
open aithing-mobile/ios/AIThing/AIThing.xcodeproj
```

To run on an iPhone, choose your own team under Signing & Capabilities. Models don't run in the simulator, where search matches words only.

Run the core tests without a simulator:

```bash
cd aithing-mobile/ios/AIThing/AIThingCore
swift test
```

Run the model tests on a Mac. They need the models from the [catalog](aithing-mobile/ios/AIThing/AIThingCore/Sources/AIThingCore/Resources/catalog.json) in one folder, and are skipped without them:

```bash
cd aithing-mobile/ios/AIThing/AIThingRuntime
TEST_RUNNER_AITHING_MODELS=/path/to/models xcodebuild test -scheme AIThingRuntime \
  -configuration Release ENABLE_TESTABILITY=YES ONLY_ACTIVE_ARCH=YES -destination platform=macOS
```

Use the Release configuration. Unoptimized, one answer takes over 30 seconds.

## Contributing

AI Thing isn't accepting code contributions right now. Bug reports and ideas are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Support

Email **[help@aithing.dev](mailto:help@aithing.dev)** or [open an issue](https://github.com/thisisnsh/aithing/issues/new).

## License

AI Thing is licensed under the [GNU General Public License v3.0](LICENSE). The original macOS app in `aithing-og` keeps its [MIT license](aithing-og/LICENSE).
