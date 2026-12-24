# To do

What is left, so nothing gets forgotten. Tick things off here, and move decisions to [DECISIONS.md](DECISIONS.md).

## For the owner

Only you can do these.

- [ ] Replace the fake `GoogleService-Info.plist` with the real one for Google Analytics
- [ ] Make the Notes shortcut on an iPhone, share it as an iCloud link, and put the link into `AppLinks.notesShortcut`
- [ ] Let Xcode register the app group `group.com.thisisnsh.aithing` and the share extension with your team (open the project once and check **Signing & Capabilities** for both targets)
- [ ] Turn on MusicKit for `com.thisisnsh.aithing.ios` in the developer account (**Identifiers > App Services**), in case creating a playlist asks for it
- [ ] Ask Google whether a switch for checking mail counts as an "active, user-authorized task"
- [ ] Go through [TESTING.md](TESTING.md) once everything below is done

## To build

- [x] Link what belongs together, with **All Links**
- [x] Refresh while the app is open, and check mail on its own
- [x] Finance
- [x] Notes: copies from a shortcut and the share sheet
- [x] Music: Apple Music, and "Open in Spotify"
- [ ] Review all of the above against what the owner asked for, and fix what is missing
- [ ] Study how CueCard for iPhone does analytics, feedback and ratings (read only)
- [ ] Analytics: a list of events that answers which features are useful, which aren't, and what people want
- [ ] Analytics: an event for everything people do, and never any of their content
- [ ] Settings: Send Feedback, Report a Problem, Request a Feature
- [ ] Ask for an App Store rating every so often, at a good moment
- [ ] Update the decisions, privacy policy, in-app privacy texts and App Store answers, which all say "no analytics" today
- [ ] A guide for reading the analytics: which question is answered by which event
