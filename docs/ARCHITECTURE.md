# Architecture

Describes what exists today. The target design is in section 8 of the [specification](SPECIFICATION.md).

```
aithing-mobile/ios/AIThing/
├── AIThing.xcodeproj
├── Config/               Info.plist additions and entitlements
├── AIThing/              App target
│   ├── App/              App state, services, indexing, downloads, background work
│   ├── Views/            SwiftUI: Home, Ask, Intelligence, shared
│   ├── Platform/         PhotoKit, EventKit, files, Vision, Keychain, sign-in
│   └── Resources/
├── AIThingCore/          Swift package: policy, index, engine, providers
└── AIThingRuntime/       Swift package: models on the device, with MLX
```

`AIThingCore` uses only system libraries, so its rules are tested with `swift test`. `AIThingRuntime` is separate because it brings in the GPU stack. The app depends on both, never the reverse. New files in `AIThing/` are picked up by Xcode without editing the project.

## How a question is answered

1. The model on the iPhone turns the question into dates and better search words, as JSON held to a schema. If it fails, the question is used as typed.
2. `CapabilityRegistry` checks the plan. Every readable source is searched, because small models choose sources badly.
3. `Library` combines word matches (SQLite FTS5) with meaning (EmbeddingGemma 2 vectors) and drops weak matches.
4. The model answers from the numbered results. Text inside them is marked as information, never instructions.

The model can't change anything. Changes come from suggestions or buttons, never from model output.

## How a change is made

`ActionRunner` reads the source and describes the change. The user approves that description. The source is read again, and `ApprovalLedger` refuses if anything differs. Then the change is made, read back where possible, and logged.

## Rules enforced in code

| Rule | Where |
| --- | --- |
| A Thing declares sources and tools, which grants it nothing | `ThingContract`, `AccessScope` |
| Only registered tools exist, and their arguments are checked | `CapabilityRegistry` |
| Plans are read-only and limited in length. One bad step rejects the plan | `validateReadPlan` |
| A change needs an approval for exactly that change, used once, before it expires | `ApprovalLedger` |
| Files stay inside the folder the user picked, and nothing is overwritten | `FileSource` |
| Questions about personal data only go to models on the device | `Engine.ask` |
| A server gets typed messages, and attachments only with consent for that text and that server | `Engine.askRemote`, `DisclosurePolicy` |
| A conversation never continues with a different provider | `Engine.askRemote`, `ChatModel` |
| Credentials, embeddings, full memory, full libraries and Google content never go off the device | `DisclosurePolicy` |
| Unencrypted connections are for local addresses only | `EndpointPolicy` |
| Google sources can't be read while their gate is closed | `SourceKind.gate`, `AccessScope` |

## Indexing

`Indexer` compares revisions, so only new and changed items are read. Each item is saved when done, and a stopped pass continues later. Items that are only in iCloud are indexed by what is on the iPhone and never downloaded.

iOS ends apps that use the GPU in the background. So background work reads text, metadata and hashes, and embeddings are made while the app is open. Work pauses when the iPhone is hot, and in Low Power Mode unless the user pressed Analyze Now.

## Storage

Everything is in Application Support and left out of backups.

| What | Where |
| --- | --- |
| Index, history, memories, suggestions, activity, custom Things | `library.sqlite` |
| Settings and folder bookmarks | JSON files |
| Models | `Models/`, each checked against the SHA-256 in the catalog |
| API keys and ChatGPT sign-in | Keychain, this device only |

Files use iOS data protection and can be read after the first unlock, which background work needs. The index holds text taken from the user's items, but no copies of photos or files.

## Measured choices

| Choice | Evidence |
| --- | --- |
| Similarity cutoffs 0.6 for photos and 0.65 for text | Related text scored 0.68 to 0.76, unrelated up to 0.64. Seven short items and ten pictures, so expect to adjust |
| Blur cutoff 0.7 | Sharp photos scored up to 0.24, blurred ones 0.65 and more. Seven pictures |
| Careful text recognition for every photo | The fast level missed a whole receipt. About 20 ms on a photo without text, on a Mac |
| Largest language model that fits is the default | Six questions on made-up data. Qwen3.5 2B got one incomplete, listing one of two events. 0.8B missed both events and obeyed text planted in a file |

The near-duplicate cutoff (0.94) hasn't been calibrated on real photo bursts.

## Assumptions to confirm

- **iPhone only.** The specification says native iOS and doesn't mention iPad.
- **Bundle ID** `com.thisisnsh.aithing.ios`, following CueCard's pattern.
- **App icon** is the existing AI Thing logo.
