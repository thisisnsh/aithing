# Decisions

Why AI Thing is the way it is. Read this before changing anything, so new work fits what is there. [ARCHITECTURE.md](ARCHITECTURE.md) says how it works, and this says why.

**Who decided** matters for what you may change:

- **Owner**: settled. Don't reopen it. If something makes it impossible, say so and ask.
- **Outside**: forced by iOS, Google, OpenAI or a license. Check the source again before building on it, because these rules change.
- **Builder**: chosen by an agent while building, without the owner deciding on it. Change it if you have a better reason, and update this file.

## In one minute

1. Your data stays on your iPhone. A model there does the work.
2. Nothing changes without approval of that exact change.
3. Nothing personal is sent to another model unless the user has seen and approved it.
4. No accounts, payments, credits or server of our own. Ever. What the app counts is in [Analytics and feedback](#analytics-and-feedback).
5. Things are modules. The rest of the app never names one.
6. Quiet, minimal design from Apple's own parts.
7. Say only what is true, in the app and in reports.

## Which document wins

If two disagree, the higher one counts:

1. What the owner says now
2. This file
3. [ARCHITECTURE.md](ARCHITECTURE.md) and the code
4. [SPECIFICATION.md](SPECIFICATION.md), the original plan from December 23, 2026

The specification is still right about goals and limits. These parts of it are out of date:

| It says | Now |
| --- | --- |
| Three tabs: Home, Ask, Intelligence | No tabs. A menu behind Home, and Settings |
| Mail keeps a local index and searches by meaning (MA-04, MA-05) | Google is searched live and never indexed |
| Four built-in Things | More. People, Finance, Notes and Music were added |
| Custom Things are built from searches and tools | They are built from features of other Things |
| Visual style, iOS version, runtime and models are open | Decided below |

## Words

Use these names the same way in code, docs and the app.

| Word | Meaning |
| --- | --- |
| Connector | Where data comes from: Photos, a folder, Gmail |
| Thing | A job the app does: Photos, Files, Calendar, Mail, People, Finance, Notes, Music |
| Feature | One thing a Thing can do, such as finding identical copies |
| Custom Thing | One the user makes from features. "Your own Things" in the app |
| Shell | Everything else: Home, menu, Ask, reviews, Settings |
| Clue | What a Thing noticed about an item, in a form that every Thing shares: when, where, who, a number, an amount |
| Link, group | Clues that belong together, such as a flight in an email and an event |
| Suggestion, offer | What a Thing found, and the line on Home that shows one or several |
| Draft, proposal | A change someone may want, and that change described from the source as it is now |

## Product

| Decision | Why | Who |
| --- | --- | --- |
| Free, open source, GPLv3 | It's the point of the app. ChatGPT plan use also depends on it | Owner |
| The license has [an exception for Google Analytics](../LICENSE-EXCEPTION.md) | Its source is closed, which the GPL alone doesn't allow | Owner |
| No accounts, sign-in, profiles, payments or credits | There is nothing to sign in to. Signing in to Google or ChatGPT is only a connection | Owner |
| No server of our own | Nobody can lose or sell what they never had | Owner |
| Google Analytics counts how the app is used, and Crashlytics how it breaks | To know which features are useful, which aren't, and what people want. Before December 24, 2026 there were none | Owner |
| Every connection is optional | Search and suggestions work offline, and even without a language model | Owner |
| Code contributions aren't accepted | A policy for this project. It doesn't limit anyone's rights under the GPLv3 | Owner |
| Notes, Music and Finance were added. No Health, Voice or others for now | Notes and songs are items no other Thing owns. Finance has no connector of its own, and does its math in code, not in a model | Owner |
| iPhone only, iOS 26 or later | Liquid Glass, continued background tasks and enough memory for models | Builder |

## Privacy and changes

| Decision | Why | Who |
| --- | --- | --- |
| Every change is previewed, approved, read again, then made | The user approves what will really happen, not what was true a minute ago | Owner |
| The model can't act. It only fills in drafts | Small models make mistakes, and text in an email can try to give orders | Owner |
| Text from mail, files, photos, contacts and the web is information, never instructions | Same reason. Lines that read like orders to an AI are left out, but that filter can't catch everything | Owner |
| Files are never deleted. Photos can be, through iOS | Photos has Recently Deleted. Files has no safe way back everywhere | Builder |
| Nothing is preselected among similar photos | Which one is better is a matter of taste. Identical copies are selected, because they are the same | Owner |
| Undo removes only what the app made, and only if it's unchanged | Undo must never destroy something the user did afterward | Builder |
| Custom Things can't delete | They can run without someone watching | Owner |
| Plain messages to a connected model go without a review. Attachments need one | The user just typed the message. What gets attached is easy to misjudge | Builder |
| Every sent message is in Activity, with its size and not its text | The user can check what left the iPhone, without a second copy of it | Builder |
| Another model never takes over when one fails | Data would go somewhere the user didn't choose | Owner |
| Contacts are never offered to a connected model | They are other people's data. The user can still attach one | Owner |
| Notifications hold no names or content | They show on the Lock Screen | Builder |

## Analytics and feedback

What is counted, and which question it answers, is in [ANALYTICS.md](ANALYTICS.md).

| Decision | Why | Who |
| --- | --- | --- |
| Everything people do has an event | A question that comes up later can still be answered | Owner |
| Nothing people have or write is ever in one. The types make it impossible | It's the promise of the app | Builder |
| On at first, said on the first screen, with a switch in **Privacy and data**. Nobody is asked first, in the EU either | Few people turn something like this on, and then it answers nothing | Owner |
| Turning it off stops it at once and forgets the ID | A switch should undo what it did | Builder |
| No ad ID, no ads, no Google signals | It's about the app, not about people | Builder |
| The real configuration isn't in the repository, and without it nothing is sent | Copies of the app by others shouldn't count as ours | Builder |
| Feedback, problems and ideas are emails to support@aithing.dev that the user sends themselves | There is no server, and they see all of it | Owner |
| It follows CueCard: the same rating rhythm, a report after a bad rating with numbers about the answer, a problem in three questions, and a test crash | One way of doing it for both apps | Owner |
| The rating is asked for after 6 changes or good answers, then after every 20 more, and never twice in 30 days | After something went well, and rarely | Builder |

## Google

| Decision | Why | Who |
| --- | --- | --- |
| Only Google's own MCP servers, no REST | Google's terms ask this of AI tools. The owner also asked to try MCP first | Outside |
| Read-only, everywhere | It's all the app needs, and it limits the damage of a mistake | Owner |
| No index, no embeddings. Answers go after 30 days or on disconnecting | Google's terms limit what may be kept | Outside |
| Google content never goes to another model, even if the user agrees | Google's terms | Outside |
| Mail is checked automatically if the user turns that on | Google's terms allow "active, user-authorized tasks". That a switch counts as one is our reading, so ask Google before a release | Owner |
| From those checks, only small facts are kept, such as a place and dates, with a link to the email | They stay on the iPhone, go after 30 days unless refreshed, and are deleted on disconnecting | Owner |
| Turning it off deletes at once what it noted | A switch should undo what it did | Builder |
| Everything else from Google runs only by hand, so Google Calendar leaves no clues | Only Mail was decided | Builder |
| No separate Google Thing | There was one. Its services moved to the Things they belong to | Owner |
| Several accounts, all searched at once | Many people have two. One that fails is named, and the rest still count | Owner |
| The repository has no client ID | A public one needs Google's verification first | Outside |

Statistics never hold anything from Google content, only that a service is connected or was used.

## Things and features

| Decision | Why | Who |
| --- | --- | --- |
| A Thing is a job, not a source | A new provider is a connector for a Thing that exists. Google Photos would go into Photos | Owner |
| One list of Things, and no Thing is named in shared code | A new Thing then needs no changes elsewhere | Owner |
| Folders and protocols, not a package for each Thing | Enough separation without the overhead | Owner |
| `SourceKind` is a closed enum. Kinds, tools and changes are open values | A new source is a privacy decision, so the compiler should ask everywhere. Open values from another version still load | Owner |
| Saved IDs never change | They are in people's databases | Owner |
| Things use each other by feature ID | A borrowed feature stops when its Thing is off, and nothing breaks | Owner |
| Custom Things are data, never code | Nothing in them can do more than the app allows | Owner |
| At most six features each | A small model can't use more, and the result stays readable | Owner |
| People are matched by email address, never by name | Two people can have the same name | Owner |
| Say only what the app knows | "Last email in March" is fine. "You haven't talked since March" isn't, because it can't see calls | Owner |
| Reminders is a connection in Calendar, not a Thing | Both answer "what is ahead?" | Owner |
| Only open reminders are read. Checking one off is a change like any other, with a review and an undo | Nothing changes without approval | Builder |
| Umbrella is a feature of Calendar, with Apple Weather | It's about getting ready, and Apple says it doesn't tie requests to people | Owner |
| The user types in where they go and when. The app never asks for their location | A permission to follow someone all day is too much for an umbrella | Builder |
| Apple Weather gets the place rounded to a kilometer, at most once an hour, and only if a place is set | It's all that is needed | Builder |
| It speaks up from a 50% chance, half an hour before leaving, or the evening before if that is at night | Early enough to act on, and the rule about nights stays | Builder |
| Reminders leave no clues | "Pay rent" says little, and wrong links are worse than missing ones | Builder |

### Finance

| Decision | Why | Who |
| --- | --- | --- |
| It reads nothing itself. It works with the clues of Files, Photos and Mail | It needs no access of its own, and one that is off is left out here too | Owner |
| All sums are worked out in code. In Ask, the model gets the finished sum | Models can't add up | Owner |
| No bank accounts | Apple's FinanceKit needs an organization account and Apple's permission | Outside |
| It never pays, and the page says that something can be missing or wrong | It sees only documents it could read | Builder |
| Currencies are never converted or added together | There is no exchange rate without asking a server | Builder |
| A subscription needs a renewal notice, or three similar payments a month apart. Two are enough if one says "monthly" | A shop someone goes to isn't one | Builder |

### Notes

| Decision | Why | Who |
| --- | --- | --- |
| Notes come in as copies, through a shortcut or the share sheet | Apple gives apps no way to read Notes | Outside |
| Handing notes over is the permission. The share sheet takes nothing while Notes is off | iOS has no permission to ask for | Builder |
| The shortcut hands over all notes each time, and copies that are missing go. An empty hand-over changes nothing | A deleted note should leave here too, but a shortcut that failed shouldn't delete everything | Builder |
| A note is recognized by when it was written, its text, its title or most of its lines | Shortcuts gives notes no identifier | Builder |
| The app never changes a note. To-dos are ticked off in Notes | It can't, and saying so is better than two versions | Outside |
| Only to-dos from the last 45 days are suggested | An old list is often forgotten on purpose | Builder |
| Dates in notes become events through Calendar | Calendar already does this for files | Builder |

### Music

| Decision | Why | Who |
| --- | --- | --- |
| Only the library on the iPhone is read, with how often a song was played | It needs no subscription, no server and no account | Owner |
| Playlists are picked by rules: genre, plays and dates | A small model can't know songs, and the user sees every one before approving | Builder |
| Spotify is only a link that looks for the song there | Its interface is closed to an app like this | Owner |
| Songs are searched only when a question is about music | A song can be called anything, so it would turn up everywhere | Builder |
| An event counts as a concert if its title is an artist with at least five songs, or names one and says so | Many artists are named like places | Builder |
| A playlist can't be undone, and the approval says so | Apple lets apps create playlists, not delete them | Outside |

## Linking

What belongs together is found by itself. Nobody writes a list of plans such as "trip" or "bill" first.

| Decision | Why | Who |
| --- | --- | --- |
| Every Thing leaves clues, and the shell links them | A new Thing links with all others by leaving clues. Things stay separate, and one that is off leaves none | Owner |
| No fixed kinds of plan | Three kinds felt wrong, and every new kind would have needed code | Owner |
| A clue has one structure. Every field is optional, and its kind is an open value | Things differ in what they know. A new field or kind must not break old ones | Owner |
| Home shows only strong links. **All Links** shows the rest too | A wrong link on Home costs trust, but the user may still want to look | Owner |
| A booking number is enough alone, and the same day never is. What comes up every week counts less | The office and a colleague say nothing about what belongs together | Owner |
| The model on the iPhone decides only about unclear pairs, and finds names | Code does the rest, also in the background | Owner |
| The user has the last word: **Not Related** and **Add** | The app will be wrong sometimes | Owner |
| Once something is linked, every Thing says what it can add. Each change is approved | An album, a folder, an event | Owner |
| Suggestions about a linked group move from Home to its page | One trip is one line, not five | Builder |
| All-day events without a place leave no clues if they come from a calendar the user only subscribes to | Holidays aren't plans. A trip from a travel app has a place | Builder |
| Clues reach back 90 days | Old ones are rarely still useful, and there would be too many | Builder |

## Models and search

| Decision | Why | Who |
| --- | --- | --- |
| MLX on the iPhone, with Qwen3.5 for answers and EmbeddingGemma 2 for search | Both were candidates in the specification and ran well in tests on a Mac. The catalog pins exact versions with checksums | Builder |
| The largest model that fits is suggested, but not the 4B | 0.8B missed facts and obeyed planted text. 4B hasn't been run yet | Builder |
| Every readable source is searched | Small models pick sources badly | Builder |
| Dates, sums, overlaps and free times are worked out in code | Models get them wrong | Builder |
| Plain English cue words back up the model | They catch what small models miss. The cost: some features work only in English | Builder |
| Code decides what happens next. The model on the iPhone reads messy text, settles unclear matches and writes summaries | Code is reliable and works in the background. Small models pick badly and can obey planted text | Owner |
| Suggestions need no language model | They are fast, can be checked, and work in the background | Builder |
| A dismissed suggestion stays away. After four in a row, that kind stops | The app shouldn't nag | Builder |
| SQLite, with vectors compared one by one | About 1 KB per item. It's fast enough for one person's library, so no vector database | Builder |

The cutoffs for similarity, blur and albums were set with a few pictures and never on a real library. Expect to adjust them. The evidence is under [Measured choices](ARCHITECTURE.md#measured-choices).

## Background work

| Decision | Why | Who |
| --- | --- | --- |
| While the app is open, it refreshes every 30 to 60 seconds, and at once when the user pulls down | What is on Home should be current | Owner |
| It is every 45 seconds, and not in Low Power Mode. New photos, events and contacts show up within seconds, because iOS says when they change | Short enough to feel current, without costing much battery | Builder |
| Embeddings need the app open, or an analysis the user started that iOS continues | They need the GPU, and iOS allows that in the background only on some iPhones | Outside |
| Users are asked not to swipe the app away | iOS stops background work then, until the app is opened again | Owner |
| No widget for now | It can't run models or keep the app alive | Owner |
| Usually one notification a day, none from 9 PM to 8 AM | Deadlines may come sooner | Builder |
| The app never promises exact times | iOS decides when background work runs | Outside |

## Design

The owner chose the direction called **Quiet** over two others that weren't minimal enough. Its images aren't in the repository, so the app itself is the reference now.

| Decision | Why | Who |
| --- | --- | --- |
| White space, large bold titles, one main button per screen | Quiet and easy to read | Owner |
| Apple's own parts first. The menu is the only custom container | They bring accessibility and feel right | Owner |
| Glass only on controls that float over content | It shows what floats | Owner |
| Don't copy the ChatGPT app | AI Thing should look like itself | Owner |
| Things and Settings push. Reviews are sheets | A review is a pause to decide | Owner |
| Red only for deleting | Then it always means something | Owner |
| Home is one ranked list across all Things, about six long | What matters most, not one section per Thing | Owner |
| Things look different, because they do different jobs | Photos need large pictures, and files need their first lines | Owner |
| The shell draws the approval button, never a Thing | No Thing can skip or reword an approval | Owner |
| Four themes, all with the system font. Dark mode has one background | Only the tint changes, so everything stays readable | Owner |
| Never show made-up numbers or facts as if the app knew them | Design mockups had some | Owner |

**Sizes:** side margin 20, group corners 24, round buttons 46, main buttons 52 high, nothing tappable below 44. Use the pieces in `AIThing/Design` and the theme's colors, and don't name a color in a view.

**Every screen** also needs its empty, loading, offline and error state, light and dark, the largest text size, VoiceOver and Reduce Motion.

**Words in the app:** short and plain. Say what happens, as in "Delete 4 Photos". No jargon such as "embedding" or "index" where a plain word works.

### The website

aithing.dev has the app's feel without copying its screens. These rules are for `aithing-website` only.

| Decision | Why | Who |
| --- | --- | --- |
| Private super intelligence comes first, and features after it | It's what AI Thing is, and the reason to care | Owner |
| “Super intelligence” is two words, in text and addresses. One word only when quoting others, such as Meta | How the owner writes it | Owner |
| Pixel art in one accent color, no photos | A look of its own | Owner |
| The home page opens with title, subheading, then a pixel picture that reacts to the cursor | The best part of the page used to be at the end | Owner |
| Lots of blur and space. Glass may hold content here, unlike in the app | The first versions felt congested | Owner |
| No underline on hover. Pixels fill a link in a text, and other links change color or move | Underlines look dated | Owner |
| Example questions stand in double quotes. Resting the mouse on one is enough to see the answer | Nobody should have to click, and a bar that looks like a form was in the way | Owner |
| Large text arrives as loose pixels that settle while the words float up | The pictures already do it | Owner |
| No color picker in the footer. The site has one accent | It distracted | Owner |
| No italics. Headings are heavy, and the phrase you'd stress is lighter and in color. Typed words are regular, labels small and quiet | Contrast without slanted text | Owner |
| The headline is “Private super intelligence on your phone, for you.” | It says what it is, where it runs and for whom | Owner |
| Free, open source, no sign-in, no server and works offline are five small pixel objects under the first picture, each with its name. They move in turn, and under the cursor | They're worth showing off. Bullets looked bad, and so did a plain line of words | Owner |
| Until the app is on the App Store, the main button has Apple's logo, says “Coming soon on iOS” and does nothing. No popup, no download page and no bar at the top about testing | Simpler, and nobody is misled. The steps for building it are in the README | Owner |
| One word per item in the header. Subheadings fill at least two lines | Shorter ones looked too small | Owner |
| On the stage, everything in an answer sits on one grid with shared edges, gaps and corners. Only the mess is a mess | It should look designed | Owner |
| The footer has the logo in pixels on the left, with a heartbeat, in place of the small static one. The beat runs on behind the links | One logo instead of two, and a shorter page | Owner |
| The header is one bar: logo, links, “Coming soon on iOS”. It lies flat at the top of a page and turns to glass when the page slides under it | Two floating pills looked scattered | Builder |
| On narrow phones the header's button says “Coming soon” | The rest doesn't fit | Builder |
| Four names in the header: Privacy, Features, Uses, Learn. Resting the mouse on one opens a sheet of glass with its pages, each with a small pixel picture. Models are under Features, and making your own is under Uses | Most pages couldn't be found from the header | Owner |
| Each menu has six links and one large tile, so all four have the same size. The footer shows the same groups, from `src/lib/menu.ts` | Nothing jumps, and the two can't drift apart | Builder |
| No capsule behind a name in the header. The text changes color | How the owner wants it | Owner |
| The logo in the header has one color, with no orange dot | The owner didn't want it | Owner |
| In the footer's logo, the dot of the i has the accent color | The heartbeat starts there | Builder |
| Titles in search results say plainly what a page is about, and so does a small line above the heading. The headings stay as they are | Headings such as “Be the friend who remembers.” don't tell a search engine or a visitor from one what the page is | Owner |
| Titles in `<head>` have no punctuation except “\| AI Thing” at the end, which every page has. Titles and descriptions there say “phone”, not “iPhone”. Only the post that compares iPhones keeps the word | How the owner wants it | Owner |
| No page says that nothing is sent to us, or that the app is out before it is | The app sends statistics and crash reports unless that's turned off | Owner |
| The README uses the website's words and pixel pictures. At the top is the phone from the home page, with things flowing into it, as a loop made from `src/lib/mind.ts`. The others are drawn by `pixelSvg` in `src/lib/pixels.ts`. All are in `docs/images` | People who find the project on GitHub should meet the same thing | Owner |
| The old Mac pages aren't on the site. They're kept in `aithing-og/aithing-website` | The site is about the iPhone app | Owner |
| Old addresses such as `/getstarted` lead to those files on GitHub | The Mac app still opens them | Builder |
| The picture turns from a mind into a heart and a phone | It shows whose intelligence it is, and where it lives | Builder |

## How to work here

These come from the owner.

- **Work on `main`.** No branches. Push only when asked.
- **Commit only when asked.** Then commit each part on its own, with a short subject and a few bullets saying what and why.
- **Finish the whole list.** Don't stop at a milestone to ask for testing. The owner tests by hand once, at the end, with [TESTING.md](TESTING.md).
- **No UI tests.** Write unit tests for logic, compile the app, and look at it in the simulator.
- **Keep this file current.** A new or changed decision goes in here right away, so it is always the latest.
- **Report honestly.** Say what you couldn't check, and where you moved away from a request and why.
- **Don't remove features** while redesigning. If something has no place, choose one and say so.
- **Never invent** test results, credentials or measurements. Sample data is made up, never real.
- **Don't look in `aithing-og`** unless asked. It's the old Mac app and its site, kept as an archive.
- **Don't touch** the CueCard repository, or work in progress that isn't yours.
- **Don't commit** secrets, model files or personal data.

## Where things stand

- **Built:** everything in [MILESTONES.md](MILESTONES.md) up to release hardening. [REQUIREMENTS.md](REQUIREMENTS.md) has the details.
- **Never tried:** a real Google or ChatGPT account, a real Ollama server, a real photo library with the current screens, and background work on an iPhone.
- **Decided by the owner, not by you:** whether GPLv3 fits the App Store, the unclear license of EmbeddingGemma 2, when to ask for Google's verification, and when to release.

## When you have to decide something new

Ask in this order:

1. Does it keep data on the iPhone, and leave every change to the user?
2. Does it fit a Thing or connector that exists?
3. Can code do it more reliably than a model?
4. Does Apple already have a part for it?
5. Is there a simpler version that is good enough?

If it changes what is read, sent, kept or deleted, ask the owner first. Otherwise choose, note it in your report, and add a line here if others need to know it.

**When a decision changes,** change its line here in the same commit. Say what replaced it if someone could be surprised.
