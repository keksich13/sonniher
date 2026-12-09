# Sonniher roadmap

Native iPhone app (Swift, SwiftUI, iOS 17+) that listens overnight, detects snoring, sleep talking and other sounds, saves labeled clips and shows when and how often each sound happened. Based on [docs/RESEARCH.md](docs/RESEARCH.md).

Status: [x] done, [ ] to do. "Done" means built, unit tested and checked in the simulator; overnight behavior still needs a real-iPhone test night (see Milestone 9).

## Milestone 0: Foundation
- [x] Market research
- [x] XcodeGen project (`project.yml`), app icon, Info.plist with microphone and background-audio keys
- [x] GitHub Actions CI: build and unit tests on a macOS 26 runner
- [x] Screenshot job: UI test walks the app with demo data and uploads screenshots

## Milestone 1: Overnight listening
- [x] Audio session for recording with screen locked (background audio mode)
- [x] Microphone permission flow
- [x] Recover from interruptions (calls, alarms, Siri) and audio route changes
- [x] Background noise calibration (adaptive noise floor)
- [x] Start delay ("start detecting after 20 min") and auto-stop after N hours
- [x] Crash-safe: the night is saved as it goes; an interrupted night is closed on next launch

## Milestone 2: Sound detection
- [x] On-device classification with Apple SoundAnalysis (303 built-in classes)
- [x] Map raw classes to Sonniher labels: Snoring, Sleep talk, Cough & sneeze, Breathing (gasps, heavy breathing), Other noise (with the specific sound, for example "Dog bark")
- [x] Event detector: loudness gate over the noise floor, confidence threshold, per-label hold time so a snoring episode is one event
- [x] Sensitivity setting (low, medium, high)
- [x] Unit tests for the detector, label mapping and scores

## Milestone 3: Clip recording
- [x] 3 s pre-roll ring buffer so clips include the start of the sound
- [x] AAC (.m4a) clip per event, capped length; long snoring episodes keep counting after the clip cap
- [x] Choose which labels save clips

## Milestone 4: Morning report
- [x] Night summary: time in bed, events per label, snoring minutes, Snore Score (0 to 100)
- [x] Timeline chart: loudness per minute colored by the sound heard, event markers
- [x] Event list with time, label, detected sound, duration, loudness

## Milestone 5: Playback
- [x] Play, pause, scrub any clip; "play all" for a label
- [x] Relabel a clip (fixes false positives), favorite, share, delete

## Milestone 6: History and trends
- [x] Nights list with key stats
- [x] Trends: Snore Score and events per night over time
- [x] Factors and remedies tags per night (alcohol, late meal, congestion, nasal strip...) and their effect on the Snore Score
- [x] Notes and wake-up rating

## Milestone 7: Settings, storage, privacy
- [x] Onboarding with phone placement tips
- [x] Storage use, auto-delete old clips (favorites kept), delete everything
- [x] CSV export of events
- [x] "Not a medical device" note

## Milestone 8: TestFlight
- [x] Release workflow: archive, sign with App Store Connect API key (cloud signing), upload to TestFlight
- [x] Setup guide: [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md)
- [ ] First build processed in TestFlight (needs Apple Developer account secrets, see guide)

## Milestone 8b: Russian and testing
- [x] Russian translation of every screen, the microphone prompt and all 303 sound names; the app follows the iPhone's language
- [x] CI check that fails when a string has no Russian translation
- [x] End-to-end detection tests: synthesized speech, knocks and a quiet room run through the real classifier, detector and clip writer
- [x] Storage, formatting and localization unit tests
- [x] UI flow tests (onboarding, start and stop, report actions, notes, settings, history, trends, export) and screenshots in both languages

## Milestone 9: Real-device validation
- [ ] First full night on an iPhone via TestFlight: check battery use, that listening survives locking, and label accuracy
- [ ] Tune sensitivity thresholds and hold times from real clips
- [ ] Check behavior after a phone call or alarm interrupts listening

## Later (not in v1)
- Apple Health: write time in bed
- Smart alarm and Live Activity on the Lock Screen
- Telling the user's snoring apart from a partner's or a pet's
- Custom Core ML model trained on real overnight clips for better sleep-talk accuracy
- iCloud backup of clips
