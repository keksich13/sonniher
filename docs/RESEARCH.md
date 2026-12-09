# Market research: sleep sound tracking apps

Researched December 2026 from App Store listings and reviews. The goal was to see what people already expect from an app that listens overnight, so Sonniher covers the expected basics and picks a few differentiators.

## Apps reviewed

| App | Sound detection | How results are shown | Playback | Extras worth copying |
|---|---|---|---|---|
| **SnoreLab** ([App Store](https://apps.apple.com/app/snorelab-record-your-snoring/id529443604)) | Snoring (plus breathing analysis "BreathFlow", breathing rate) | Snore Score (time x intensity), per-night results, trends, night-to-night comparison | Highlights and full-night audio, pin and name samples, email clips | **Factors and remedies**: tag a night (alcohol, nasal strip, etc.) and see their effect on the score. Mark false positives as "not snoring". Apple Health. |
| **Pillow** ([App Store](https://apps.apple.com/us/app/pillow-smart-sleep-cycle-alarm/id878691772)) | On-device ML for snoring, possible apnea, sleep talking | Sleep stages, sleep score, trends (week/month/year), breathing disturbances | Recordings synced across devices | Mood on waking, notes, CSV export, smart alarm, Apple Watch |
| **Sleep Cycle** ([feature page](https://investors.sleepcycle.com/features/sleep-sounds)) | Snoring ("Who's snoring?"), sleep talk, environmental noises | Nightly report, snore frequency and intensity | Replay nightly sounds in the morning | Smart alarm, telling partner's snoring apart |
| **ShutEye** ([review](https://www.mattressclarity.com/sleep-app-reviews/shuteye-review)) | AI detection of snoring, dream talk | Graphs, sleep score after 5 nights | Play back clips | Smart alarm, sleep sounds library. Reviewers note pets and partners get mislabeled. |
| **Sleepy - Sleep Talk Recorder** ([App Store](https://apps.apple.com/us/app/id1514934748)) | Records only when sound happens, auto-calibrates to background noise, auto classifies clip type | Clip list with labels and transcripts | Play, share, delete clips | **Recording delay** (start after you fall asleep), stop time, background-noise calibration, runs with screen locked |

## What users expect (baseline)

1. One-tap start, runs all night with the screen locked, phone on charger.
2. Only sound events are saved (not 8 hours of silence), with automatic labels.
3. A morning report: when sounds happened, how many, how long snoring lasted, a single score.
4. Playback of each clip, with share and delete.
5. History and trends across nights.
6. Start delay, sensitivity / noise calibration.
7. Privacy: processing on device.

## Common complaints to avoid

- Mislabeling partner, pet or TV as the user (ShutEye review). We show the raw detected sound (for example "Dog bark") and let users relabel.
- Paywalls on basic features like playback and history. Sonniher has no paywall.
- No way to correct false positives. SnoreLab's "not snoring" marking is the fix; we add relabel and delete.

## Technical findings

- Apple's built-in **SoundAnalysis** classifier (`SNClassifierIdentifier.version1`, iOS 15+) recognizes 303 sound classes on device, including `snoring`, `speech`, `whispering`, `cough`, `sneeze`, `breathing`, `laughter`, `crying_sobbing`, `dog_bark`, `cat_meow`, `door`, `knock`, `alarm_clock`. No custom model training needed for v1, and audio never leaves the phone.
- iOS keeps an app running overnight while it records audio if `UIBackgroundModes` includes `audio` and an `AVAudioEngine` input is active.
- TestFlight builds must be made with the iOS 26 SDK (Xcode 26). GitHub's `macos-26` hosted runners have it, so CI can build and upload without a Mac.

## Positioning for Sonniher

Free, private (on device), focused on **sounds**: snoring, sleep talking, coughing, breathing disturbances and household noises, each with a clip you can play back. Not a medical device.
