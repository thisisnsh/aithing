# To do

What is left, so nothing gets forgotten. Tick things off here, and move decisions to [DECISIONS.md](DECISIONS.md).

## For the owner

Only you can do these.

- [ ] Put the real `GoogleService-Info.plist` for Google Analytics in place of the fake one, as in [ANALYTICS.md](ANALYTICS.md#setting-it-up). Until then nothing is sent
- [ ] In Google Analytics: register the custom dimensions, turn off Google signals, set how long data is kept
- [ ] App Store privacy answers: Product Interaction, Device ID, Coarse Location, Crash Data and Other Diagnostic Data. Not linked, not for tracking
- [ ] Once the app has an App Store number, put its rating link into `AppLinks.rate`. The row in Settings shows up by itself
- [ ] Make the Notes shortcut on an iPhone, share it as an iCloud link, and put the link into `AppLinks.notesShortcut`
- [ ] Let Xcode register the app group `group.com.thisisnsh.aithing` and the share extension with your team (open the project once and check **Signing & Capabilities** for both targets)
- [ ] Turn on MusicKit for `com.thisisnsh.aithing.ios` in the developer account (**Identifiers > App Services**), in case creating a playlist asks for it
- [ ] Ask Google whether a switch for checking mail counts as an "active, user-authorized task"
- [ ] Decide whether people in the EU must agree before statistics are sent. Today they are on, said in the welcome pages, with a switch in **Privacy and data**
- [ ] Decide about the license: the app is GPL-3.0, and Google Analytics comes with a part whose source is closed. As the owner of the code you can allow that with an exception in the license. Others who add code would have to agree to it too
- [ ] Go through [TESTING.md](TESTING.md) once everything below is done

## To build

- [x] Link what belongs together, with **All Links**
- [x] Refresh while the app is open, and check mail on its own
- [x] Finance
- [x] Notes: copies from a shortcut and the share sheet
- [x] Music: Apple Music, and "Open in Spotify"
- [x] Review all of the above against what the owner asked for, and note what is missing:
  - [x] Apple Reminders as a connection in Calendar
  - [ ] "It will rain on your way to work, take an umbrella", in Calendar. Agreed as an idea, not built. Needs a weather service, so the place would leave the iPhone: ask the owner which one first
- [x] Study how CueCard for iPhone does analytics, feedback and ratings (read only)
- [x] Analytics: a list of events that answers which features are useful, which aren't, and what people want
- [x] Analytics: an event for everything people do, and never any of their content
- [x] Settings: Send Feedback, Report a Problem, Request a Feature
- [x] Ask for an App Store rating every so often, at a good moment
- [x] Update the decisions, privacy policy, in-app privacy texts and App Store answers, which all say "no analytics" today
- [x] A guide for reading the analytics: which question is answered by which event
