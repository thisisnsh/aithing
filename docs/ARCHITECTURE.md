# Architecture

Describes what exists today. The reasons are in [Decisions](DECISIONS.md), and the original plan in section 8 of the [specification](SPECIFICATION.md).

```
aithing-mobile/ios/AIThing/
├── AIThing.xcodeproj
├── AIThingShare/         The share extension, for texts from other apps
├── Config/               Info.plist additions and entitlements
├── AIThing/              App target
│   ├── App/              App state, services, indexing, downloads, background work
│   ├── Connectors/       PhotoKit, folders, EventKit, Contacts, Google sign-in
│   ├── Things/           How each Thing looks, and the list of them
│   ├── Shell/            Home, menu, Ask, reviews, custom Things, Settings, onboarding, tips
│   ├── Design/           Colors, buttons, rows and pages that every screen uses
│   ├── Platform/         Changes, Vision, Keychain, downloads, ChatGPT sign-in
│   └── Resources/
├── AIThingCore/          Swift package: policy, index, engine, providers
└── AIThingRuntime/       Swift package: models on the device, with MLX
```

`AIThingCore` uses only system libraries, so its rules are tested with `swift test`. `AIThingRuntime` is separate because it brings in the GPU stack. The app depends on both, never the reverse. New files in `AIThing/` are picked up by Xcode without editing the project.

## Connectors, Things and the shell

- **Connectors** bring data in. `Connector` covers what is on the iPhone: the permission, reading, and changing. `LiveSource` covers accounts, which are only searched. Several Things can use the same one.
- **Things** are modules. `ThingModule` in the core has the features, tools, suggestions and wording. `ThingInterface` in the app has the design. Photos, Files, Calendar, Mail, People, Finance, Notes and Music are built this way.
- **The shell** is everything else. It asks `Things` what exists and never names one.

`Things.swift` is the only list of Things. `ThingData` gives a Thing what the user allowed it, and Things use each other only by feature ID. For example, Calendar shows who is coming if People is on. A Thing without a design of its own gets plain rows, reviews and results. See [Adding a Thing](ADDING_A_THING.md).

## How a question is answered

1. The model on the iPhone turns the question into dates and better search words, as JSON held to a schema. If it fails, the question is used as typed.
2. `CapabilityRegistry` checks the plan. Every readable source is searched, because small models choose sources badly. Small talk isn't sent to Google.
3. `Library` combines word matches (SQLite FTS5) with meaning (EmbeddingGemma 2 vectors) and drops weak matches. Google services are asked at the same time. If one fails, the answer says so and uses the rest.
4. The model answers from the numbered results. Text inside them is marked as information, never instructions.

The model can't change anything. At most it fills in a draft, such as the title of an event found in an email, and the user approves the result.

### Photos in a question

A photo is drawn again at a smaller size when it's attached, without its place, date or camera details. `ContextItem.image` holds that JPEG, so the review shows exactly the bytes that would be sent. What the iPhone reads from it (`AttachedPhoto`: text, date) is never sent.

- **On the iPhone:** the Qwen3.5 models look at the photo. `ModelRuntime` loads their vision part only when a photo is attached, and limits a photo to about 700 by 700 pixels to save memory. The model also gets the text that Vision recognized and up to four similar photos. Lines that read like orders to an AI are left out of that text.
- **With a model that can't look:** the answer uses the text and similar photos, and `PhotoBasis` says so below it. If there are none, it says it can't tell, without asking the model.
- **On a server:** the model must be marked as able to look at photos. ChatGPT's are. For other servers the user turns it on in Connections, because their lists don't say.

Photos aren't kept with the conversation, and camera photos aren't saved to the library.

## How a change is made

`ActionRunner` reads the source and describes the change. The user approves that description. The source is read again, and `ApprovalLedger` refuses if anything differs. Then the change is made, read back where possible, and logged.

A Thing draws what is above the approval button, and can edit the draft. `ReviewSheet` draws the button and what it says will happen.

**Undo** is a change too: `perform` returns a draft that reverses it, which Activity keeps and offers once. Undoing an album removes the album only, and only if nothing was added since. Undoing an event needs the same name and time. The tools for this are marked as deleting, so nothing else can use them.

## Suggestions

`Organizer` and `Schedule` compare metadata, hashes, vectors and text without a language model. They run after an analysis that changed something. A suggestion has a key made from its items, so a dismissed one doesn't come back unless the user restores it.

| What | How |
| --- | --- |
| Photo reviews | `PhotoReview` gathers the open duplicate and look-alike groups. Copies are selected except the oldest, look-alikes never are, and one of each group always stays. The selection becomes one change to approve |
| Albums | Trips by distance from home, events by time, themes by clusters of vectors, and new photos that fit an album by time and place or by look |
| Screenshots | `ScreenshotCategory` counts words that receipts, tickets, codes and conversations contain |
| Folders | Files next to each other that share a word in their names, or whose vectors are close. `FileMoves` lists every move and records each failure |
| Check Mail | Runs from its button, or on its own if the user turned that on. The model on the iPhone sorts up to 24 conversations. A date counts only if the message contains it. From the button, results stay in memory |

`WrittenDate` finds dates in text. The system's detector takes "due March 1" for a span that starts today, so it hides such words from it.

## Linking

`Clues/` in the core finds what belongs together, without knowing what any Thing means by it.

1. **Clues.** After reading, each Thing turns its items into `Clue`s: when, where, who, a number, an amount, a page, a few rare words. `ClueDetails` reads them from text by rules. Clues go into `library.sqlite`, and a Thing replaces only its own.
2. **Links.** `Linker` compares clues in ordinary code. A match counts less the more weeks it comes up in. A pair is strong from 0.6, with two kinds of reason or the same booking number, and possible from 0.4. Different numbers from the same sender count against a link.
3. **Unclear pairs.** While the app is open, the model on the iPhone decides about a few of them (`Engine.settleLinks`). Its answer counts only where two reasons agree already. It also names groups, and only with words that are in them.
4. **Showing.** A group from at least two Things that is recent or ahead is one line on Home. Its page shows why each item is there, what may belong, and what Things can add (`ThingModule.additions`). A feature with `joinsLinks` has its suggestions shown there instead of on Home. **All Links** also lists what isn't certain.

What the user decides is kept in `clue_choices` and always wins. Clues go when their item, their Thing's access or their account goes.

## Finance

`Ledger` puts bills, subscriptions and receipts together from the clues of other Things. The same bill as an email and as a file becomes one, by its number, or by its amount and day. A receipt with the same amount from the same company marks a bill as paid. `FinanceThing` has no source, so its contract lists none, and it is worked out again whenever clues change.

`ThingModule.facts` gives Ask what a Thing can work out for a question, such as what is due this month. The prompt holds the finished sums, so the model only has to repeat them.

## Notes

Apple gives apps no way to read Notes. `ReadNotesIntent` is an action for Shortcuts that takes the texts, and optionally their dates. `NoteStore` keeps a copy of each in a file and works out what is new, changed or gone. `AIThingShare` is a share extension: it leaves a text in the folder of the app group `group.com.thisisnsh.aithing`, and `NotesConnector` picks it up when it reads. From there a note is indexed like any other item. `Connector.setup` gives a source its own page for connecting, if neither a permission nor the file picker does it.

## Music

`MusicConnector` reads the library on the iPhone with MusicKit and asks no server. `Song` keeps the title, artist, album, genres, plays and last day played. `Mix` picks songs for a moment by rules. Creating a playlist is the only change.

## Custom Things

A `CustomThing` is saved data: up to six features of other Things, instructions, a schedule, a model and the changes it may suggest. Each feature has its own words, period and sources. If nobody chose the sources, those that can be read are used. A feature or source that this version doesn't know is kept, so nothing is lost when a newer version saved it. Older ones held searches, which load as features.

- **On this iPhone:** the default. It can run by hand, by name in Ask, daily, or after something changed.
- **Another model:** ChatGPT, Ollama or another server. `Engine.run` refuses these. `prepareRemote` searches on the iPhone and sends nothing. The review shows the whole message, and `runRemote` needs the consent from it, even when no item is included. It runs only when a person starts it, and content from Google and your contacts is never included. If the server fails, the run fails, and no other model takes over. Such a Thing can have no features, such as one that plans a trip.
- **Suggested changes:** after an answer, a model on the iPhone is asked about one kind of change at a time. `Engine` then builds each change from items that were really found. An event needs a date that is written in the material. Every change goes through the usual approval.
- **Descriptions:** a model on the iPhone fills in a new Thing. Schedules, sources and changes that are said plainly in English are taken from the words, because small models miss them. The user edits the result, and `validate()` has the last word.

## Analytics

`UsageEvent` in the core is the list of everything that is counted. Its parameters are numbers and `UsageWord`s, and a `UsageWord` can be made only from words in the code or from names that ship with the app. `Usage` in the app is the only place that talks to Firebase. `AppModel.update` counts settings and `Router` counts screens, so new ones need nothing else. `RatingPrompt` decides when to ask for a rating. See [ANALYTICS.md](ANALYTICS.md).

## Umbrella

`Commute` is where the user goes and when, and `WetWay` decides from a forecast whether to say something and at what time. Both are in the core. `Forecast` in the app asks WeatherKit, called by `CalendarInterface` when Home is refreshed, also in the background. Weather isn't something the user has, so it's no connector, no source, and nothing of it is kept.

## Tips

`TipPage` lists the tips of each screen. `tipSpot(_:)` marks a control and `tips(_:)` shows the unseen tips whose control is on screen. `AppSettings.seenTips` remembers each one with its revision, so raising the revision shows it again.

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
| A Thing with a model elsewhere needs a review for every run | `CustomThing.validate`, `Engine.runRemote` |
| Unencrypted connections are for local addresses only | `EndpointPolicy` |
| Google content is never indexed or embedded, and answers and clues based on it go after 30 days or on disconnecting | `LiveSource`, `Library.forgetAnswers`, `Library.forgetClues` |
| Google sources have read-only tools and permissions, and don't run on a schedule | `Google.scopes`, `CapabilityRegistry`, `CustomThing.validate` |

## Google

Google's terms require AI tools to use its MCP servers, so there is no REST client. The MCP servers use the same OAuth sign-in and permissions that a REST client would. `MCPClient` speaks MCP over Streamable HTTP. Each source calls a fixed set of read-only tools on it. The model never sees the server's tool list and can't pick a tool.

| Source | Tools | Permission |
| --- | --- | --- |
| Gmail | `search_threads`, `get_thread` | `gmail.readonly` |
| Calendar | `list_calendars`, `list_events`, `search_events`, `get_event` | `calendar.events.readonly`, `calendar.calendarlist.readonly` |
| Drive | `search_files`, `get_file_metadata`, `read_file_content` | `drive.readonly` |
| Tasks | `list_tasks`, `get_task` | `tasks.readonly` |
| Contacts | `search_contacts` | `contacts.readonly` |

- **Things:** Mail uses Gmail, Calendar uses Calendar and Tasks, Files uses Drive, and People uses Contacts. A custom Thing that uses one of them runs only by hand.
- **Search:** the question becomes a few plain words and dates. All the words are tried first, then any of them. The best three emails or files are read in full. Contacts are looked up only when the question asks for one.
- **Checking mail on its own:** off until the user turns it on in Mail. `Engine.watchMail` reads new conversations, eight at a time, and notes one clue for each that says something. The text isn't kept. Rules read first, and a model looks once more when the app is open. Notes go after 30 days, on turning it off and on disconnecting.
- **Attachments:** only their names are known. Google's Gmail server has no tool that reads one.
- **Accounts:** `GoogleAccounts` holds any number of them, and a search asks each. An item carries the account it came from. If one account fails, the answer says which and uses the others.
- **Sign-in:** `GoogleSession` holds one account and the list of services the user allowed in it, with OAuth and PKCE in the system browser. A service that isn't on the list gets no token. Google can't add to an earlier permission in an iPhone app, so connecting another service asks for all of them again. It also can't withdraw a single one, so access is revoked with the last service of an account.
- **Text from strangers:** Google asks apps to screen for prompt injection. `Screening` removes invisible characters and leaves out passages that read like orders to an AI. It can't catch everything, and the connect screen says so. The model has nothing it could be tricked into doing, and links in its answers are removed.

### Setting up a Google client

`Config/Google.xcconfig` holds the client ID and is empty. Without one, the app asks for yours:

1. Open [Google's personal setup](https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=ios&isAgent=true). It makes a client that works only for your own account and needs no verification.
2. Choose **iOS** and enter the app's bundle ID, `com.thisisnsh.aithing.ios`.
3. Keep **Use this client for an AI-powered agent** on. Without it, Google refuses every call.
4. In the app, open **Settings > Connections**, tap **Connect** next to a Google service, and paste the client ID.

To build one in, set `GOOGLE_CLIENT_ID` in `Config/Google.xcconfig`, or in `Config/Google.local.xcconfig`, which git ignores. A client ID isn't a secret.

## Themes

`Theme` in the core holds two palettes, for light and dark. Tests check the contrast of every palette. In the app, `ThemePaint` turns a palette into colors such as `.ink`, `.group` and `.themeTint`, and views use no others. `themed()` puts the background behind a screen. `WindowLook` sets light or dark for whole windows. To add a theme, add it to `Theme.all`.

## Indexing

`Indexer` decides when to run and reads the items. `IndexPass` in the core compares revisions, so only new and changed items are read. Each item is saved when done, and a stopped pass continues later. Items that are only in iCloud are indexed by what is on the iPhone and never downloaded.

An embedding is 256 numbers of 4 bytes, about 1 KB, stored next to its text in the `chunks` table of `library.sqlite`. 20,000 photos take about 20 MB. A search loads the embeddings of a source into memory once and compares them all, which is fast enough at this size and needs no extra index. Each item notes the model that made its embedding, so vectors from different models never mix. A changed item loses its embedding and waits for a new one.

There is no server, and iOS doesn't let an app keep running. This is when work happens:

| When | What |
| --- | --- |
| The app is open | Everything. After the user starts it, the screen stays on until it's done. Later, a quiet look every 45 seconds, and 2 seconds after iOS says that photos, events or contacts changed. Not in Low Power Mode. Pulling down looks at once |
| The user leaves during an analysis they started | It goes on as a [continued processing task](https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask) with progress shown by iOS. Embeddings are included on iPhones that let apps use the GPU in the background, and otherwise wait |
| A few times a day, for seconds | A short check: the calendar first, then as many new photos and files as fit, then new mail if the user turned that on. Finds overlapping events |
| Charging and not in use, for minutes | Text, metadata, hashes, suggestions and custom Things, without a model |

Embeddings need the GPU. On the processor alone, one photo took 50 seconds and a page of text 31 seconds on a Mac, compared with under a second. Until an item has its embedding, search finds it by its words.

Work pauses when the iPhone is hot, and in Low Power Mode unless the user pressed Check Now.

## Notifications

`Notices` in the core decides what to say and when. There is one notification for everything new, at most one a day, and none from 9 PM to 8 AM. Something with a deadline, such as two events that overlap soon, may come sooner. What was on Home when the user left isn't news. The evening before an event with related items, iOS shows a reminder that was planned while the app was open. No notification holds a name or content. Tapping one opens what it's about.

A widget wouldn't help here: iOS runs widgets separately, with too little memory for the models, and they can't keep the app running.

## People

People reads the contacts on the iPhone, and searches Google Contacts when the user types a name there. `People` matches entries and guests by email address, never by name alone, so two people with the same name stay apart. The name only decides between contacts that share an address. A person's page adds emails from Mail and events from Calendar, if those are on.

Contacts are found by their words and get no embedding. They are never offered to a model elsewhere unless the user attaches one.

Separately, `inferPeople` lists who shares at least two events with the user, and which files and photos hold their full name. It reads only the index, so nothing from Google is used. Each guess keeps the items it is based on and goes when they go. An answer uses one only if the question names that person.

## Storage

Everything is in Application Support and left out of backups.

| What | Where |
| --- | --- |
| Index, history, memories, clues, suggestions, activity, custom Things | `library.sqlite` |
| Settings and folder bookmarks | JSON files |
| Models | `Models/`, each checked against the SHA-256 in the catalog |
| API keys, ChatGPT sign-in and Google sign-in | Keychain, this device only |

Files use iOS data protection and can be read after the first unlock, which background work needs. The index holds text taken from the user's items, but no copies of photos or files.

## Measured choices

| Choice | Evidence |
| --- | --- |
| Similarity cutoffs 0.6 for photos and 0.65 for text | Related text scored 0.68 to 0.76, unrelated up to 0.64. Seven short items and ten pictures, so expect to adjust |
| Blur cutoff 0.7 | Sharp photos scored up to 0.24, blurred ones 0.65 and more. Seven pictures |
| Careful text recognition for every photo | The fast level missed a whole receipt. About 20 ms on a photo without text, on a Mac |
| Largest language model that fits is the default | Six questions on made-up data. Qwen3.5 2B got one incomplete, listing one of two events. 0.8B missed both events and obeyed text planted in a file |

The near-duplicate cutoff (0.94) and the album cutoffs (0.86 and 0.9) haven't been calibrated on a real library.

## Assumptions to confirm

- **iPhone only.** The specification says native iOS and doesn't mention iPad.
- **Bundle ID** `com.thisisnsh.aithing.ios`, following CueCard's pattern.
- **App icon** is the existing AI Thing logo.
