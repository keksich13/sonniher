# Sonniher

Sonniher is an iPhone app that listens while you sleep. It detects **snoring, sleep talking, coughing, breathing sounds and other noises**, saves a short labeled clip of each one, and shows in the morning **when** each sound happened, **how often**, and lets you **play it back**.

Everything runs on the phone with Apple's on-device sound analysis. Nothing is uploaded.

## Features

- **Overnight listening** with the screen locked; survives calls and alarms where iOS allows, and saves as it goes.
- **Automatic labels**: Snoring, Sleep talk, Cough & sneeze, Breathing, Other noise (with the specific sound, for example "Dog bark" or "Door").
- **Clips** with 3 seconds of pre-roll so you hear the start of each sound. Choose which labels keep clips.
- **Morning report**: Snore Score (0 to 100), snoring minutes, counts per label, a loudness timeline, a "when it happened" map and an hour-by-hour chart.
- **Playback**: play, scrub, play all, relabel a clip, favorite, share, delete.
- **History and trends**: every night with key stats, Snore Score and sounds per night over time.
- **Factors and remedies**: tag a night (alcohol, stuffy nose, nasal strip, mouthguard...) and see how each one changes your Snore Score.
- **Settings**: sensitivity, start delay, auto-stop, keep screen on, auto-delete old clips, CSV export.
- **English and Russian**: the app follows the iPhone's language, including the names of all 303 sounds Apple's classifier knows.

## Screenshots

CI takes fresh screenshots with demo data on every push to `main` and publishes them on the [`ci-screenshots` branch](https://github.com/keksich13/sonniher/tree/ci-screenshots).

| Tonight | Morning report | Clips | Trends | Listening |
|---|---|---|---|---|
| ![Tonight](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/en-01-tonight.png) | ![Report](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/en-04-report.png) | ![Clips](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/en-07-clips.png) | ![Trends](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/en-10-trends-factors.png) | ![Listening](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/en-13-recording.png) |
| ![Tonight](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/ru-01-tonight.png) | ![Report](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/ru-04-report.png) | ![Clips](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/ru-07-clips.png) | ![Trends](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/ru-10-trends-factors.png) | ![Listening](https://raw.githubusercontent.com/keksich13/sonniher/ci-screenshots/ru-13-recording.png) |

See [ROADMAP.md](ROADMAP.md) for what's done and what's next, and [docs/RESEARCH.md](docs/RESEARCH.md) for the market research behind it.

## Project layout

```
Sonniher/
  App/          App entry point
  Audio/        AVAudioEngine + SoundAnalysis pipeline, clip writer, night recorder, clip player
  Detection/    Event detector, noise floor, label mapping, Snore Score, trend stats (pure Swift, unit tested)
  Models/       Night, event and settings models
  Storage/      JSON + clip storage, CSV export
  Views/        SwiftUI screens
SonniherTests/  Unit tests, including end-to-end detection tests with synthesized audio
SonniherUITests/ UI flow tests and screenshots in English and Russian
project.yml     XcodeGen project definition
```

## Building

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open Sonniher.xcodeproj
```

Requires Xcode 26 (iOS 26 SDK). The app runs on iOS 17 and later. Sound detection needs a real iPhone; the simulator has no useful microphone input.

## CI and TestFlight

- **CI** (`.github/workflows/ci.yml`) builds the app and runs the unit tests on every push.
- **TestFlight** (`.github/workflows/testflight.yml`) archives, signs and uploads a build. One-time setup: [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md).

## Not a medical device

Sonniher can't diagnose sleep apnea or any other condition. If you're worried about your snoring or breathing at night, talk to a doctor.
