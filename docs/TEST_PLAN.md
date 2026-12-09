# Sonniher test plan

## What CI checks on every push

Two GitHub Actions jobs run on a macOS runner with the iOS simulator (`.github/workflows/ci.yml`).

**`build-and-test`** builds the app and runs the unit tests (`SonniherTests`):

- **Event detection logic** (`EventDetectorTests`): snoring episodes, pauses, splitting long episodes, loud unlabeled sounds, confidence and loudness gates, sensitivity levels, start delay.
- **End-to-end detection** (`PipelineEndToEndTests`): real audio goes through the same `AudioPipeline` the app uses at night, including Apple's sound classifier, the detector, the clip writer and the timeline. Only the microphone is replaced.
  - Synthesized speech in a quiet room becomes one Sleep talk event, with an AAC clip that plays and starts about 3 seconds before the talking.
  - A quiet room alone produces nothing.
  - Knocking becomes Other noise.
  - Clip settings are respected: no file is kept for sounds whose clips are turned off, and clips stop at the maximum length.
  - Nothing is detected during the start delay.
  - Auto-stop is reported.
  - Low sensitivity ignores quiet talking that high sensitivity hears.
  - After a pause, such as a phone call, listening resumes on the same clock, so later sounds keep their real times.
  - Ten minutes of audio with talking every two minutes gives five Sleep talk events at the right times and ten timeline minutes. The simulator processes it about 50 times faster than real time.
- **Storage** (`SessionStoreTests`): nights saved and loaded from disk, unfinished nights closed after a crash, damaged files skipped, relabel, favorites, deleting a sound removes its clip, auto-delete keeps favorites, delete all keeps the night being recorded.
- **Formatting and Russian** (`FormatTests`, `LocalizationTests`):
  - Durations in English and Russian.
  - Russian plurals (1 ночь, 3 ночи, 5 ночей, 21 ночь).
  - The translated microphone prompt.
  - Every one of the classifier's sound classes has an English and a Russian name.
- **Translation check** (`ci/check-localization.py`): every string the compiler extracts from the code must have a Russian translation with matching arguments.

**`ui-tests`** drives the app in the simulator with demo data (`SonniherUITests`):

- **Flows** (`FlowTests`):
  - Onboarding and the microphone prompt.
  - Starting and stopping a night, then the morning report.
  - Filtering, favoriting, relabeling and deleting sounds.
  - Play all.
  - Notes, wake-up feeling and factors being saved.
  - Swipe to delete a night.
  - Exporting CSV.
  - Trends ranges.
  - Settings kept between launches.
  - Delete everything.
- **Screenshots** (`ScreenshotTests`, `RussianScreenshotTests`): every main screen in English and in Russian, published to the [`ci-screenshots` branch](https://github.com/keksich13/sonniher/tree/ci-screenshots).

The CI simulator has a working audio input, so the start and stop flow really listens for a few seconds; if a simulator ever reports no microphone, that test is skipped and the log says so. What the simulator cannot show is how detection does with real night sounds, a locked phone for hours, interruptions and battery use. The checklist below covers that.

## What only a real iPhone night can check

Use a TestFlight build. Write down the time, battery level and anything surprising.

### Before bed (10 minutes)

1. First launch: onboarding shows three pages, and "Allow microphone" shows the system prompt.
2. On the Tonight screen, choose "Start detecting: Right away" and tap **Start tracking**. The listening screen shows the clock and "Listening".
3. Talk for a few seconds, cough, and knock on the nightstand. The counters on the listening screen go up and "Last: …" updates.
4. Lock the phone for 2 minutes and talk again. Unlock: the new sound is counted. The orange microphone dot should stay on while locked.
5. Interruptions:
   - Call the phone, or set an alarm for 1 minute from now.
   - After the call or alarm ends, the status pill should say "Listening" again within about 15 seconds. If it says "Paused by another app", open the app; it should resume.
6. Hold the stop button for a second. The morning report opens. Play the clips and check the labels.

### The full night

1. Battery at start: ____ %. Plug the phone in (recommended) or not, and note which.
2. Placement: within an arm's length, bottom edge (microphone) toward you.
3. Start delay: try 20 minutes on one night and Right away on another.

### In the morning

1. Battery at end: ____ %. The app's tip estimates 10 to 20 percent for a night; this is the number to confirm.
2. Does the report show the whole night (start and end times, "in bed" duration)?
3. Open 5 to 10 clips:
   - How many have the right label?
   - Was any snoring, talking or coughing missed? A partner's account helps.
4. Note false alarms, for example a fan, traffic or a partner's sounds labeled as yours.
5. If labels are often wrong, try the other sensitivity levels on the next nights and compare.
6. Settings → Storage shows the space used. Clips take about 12 KB per second (measured in CI), so 100 clips of 15 seconds are about 18 MB.
7. Export the CSV from the Nights tab and keep it with your notes.

### Russian

1. Open iPhone Settings → Apps → Sonniher → Language → Русский (on iOS 17: Settings → Sonniher → Language), or switch the whole phone to Russian.
2. Go through Tonight, the listening screen, a report, Trends and Settings. Look for English text, cut-off words or awkward phrasing.

### Crash and edge cases

1. Start a night, then swipe the app away in the app switcher. Reopen it. The night should show "This night ended unexpectedly…" with the data up to that moment.
2. Turn on "Stop automatically after 6 h" and confirm the night ends by itself.
3. Turn on "Keep screen on" and confirm the screen stays on while listening (dimmed).

## What to send back

- Screenshots of the morning report and the list of clips.
- Battery numbers and the phone model and iOS version.
- A short list of sounds that were missed or labeled wrong, with their times.
- The exported CSV.
