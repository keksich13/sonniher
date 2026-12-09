# Sonniher roadmap

Native iPhone app (Swift, SwiftUI, iOS 17+) that listens overnight, detects snoring, sleep talking and other sounds, saves labeled clips and shows when and how often each sound happened. Based on [docs/RESEARCH.md](docs/RESEARCH.md).

Status: [x] done, [ ] to do.

## Milestone 0: Foundation
- [x] Market research
- [ ] XcodeGen project (`project.yml`), app icon, Info.plist with microphone and background-audio keys
- [ ] GitHub Actions CI: build and unit tests on a macOS 26 runner

## Milestone 1: Overnight listening
- [ ] Audio session for recording with screen locked (background audio mode)
- [ ] Microphone permission flow
- [ ] Recover from interruptions (calls, alarms, Siri) and audio route changes
- [ ] Background noise calibration (adaptive noise floor)
- [ ] Start delay ("start detecting after 20 min") and auto-stop after N hours
- [ ] Crash-safe: the night is saved as it goes; an interrupted night is closed on next launch

## Milestone 2: Sound detection
- [ ] On-device classification with Apple SoundAnalysis (303 built-in classes)
- [ ] Map raw classes to Sonniher labels: Snoring, Sleep talk, Cough & sneeze, Breathing (gasps, heavy breathing), Other noise (with the specific sound, for example "Dog bark")
- [ ] Event detector: loudness gate over the noise floor, confidence threshold, per-label hold time so a snoring episode is one event
- [ ] Sensitivity setting (low, medium, high)
- [ ] Unit tests for the detector, label mapping and scores

## Milestone 3: Clip recording
- [ ] 3 s pre-roll ring buffer so clips include the start of the sound
- [ ] AAC (.m4a) clip per event, capped length; long snoring episodes keep counting after the clip cap
- [ ] Choose which labels save clips

## Milestone 4: Morning report
- [ ] Night summary: time in bed, events per label, snoring minutes, Snore Score (0 to 100)
- [ ] Timeline chart: loudness per minute colored by the sound heard, event markers
- [ ] Event list with time, label, detected sound, duration, loudness

## Milestone 5: Playback
- [ ] Play, pause, scrub any clip; "play all" for a label
- [ ] Relabel a clip (fixes false positives), favorite, share, delete

## Milestone 6: History and trends
- [ ] Nights list with key stats
- [ ] Trends: Snore Score and events per night over time
- [ ] Factors and remedies tags per night (alcohol, late meal, congestion, nasal strip...) and their effect on the Snore Score
- [ ] Notes and wake-up rating

## Milestone 7: Settings, storage, privacy
- [ ] Onboarding with phone placement tips
- [ ] Storage use, auto-delete old clips (favorites kept), delete everything
- [ ] CSV export of events
- [ ] "Not a medical device" note

## Milestone 8: TestFlight
- [ ] Release workflow: archive, sign with App Store Connect API key (cloud signing), upload to TestFlight
- [ ] Setup guide: [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md)
- [ ] First build processed in TestFlight (needs Apple Developer account secrets, see guide)

## Later (not in v1)
- Apple Health: write time in bed
- Smart alarm and Live Activity on the Lock Screen
- Telling the user's snoring apart from a partner's or a pet's
- Custom Core ML model trained on real overnight clips for better sleep-talk accuracy
- iCloud backup of clips
