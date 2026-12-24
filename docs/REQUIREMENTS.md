# Requirement status

Requirements are defined in the [specification](SPECIFICATION.md). Update this file with every milestone.

- **Built**: works in code and passed the check named in the notes. "By hand" means the owner still has to try it
- **Partial**: some of it works, as described
- **Not built**

How things were checked:

- **Tests**: unit tests in `AIThingCore`
- **Models**: tests with the real models on a Mac
- **Simulator**: the app run end to end on sample data, by reading its index and results
- **By hand**: compiled, but nobody has tried it yet. Screens have no automated tests

## Photos

| ID | Status | Notes |
| --- | --- | --- |
| PH-01 | Built | Full access checked in the simulator. Limited and denied by hand |
| PH-02 | Built | Simulator. Reads album names, but an album change alone doesn't refresh them |
| PH-03 | Built | Models, on ten pictures. A real library by hand |
| PH-04 | Built | By hand. Shown under an opened photo |
| PH-05 | Built | Exact copies by hash: simulator. Near-duplicates: tests, with an uncalibrated cutoff. Recent, all duplicates and all similar can each be reviewed at once: tests, screens by hand |
| PH-06 | Built | Cutoff measured on seven photos. Suggested, never preselected |
| PH-07 | Built | Tests. Sorted by the words in them, which are English. The rest land in "other". By hand on real screenshots |
| PH-08 | Built | Simulator |
| PH-09 | Built | Tests. By trip, by event, and by look. The cutoffs for look are uncalibrated on a real library |
| PH-10, PH-11 | Built | Simulator, with the album read back afterward. Adding new photos to an album they fit: tests |
| PH-12 | Built | By hand. iOS adds its own confirmation |
| PH-13 | Built | Simulator |
| PH-14 | Built | Tests |
| PH-15 | Built | Indexing never downloads. iCloud-only photos by hand |
| PH-16 | Built | Identifiers, text and vectors only |

## Files

| ID | Status | Notes |
| --- | --- | --- |
| FI-01, FI-02 | Built | Reading a saved folder: simulator. Picking one, and other file providers, by hand |
| FI-03 | Built | By hand. Files only in iCloud are listed by name |
| FI-04, FI-05 | Built | PDF, Word (.docx), text, Markdown, CSV, JSON and RTF. Older .doc files are listed as unsupported |
| FI-06 | Built | By hand. First 25 scanned pages of a document |
| FI-07, FI-08 | Built | Tests and models |
| FI-09 | Built | Exact copies: simulator. Related documents through search |
| FI-10 | Built | Tests. File names, and folders for files that share a word or a subject. Every move is listed first, and partial failures are reported. Moving by hand |
| FI-11 | Built | Simulator: rename, move, undo, name collision, and leaving the folder refused |
| FI-12 | Built | Files and photos for upcoming events. Email only when asked |
| FI-13 | Built | Simulator and tests |
| FI-14 | Partial | Learns which kinds of suggestion are welcome, not naming styles |
| FI-15 | Built | By hand |
| FI-16 | Built | There is no way to delete files |

## Links

| What | Status | Notes |
| --- | --- | --- |
| Clues from every Thing, and links between them | Built | Tests, and in the simulator with made-up events and files. The cutoffs aren't calibrated on real data |
| A group's page, **All Links**, Not Related and Add | Built | Simulator. Deciding by hand |
| The model decides about unclear pairs and finds names | Built | Tests with a pretend model. The real one by hand |
| Refreshing while the app is open | Built | Simulator: a new event joined its group about 3 seconds later. Photos and contacts by hand |

## Finance

| What | Status | Notes |
| --- | --- | --- |
| Bills, renewals and last days to return something | Built | Tests, and in the simulator with made-up papers. English words only. Real bills by hand |
| Subscriptions, and receipts by month | Built | Tests. Looks back 90 days, so yearly ones show only with a renewal notice |
| Answers with sums in Ask | Built | Tests for the sums. With a real model by hand |

## Notes

| What | Status | Notes |
| --- | --- | --- |
| Copies through the shortcut action | Built | Tests, and the action in the simulator with made-up notes. The shortcut itself, and a large Notes library, by hand |
| Copies from the share sheet | Built | Compiled only. By hand |
| Finding notes, to-dos, links and dates in them | Built | Tests, and in the simulator |

## Music

| What | Status | Notes |
| --- | --- | --- |
| Reading songs and playlists | Built | Compiled only: the simulator has no music library. By hand |
| Playlists for a moment, forgotten favorites, concerts and trips | Built | Tests, and the pages in the simulator with made-up songs |
| Creating a playlist, and playing in Music | Built | By hand |

## Mail and Calendar

| ID | Status | Notes |
| --- | --- | --- |
| MA-01 to MA-03 | Partial | Tests. Several accounts, read only. **No real account has signed in** |
| MA-04 | Partial | Live search through Google's MCP server. Google's terms rule out a local copy |
| MA-05 | Partial | Words and dates, as Gmail matches them. Not by meaning |
| MA-06 | Built | Tests. Reads the best three conversations in full |
| MA-07 | Built | Tests. Check Mail finds reservations, deadlines and messages to answer in the last 30 days, when tapped, or on its own if the user turns that on. **Not tried on a real mailbox** |
| MA-08 | Partial | Tests. Attachment names are shown. Google's Gmail server has no tool to read them. Files saved to Drive can be read |
| MA-09, MA-10 | Built | Mail appears next to files, photos and events in answers, and opens in Gmail. Check Mail can propose an event, only for a date the message contains: tests |
| MA-11 | Built | The app has no permission or tool to change mail |
| Drive, Tasks, Contacts | Built | Not in the specification. Tests. Read only, in Files, Calendar and People, and in custom Things. **No real account has signed in** |
| MA-12 | Built | Tests. No index. Answers go after 30 days and on disconnecting |
| CA-01, CA-04 | Built | Simulator. A year back and ahead |
| CA-02, CA-13 | Built | Tests. Allowed separately from Mail, read only. **No real account has signed in**. Google calendars already on the iPhone also appear through EventKit |
| Reminders | Built | Not in the specification. Tests, and in the simulator with made-up ones: reading, checking off, undoing, and one that repeats. By hand on a real library |
| Umbrella | Built | Not in the specification. Tests for when it speaks up, and the pages in the simulator. **No real forecast was read yet**: Apple needs WeatherKit turned on for the app |
| CA-03 | Built | By hand |
| CA-05, CA-06, CA-11 | Built | Tests |
| CA-07, CA-08 | Built | Tests. A preparation opens with related items and a summary on request. Email isn't part of the briefing |
| CA-09 | Built | Simulator. Looks for English cue words such as "check-in" and "due" |
| CA-10 | Built | Simulator: create, move, undo, and refusing an event that changed meanwhile |
| CA-12 | Built | Tests, and in the simulator: moving one event, it and later ones, or the whole series, and undoing each. A series can move to another time, not another day. All-day events are not moved |

## People and modules

Not in the specification. They come from the design work of December 2026.

| What | Status | Notes |
| --- | --- | --- |
| Contacts, guests and birthdays | Built | Tests, and in the simulator with sample contacts. Google Contacts and real guests by hand |
| Same name, different people | Built | Tests |
| Several Google accounts | Built | Tests. Disconnecting one leaves the others alone. **No real account has signed in** |
| Things as modules | Built | Tests with a made-up Thing. The example in [Adding a Thing](ADDING_A_THING.md) was compiled, tested and run in the simulator |
| Undo in Activity | Built | Event: simulator. Renames and moves: as FI-11. Albums by hand |

## Cross-Thing and custom Things

| ID | Status | Notes |
| --- | --- | --- |
| XT-01, XT-02 | Built | Tests and models. One round of searches per question |
| XT-03, XT-04 | Built | By hand |
| XT-05, XT-06 | Built | Simulator and tests |
| XT-07, XT-08, XT-09 | Built | Tests |
| CT-01, CT-02, CT-08, CT-10 | Built | By hand |
| CT-03 | Built | Tests. Features of any Thing with their own words and sources, model, and which changes it may suggest. Any connected model can be used, with a review before every run. **No real server has been used** |
| CT-04 | Built | Tests. By hand, on change, daily, or by name in Ask. Plain words fill in the schedule: models, on four descriptions |
| CT-05 | Built | By hand. The screen says times aren't exact |
| CT-06 | Built | Tests. New album, add to album, rename, move, add event. Each needs its own approval, and none deletes. The 2B model found both changes it should, the 0.8B one of two |
| CT-07, CT-09 | Built | Tests |

## Intelligence, memory and proactive work

| ID | Status | Notes |
| --- | --- | --- |
| PI-01, PI-03, PI-04, PI-05 | Built | Tests |
| PI-02 | Built | Tests. Preferences from choices, and people from shared events on the iPhone, with the files and photos that name them. By hand on a real calendar |
| PI-06 | Built | Tests. Guesses follow the choices and items they are based on, and go when those go. A person the user removes stays away. Facts the user added are never changed |
| PI-07, PI-08 | Built | By hand |
| PI-09 | Built | Tests. A JSON file |
| PI-10 | Partial | Index entries, suggestions and evidence are removed. Past answers stay until deleted, except those based on Google |
| PI-11, PI-12 | Built | Tests |
| PR-01 to PR-04 | Built | Tests and simulator |
| PR-05, PR-06 | Built | Tests for when and what. Usually at most one notification a day, sooner for a deadline, never at night. Delivery is by hand |
| PR-07, PR-08, PR-09 | Built | By hand for heat, Low Power Mode and interruption |
| PR-10, PR-11 | Built | Background work uses no language model and sends nothing. Embeddings are made there only in an analysis the user started, on iPhones that allow it. Not seen on an iPhone yet |

## Models and providers

| ID | Status | Notes |
| --- | --- | --- |
| MP-01, MP-03 to MP-08 | Built | Tests |
| MP-02 | Built | Tests, and models on test pictures. Search, Ask, custom Things and vision: the Qwen3.5 models look at attached photos on the iPhone. Without one, the answer uses the text in the photo and similar photos, and says so. Indexed photos are still found by text and look, not by a language model. No separate reasoning role |
| MP-09 | Built | By hand |
| MP-10 | Built | Simulator: download, pause, resume, check, install, and rejecting a damaged file |
| MP-11, MP-12 | Built | By hand |
| MP-13, MP-14 | Built | Tests for checking a folder. The import itself by hand. Qwen 3.5 and Gemma 4 in MLX format |
| MP-15 to MP-24 | Built | Tests with recorded replies. No real server tried. Capabilities can't be edited |
| MP-25 to MP-33 | Partial | Beta. Written to OpenAI's documentation and tested with recorded replies. **No real account has signed in** |

## Engine and data

| ID | Status | Notes |
| --- | --- | --- |
| IE-01 to IE-05, IE-07, IE-12 | Built | Tests |
| IE-06 | Built | Results are marked as information, and the model has no way to act. In the test, the 0.8B model still repeated a word planted in a file |
| IE-08, IE-09 | Built | Limits, cancellation and saved progress. No automatic retries |
| IE-10 | Built | Tests. Activity lists changes, runs, and every message sent to a connected model with its size, not its text |
| IE-11 | Partial | The search and language models work together. No others |
| DR-01, DR-03, DR-04, DR-05, DR-07, DR-08, DR-10 | Built | Tests |
| DR-02 | Built | Tests. By source, account and model |
| DR-06 | Built | Compares revisions instead of using change tokens |
| DR-09 | Built | Items are embedded again after a model change |
| DR-11, DR-12 | Built | By hand for the controls |

## Interface

| ID | Status | Notes |
| --- | --- | --- |
| First launch | Built | Three steps: welcome, Things, models. Tests for resuming. Screens by hand |
| Walkthrough tips | Built | Home, changes, Ask, a new Thing and models. Tests for what is shown when. Positions and VoiceOver by hand |
| UX-01 to UX-05 | Built | Compared with the design in the simulator, in light and dark, and main screens at the largest text size. Use by hand |
| UX-06 to UX-12 | Built | By hand. Photos from the library or camera, and text documents. A server gets a photo only after a review that shows it. **No real server has been sent one** |
| UX-13 to UX-18 | Built | By hand. Settings opens from the menu and has a page each for models, connections, facts, activity and privacy, and four themes. Tests check that every theme can be read in light and dark. The privacy policy is written but not published |
| UX-19 to UX-24 | Built | By hand |

## Performance

| ID | Status | Notes |
| --- | --- | --- |
| PF-01 to PF-09 | Built | Behavior under memory pressure and heat by hand |
| PF-10 | Partial | Measured on a Mac. Test Speed in the app measures an iPhone. Not run there yet |
| PF-11, PF-12 | Not built | Needs several iPhones |

## Privacy, security and engineering

| ID | Status | Notes |
| --- | --- | --- |
| PS-01 to PS-07, PS-09 to PS-12, PS-14, PS-15 | Built | Tests, except screens |
| PS-08 | Built | Tests. Disconnecting Google revokes access and deletes what was written from it |
| PS-13 | Built | By hand |
| PS-16 | Partial | Google's terms are followed in code. A public release needs its verification. Model licenses are shown |
| PS-17 | Partial | The app says where each model runs. The policy in `aithing-website/src/pages/privacy.mdx` still needs the owner's review and publishing |
| PS-18 | Built | Statistics and crash reports, without content, and with a switch. Tests. Nothing was sent yet, because there is no real configuration |
| Feedback, feature requests and the rating prompt | Built | Tests for when to ask, and the pages in the simulator. Sending an email by hand |
| EN-01, EN-02, EN-04 to EN-08, EN-12, EN-14 | Built | |
| EN-03 | Partial | Licenses reviewed for dependencies and models. EmbeddingGemma 2 and the App Store question are open |
| EN-09 | Partial | Unit tests, and model tests on a Mac. The checks run in the simulator aren't kept as automated tests |
| EN-10 | Built | Tests. Refused access, planted instructions, bad addresses, provider errors, too little memory and interrupted indexing. How iOS itself ends the app is by hand |
| EN-11 | Built | Tests that servers get no personal data without consent. Network traffic on a device hasn't been recorded |
| EN-13 | Partial | Installed and started on an iPhone 18 Pro Max. Not used further there |
