# Testing by hand

What to try on an iPhone before a release. Unit tests cover the logic behind most of this. They can't cover screens, real accounts, your own library or iOS itself.

**How to use it:** go from top to bottom, because later parts need earlier ones. Tick what works. For anything else, note the number, what you did, what you saw, and take a screenshot. Leave personal content out of public issues.

**Marked "New ground":** nobody has seen this work with real data yet. Test these with extra care.

## Before you start

- Charge the iPhone, connect it to Wi-Fi and keep about 5 GB free.
- Pick a folder in Files with **copies** of about 20 documents, so nothing important gets renamed or moved.
- Add a few events to a calendar you don't mind changing: two that overlap, one that repeats every week, and one with a guest who is in your contacts.
- Take a few photos you can delete: three of the same thing, one blurry, and one receipt.

## 1. Update and first launch

- [ ] **1.1** Open the installed version. Your settings, chats and Things from the older version are still there.
- [ ] **1.2** Open one of your own Things from before. Its old searches now show as features, and it runs.
- [ ] **1.3** **Settings > Privacy and data > Erase All App Data**. The app starts over, and your photos, files and events are untouched. This deletes your chats, Things and models for good, so skip it if you want to keep them.
- [ ] **1.4** Go through the first launch: welcome, choosing Things, adding a model. Close the app in the middle and reopen it. It continues where you were.
- [ ] **1.5** Say no to one permission. The Thing says it needs access and how to fix it, and everything else works.
- [ ] **1.6** The tips on Home, Ask, a review, a new Thing and Models point at the right buttons. Each shows once. **Settings > Replay tips** brings them back.

## 2. Models

- [ ] **2.1** **Settings > Models**: get EmbeddingGemma 2 and Qwen3.5 2B. Pause, resume, and leave the app during a download.
- [ ] **2.2** *New ground.* **Test speed** finishes. Share the result: speeds on an iPhone have never been measured.
- [ ] **2.3** Remove a model and get it again. The question before removing says what will change.
- [ ] **2.4** Turn on Airplane Mode. Asking about your files still works.

## 3. Reading your library

- [ ] **3.1** *New ground.* **Privacy and data > Check Now** with your whole photo library. Progress moves, and **Stop** stops it.
- [ ] **3.2** *New ground.* Leave the app during the first analysis. iOS shows progress, and it goes on or continues when you return.
- [ ] **3.3** The app stays usable while it reads, and the iPhone doesn't get uncomfortably hot.
- [ ] **3.4** Add a photo and a file, then check again. Only the new ones are read, and it takes seconds.

## 4. Home and menu

- [ ] **4.1** Suggestions make sense, with the most useful first. Note any that are wrong or pointless.
- [ ] **4.2** **Not now** puts one away, with Undo right after. It's also under **Activity > Suggestions you put away**, where you can bring it back.
- [ ] **4.3** Open the menu with its button and by swiping. Close it by tapping beside it.
- [ ] **4.4** Turn a Thing off. Its suggestions and search results disappear, and come back when it's on.

- [ ] **4.5** Add an event for something that you also have a file or photo of, such as a trip. Within a minute, Home shows one line for both. Its page says why each item is there.
- [ ] **4.6** On that page, take something out with **Not Related**. It stays out, also after a restart. Undo brings it back.
- [ ] **4.7** **All Links** also lists what the app isn't sure about. Note how many are wrong.
- [ ] **4.8** Leave the app open and take a photo, or add an event in Calendar. Home knows it within seconds, without a jump or a progress bar for nothing.

## 5. Photos

*New ground: these screens have only been seen with drawn pictures.*

- [ ] **5.1** Identical copies really are identical. The oldest is kept, and the space it frees looks right.
- [ ] **5.2** Similar photos belong together. Nothing is selected until you choose.
- [ ] **5.3** Delete a few test photos. iOS asks again, and they are in Recently Deleted.
- [ ] **5.4** Blurry photos really are blurry. Note good ones it lists by mistake.
- [ ] **5.5** Suggested albums make sense, by trip, event or subject. Create one, and check it in Photos.
- [ ] **5.6** Undo the album in **Activity**. The album is gone, and every photo is still there.
- [ ] **5.7** Create another album, add a photo to it in Photos, then try to undo it. The app refuses, because the album changed.
- [ ] **5.8** Screenshots are sorted into the right types. This works with English text only.
- [ ] **5.9** Give access to selected photos only, in the iPhone's Settings. The app says so and works with those.

## 6. Files

- [ ] **6.1** Add your test folder. The number of files is right. Try a folder in iCloud Drive or another provider too.
- [ ] **6.2** Accept a suggested name, then undo it.
- [ ] **6.3** Move related files into a folder. Every move is listed first. Undo it.
- [ ] **6.4** Search for words inside a PDF, a Word document and a scan.
- [ ] **6.5** Identical files can only be looked at. There is no way to delete them.
- [ ] **6.6** Remove the folder. Its files no longer show up in search.

## 7. Calendar

- [ ] **7.1** The next 14 days match the Calendar app.
- [ ] **7.2** Fix the overlap: move an event to a suggested time and to one of your own. Undo each.
- [ ] **7.3** Move a repeating event: only this one, later ones, and all. Check each in the Calendar app, then undo it.
- [ ] **7.4** Open an event that is coming up. Related photos and files fit, and the summary is correct.
- [ ] **7.5** Add an event that was found in a document. Its date is right. Undo it in **Activity**.
- [ ] **7.6** Start a review, change that event in the Calendar app, then approve. The app notices and asks you to check again.
- [ ] **7.7** Connect **Reminders**. Open ones show under **Tasks**, late ones first. Check one off, look in the Reminders app, and undo it.
- [ ] **7.9** **Calendar > Rain on your way**: choose a place, days and times. The forecast matches the Weather app. On a day with rain there is a line on Home, and a notification half an hour before you leave.
- [ ] **7.8** Ask "What do I still have to do?" and "What is due this week?".

## 8. People

- [ ] **8.1** Find a contact by first name, last name, email and number.
- [ ] **8.2** *New ground.* Your event with a guest shows who's coming, with the right contact.
- [ ] **8.3** Open someone you meet often. The events and emails shown are really with them.
- [ ] **8.4** A birthday in the next week shows up as a suggestion.
- [ ] **8.5** Two people with the same name stay separate.

- [ ] **8.6** Turn on **Finance** with a folder that has a few bills and receipts. Each bill shows its amount and due date once, also if there is a screenshot of it. Note wrong ones.
- [ ] **8.7** Mark one as **Paid**. It leaves the page and Home, and Undo brings it back.
- [ ] **8.8** Ask "What do I have to pay this month?" The sum matches the page.

- [ ] **8.9** Turn on **Notes** and follow the steps in the app to make the shortcut. Run it. All notes except locked ones are there.
- [ ] **8.10** Change one note, delete another, and run the shortcut again. Both changes arrive.
- [ ] **8.11** Make the daily automation. It runs without asking, also with the iPhone locked.
- [ ] **8.12** Share a text and a web page to AI Thing. They show up in **Notes**.

- [ ] **8.13** Turn on **Music**. The number of songs is right, and covers show.
- [ ] **8.14** Create a playlist from the page. It shows up in the Music app with all songs.
- [ ] **8.15** Ask "What do I listen to most?" and "Make a playlist of my jazz songs".
- [ ] **8.16** Play a song from its page, and open it in Spotify.

## 9. Ask

- [ ] **9.1** Ask five questions you know the answers to, about photos, files and events. Note wrong answers and wrong sources.
- [ ] **9.2** Tap the numbers and the cards below an answer. They open the right items.
- [ ] **9.3** Ask something your data can't answer. It says so, and doesn't make something up.
- [ ] **9.4** Attach a photo from the library, take one with the camera, and attach a PDF. Ask about each.
- [ ] **9.5** Ask it to add an event or rename a file. You get a review first, never a direct change.
- [ ] **9.6** Stop an answer halfway. Close the app and continue the chat later. Search and delete chats.

## 10. Your own Things

- [ ] **10.1** Describe one in your own words and tap **Fill In the Rest**. The features, schedule and changes match what you wrote.
- [ ] **10.2** Add, reorder and remove features. Each shows a preview of what it finds.
- [ ] **10.3** Run it. The result is grouped by feature, and the text is right.
- [ ] **10.4** Let it suggest a change, and approve that change.
- [ ] **10.5** Set one to run daily and one on change. Check after two days that both ran. The times aren't exact.
- [ ] **10.6** Leave the editor with unsaved changes. It asks first.

## 11. Google

*New ground: no real account has ever signed in.* You need [your own client ID](ARCHITECTURE.md#setting-up-a-google-client).

- [ ] **11.1** **Settings > Connections**: connect Gmail. The page says what is read, sign-in works, and you return to the app.
- [ ] **11.2** Connect Calendar, Drive, Tasks and Contacts one by one.
- [ ] **11.3** Connect a second account. Ask something that both can answer. Results come from both.
- [ ] **11.4** **Mail > Check Mail** finds bookings, deadlines and messages to answer. Add one to your calendar. The date is right.
- [ ] **11.5** Ask about an email, a Drive file and a task, and open each.
- [ ] **11.6** Disconnect one account. The other still works, and answers based on the first are gone.
- [ ] **11.7** Disconnect the last service of an account. AI Thing is no longer listed in your [Google Account](https://myaccount.google.com/connections).
- [ ] **11.8** Turn on **Check on its own** in Mail. A new booking shows up within about a minute, and links to your calendar. Turn it off, and what it noted is gone.

## 12. ChatGPT and servers

*New ground: no real account or server has been used.*

- [ ] **12.1** Connect ChatGPT. Sign-in works and returns to the app. This is the part most likely to fail.
- [ ] **12.2** Send a message, then one with a photo and one with a file. Attachments show a review first. **Show the Exact Text** matches what you expect.
- [ ] **12.3** Tap **Not now** in that review. Nothing is sent, and **Activity** lists nothing.
- [ ] **12.4** Ask ChatGPT about your photos without attaching any. It knows nothing about them.
- [ ] **12.5** Connect Ollama on your network: find its models and chat with one. The app warns that the connection isn't encrypted.
- [ ] **12.6** Turn the server off and send a message. The error is clear, and your message isn't sent anywhere else.
- [ ] **12.7** Run one of your own Things with ChatGPT. It asks before every run, and offers nothing from Google or your contacts.
- [ ] **12.8** Disconnect both.

## 13. Background and notifications

*New ground.* Leave the app alone for at least two days.

- [ ] **13.1** Turn on **Work in the background** and **Notifications**, and charge overnight. New photos and files have been read the next day.
- [ ] **13.2** You usually get at most one notification a day, none from 9 PM to 8 AM, and sooner only for a deadline.
- [ ] **13.3** No notification shows a name or content. Tapping one opens what it's about.
- [ ] **13.4** Battery use in the iPhone's Settings looks reasonable.

## 14. Privacy and settings

- [ ] **14.1** **Changes to your items**: with Never and Suggest, no change can be approved. With Ask first, it can.
- [ ] **14.2** **Activity** lists every change and every message you sent, by day. Undo works once for each.
- [ ] **14.3** **What it knows**: add a fact and ask something that depends on it. Correct a guess and forget one.
- [ ] **14.4** Turn off **Personalize**. Answers no longer use those facts.
- [ ] **14.5** **Export My Data** and open the file. It has your facts, chats and Things, and nothing from Google.
- [ ] **14.6** Set **Keep chats for** to 7 days. Older chats and older entries in **Activity** are gone.
- [ ] **14.7** With the real `GoogleService-Info.plist`, use the app for a few minutes with **DebugView** open. Events arrive, and none holds anything of yours.
- [ ] **14.8** Turn off **Share how you use the app**. Nothing arrives anymore.
- [ ] **14.9** **Settings > Request a feature** and **Report a problem** open an email to support@aithing.dev with your text. So does **Tell Us More** after a thumbs down.
- [ ] **14.10** Read the [privacy policy](../aithing-website/src/pages/privacy.mdx) next to the app. Each sentence is true.

## 15. Look and accessibility

- [ ] **15.1** Look at the main screens in Paper, Dusk, Ocean and Forest, in light and dark. Everything can be read.
- [ ] **15.2** Set the largest text size. Nothing is cut off, and every button can be reached.
- [ ] **15.3** Use VoiceOver for one full task, such as reviewing copies. Every button says what it does.
- [ ] **15.4** Turn on Reduce Motion, Reduce Transparency and Increase Contrast, one at a time.

## 16. When things go wrong

- [ ] **16.1** Lose the connection during a Google search and during a ChatGPT answer. You see what happened and can try again.
- [ ] **16.2** Take back photo access while the app is closed. It asks for access again and doesn't crash.
- [ ] **16.3** Use Low Power Mode. Automatic analysis pauses and says why. **Check Now** still works.
- [ ] **16.4** Open several heavy apps, then come back in the middle of a chat. Nothing is lost.

## If you only have 30 minutes

1.1, 2.1, 3.1, 5.1, 5.5, 5.6, 6.2, 7.2, 9.1, 9.4, 10.1 and 12.1. They cover what matters most and what is most likely to break.
