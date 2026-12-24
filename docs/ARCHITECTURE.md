# Architecture

Describes what exists today. The target design is in section 8 of the [specification](SPECIFICATION.md).

```
aithing-mobile/ios/AIThing/
├── AIThing.xcodeproj
├── AIThing/              App target
│   ├── App/              Entry point and app state
│   ├── Views/            SwiftUI: onboarding, Home, Ask, Intelligence
│   ├── Platform/         PhotoKit, EventKit and folder access
│   └── Resources/
└── AIThingCore/          Swift package: contracts and policy
```

`AIThingCore` imports only Foundation, so its rules can be tested with `swift test` and reused on other platforms. The app depends on it, never the reverse. New files in `AIThing/` are picked up by Xcode without editing the project.

## Rules enforced in code

| Rule | Where |
| --- | --- |
| A Thing declares sources and tools, which grants it nothing | `ThingContract`, `AccessScope` |
| Only registered tools exist, and their arguments are checked | `CapabilityRegistry` |
| Plans are read-only and limited in length. One bad step rejects the plan | `validateReadPlan` |
| A change needs an approval for exactly that change, used once, before it expires | `ApprovalLedger` |
| Requests never move off the device unless the user assigned and allowed that model | `ModelRouter` |
| Personal-data embeddings stay on the device | `ModelRouter` |
| Personal context needs consent per item and per destination, self-hosted servers included | `DisclosurePolicy` |
| Credentials, embeddings, full memory, full libraries and Google content never go off the device | `DisclosurePolicy` |
| Google sources can't be read while their gate is closed | `SourceKind.gate`, `AccessScope` |

Only `ThingContract`, `ThingStatus`, `SourceAuthorization` and storage are used by the app so far. The rest is tested but has no caller until the milestones that add tools and models.

## Storage

Two JSON files in Application Support: settings and folder bookmarks. Both use complete file protection and are left out of backups. If a file can't be read, for example while the iPhone is locked, the app shows an error and doesn't overwrite it. SQLite arrives with the index in milestone 3.

## Assumptions to confirm

- **iOS 26 minimum.** Provisional. Lowering it needs changes to `safeAreaBar` and the glass button style.
- **iPhone only.** The specification says native iOS and doesn't mention iPad.
- **Bundle ID** `com.thisisnsh.aithing.ios`, following CueCard's pattern.
- **App icon** is the existing AI Thing logo.
