# Analytics

What AI Thing counts, and how to find out from it what people need. The events are in `UsageEvent.swift`. A test fails if one of them is missing here.

## Rules

- **Never what someone has or writes.** No questions, titles, names, addresses, file names or places. `UsageWord` can only be made from words in the code, so such a text doesn't compile.
- **Sizes, not numbers,** for anything about a library: `21-100`, not 87.
- **Nothing from Google content.** Only that a Google service is connected or was searched.
- **The user can turn it off** in **Privacy and data**. That stops it at once and forgets the ID it was counted under. Nothing is counted before **Get Started**.
- **No ads.** The ad ID isn't read, and ad personalization is off.
- **Without a real `GoogleService-Info.plist` nothing is sent.** Debug builds print each event to the console instead, under the category `usage`.

## Which question, which event

| Question | Look at |
| --- | --- |
| Which feature is useful? | `offer_opened` ÷ `offer_shown` by `feature`, then `change_made` for the same people |
| Which one is useless? | A high `offer_dismissed` ÷ `offer_shown`, or many `offer_shown` and no `offer_opened` |
| Which Thing does nobody need? | The property `on_…` is `yes`, but its `screen_view`, `offer_opened` and `item_opened` stay at zero |
| Which one is turned off again? | `thing_switched` with `is_on` = `no`, by `thing` |
| Where do people hesitate? | `review_left` ÷ `review_opened` by `tool`. `had_problem` and `seconds` say if it broke or was unclear |
| Does it suggest the right change? | `change_made` with `is_edited` = `yes`, and `change_made` with `origin` = `undo` |
| Are links right? | `link_decided`: `separate` with `is_sure` = `yes` means a wrong link |
| What was wrong with an answer? | `answer_rated` by `reason`, and `feedback` with `about_answer` = `yes`. The words are in the email |
| Are answers good? | `answer_rated` by `model` and `reason`, `answer_finished` with `nothing_found`, `stopped` or `failed` |
| Is it too slow? | `seconds` in `answer_finished` and `reading_finished`, by the property `memory` |
| What do people want that isn't there? | `feedback` with `kind` = `idea`, by `topic`. The words are in the email |
| Where are people lost at the start? | A funnel of `welcome_step`, `welcome_finished`, `access_answered`, `offer_opened` |
| Which access do people refuse? | `access_answered` by `source` and `answer` |
| Do they come back? | Retention in Google Analytics, compared by the `on_…` properties |
| What breaks? | `problem` by `place` and `error`, and Crashlytics. A crash report lists the events before it |

**Read them together.** A feature that few open isn't useless if few have it: divide by the people whose `on_…` is `yes`. A rare one can still matter a lot, so also look at how many come back to it.

## Events

### The app

| Event | When | Parameters |
| --- | --- | --- |
| `app_opened` | The app comes to the front | `is_launch` |
| `app_left` | It goes to the background | `seconds`, `screens` |
| `screen_view` | A page or sheet shows | `screen_name`, `thing` |
| `button_click` | A button that has no event of its own. Moving around inside a page, such as "Show All", isn't counted | `button_name`, `screen_name` |
| `welcome_step`, `welcome_finished` | The first launch | `step`, `things`, `models` |
| `tip_seen` | A tip was shown | `page` |
| `day_summary` | Once a day | `things`, `own_things`, `items`, `offers`, `links`, `models`, `accounts` |

### Things and settings

| Event | When | Parameters |
| --- | --- | --- |
| `thing_switched` | A Thing is turned on or off | `thing`, `is_on` |
| `access_answered` | iOS asked for access | `source`, `answer` |
| `service_connected` | Google, ChatGPT, a server or a folder comes or goes | `service`, `is_on` |
| `setting_changed` | A setting | `setting`, `value` |
| `data_deleted` | Chats, copies of notes, or everything | `what` |

### Suggestions and changes

| Event | When | Parameters |
| --- | --- | --- |
| `offer_shown` | A line shows on Home. Once for each line until the app is launched again | `thing`, `feature`, `kind`, `position` |
| `offer_opened`, `offer_dismissed`, `offer_brought_back` | What people do with it | the same |
| `refreshed_by_hand` | Home was pulled down | |
| `link_decided` | `separate`, `join`, `add` or `reject` | `decision`, `is_sure` |
| `review_opened` | A change is shown for approval | `tool`, `items`, `origin` |
| `review_left` | Closed without a change | `tool`, `seconds`, `is_edited`, `had_problem` |
| `change_made` | Approved, or undone with `origin` = `undo` | `tool`, `outcome`, `items`, `is_edited`, `origin` |

### Ask, own Things and models

| Event | When | Parameters |
| --- | --- | --- |
| `question_asked` | A question is sent | `model`, `place`, `attachments`, `is_follow_up`, `is_example`, `uses_web` |
| `answer_finished` | `answered`, `nothing_found`, `stopped` or `failed` | `result`, `model`, `seconds`, `sources`, `changes` |
| `answer_rated` | Good or bad, below an answer | `is_good`, `reason`, `model` |
| `item_opened` | A photo, file or other item | `source` |
| `own_thing_saved`, `own_thing_run` | Things that people make | `is_new`, `features`, `trigger`, `place`, `by_hand`, `is_fine`, `results`, `seconds` |
| `model_changed` | A model is `started`, `paused`, `installed`, `failed` or `removed` | `model`, `step` |

### In the background, and feedback

| Event | When | Parameters |
| --- | --- | --- |
| `reading_finished` | A look at everything ended. The quiet ones, about every minute, only if something changed | `reason`, `seconds`, `did_change`, `failures`, `is_paused` |
| `notes_received` | The shortcut ran | `new`, `total` |
| `notification` | `sent` or `opened` | `step` |
| `problem` | Something failed. The kind of error, never its text. While reading, each kind once for each launch | `place`, `error` |
| `feedback` | Feedback, a problem or an idea is `opened`, or `sent` to the mail app. Whether the email went out isn't known. `about_answer` is `yes` after a bad rating | `kind`, `step`, `topic`, `about_answer` |
| `review_prompt_requested` | iOS was asked to show the rating. It doesn't say whether it did | `moments` |

## Properties

They come with every event: `on_photos`, `on_files` and so on for each Thing, `has_model`, `has_google`, `has_chatgpt`, `has_server`, `changes`, `notifies`, `in_background`, `checks_mail` and `memory`.

## Setting it up

1. Make a Firebase project with Google Analytics, and add an iOS app with the ID `com.thisisnsh.aithing.ios`.
2. Put the file you get at `AIThing/Resources/GoogleService-Info.plist`. Git ignores it, so it never gets into the repository. `Config/GoogleService-Info.example.plist` is a made-up one that shows what it looks like.
3. In Google Analytics, register the parameters above as **custom dimensions**, or reports don't show them: first `feature`, `thing`, `kind`, `tool`, `result`, `reason`, `topic`, `place`, `error`, `step`, `source` and `model`. `seconds` and `position` are custom metrics. The properties are user-scoped dimensions.
4. Turn off Google signals, and set how long data is kept.
5. To watch events live, run with the argument `-FIRDebugEnabled` and open **DebugView**.
6. To check that crash reports arrive: in the scheme, set the environment variable `CRASHLYTICS_TEST_CRASH` to `1` and turn off **Debug executable**, because the debugger keeps crashes to itself. Run, tap **Crash Now** in **Settings**, and run again: the report is sent on the next start.
