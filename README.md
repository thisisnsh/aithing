# AI Thing

**Private & Local Intelligence.**

AI Thing is being rebuilt as an iPhone app that helps you search, understand and organize what you already have: photos, files, calendar and mail. It's local-first. Models run on your iPhone by default, and there's no AI Thing account or server.

> [!NOTE]
> **In development.** The current build has the app shell, permissions and safety rules. It can't search, organize or answer questions yet. See [milestones](docs/MILESTONES.md) for progress.

## Repository

| Folder | What it is |
| --- | --- |
| [`aithing-mobile/ios`](aithing-mobile/ios) | The iOS app |
| [`docs`](docs) | Specification, architecture, milestones and requirement status |
| [`aithing-website`](aithing-website) | Website and docs for [aithing.dev](https://aithing.dev) |
| [`aithing-og`](aithing-og) | The original macOS app |

## Building

You need a Mac with Xcode 27 or later. The app targets iOS 26 for now. The final minimum will be set after testing on real devices.

```bash
open aithing-mobile/ios/AIThing/AIThing.xcodeproj
```

To run on an iPhone, choose your own team under Signing & Capabilities.

Run the core tests without a simulator:

```bash
cd aithing-mobile/ios/AIThing/AIThingCore
swift test
```

## Contributing

AI Thing isn't accepting code contributions right now. Bug reports and ideas are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Support

Email **[help@aithing.dev](mailto:help@aithing.dev)** or [open an issue](https://github.com/thisisnsh/aithing/issues/new).

## License

AI Thing is licensed under the [GNU General Public License v3.0](LICENSE). The original macOS app in `aithing-og` keeps its [MIT license](aithing-og/LICENSE).
