# Pacewell

A native iPhone step counter and walking companion built with SwiftUI.

## Features
- Today's steps, goal ring, history, calendar and insights (reads Apple Health)
- Walk tracking with GPS distance, pause/resume, calories and a route map
- Voice coach (spoken splits, pace, time, calories, cheers; optional headphones-only)
- Saves walks (with route) to Apple Health
- Home Screen and Lock Screen widgets, plus a Live Activity / Dynamic Island for walks
- Milestones, confetti badges, weekly report card, CSV export, Siri and Shortcuts
- AI morning tip and coaching

## Requirements
- A Mac with a recent Xcode, an iPhone, and an Apple ID (a free Personal Team works)
- A real iPhone: HealthKit, motion, GPS and Live Activities don't work fully in the simulator

## Quick start (new Mac)
1. Download or clone this repo and open `Untitled Project.xcodeproj` in Xcode.
2. For both targets (Pacewell and PacewellWidgetExtension), open Signing & Capabilities and choose your own Team.
3. Change the bundle IDs to your own, e.g. `com.yourname.pacewell` and `com.yourname.pacewell.PacewellWidget`.
4. Change the App Group (`group.com.avwenagha.stepcounter`) to your own in both entitlements files, and in `WalkShared.swift` (`SharedStore.group`).
5. If your iPhone runs an older iOS than the project's deployment target (27.2), lower it in Build Settings.
6. Plug in your iPhone, pick it as the run destination, and press Run. Trust the developer on the phone under Settings > General > VPN & Device Management.

## Keep it installed (free account)
Free Apple ID builds expire after 7 days. `scripts/pacewell-refresh.sh` rebuilds and reinstalls over Wi-Fi when run
(for example from a launchd job every few hours; it only acts if the last install is over 2 days old).
Set `PACEWELL_UDID` (find it with `xcrun devicectl list devices`) and `PACEWELL_PROJECT`, or edit the top of the script.

## Notes
- Free Apple ID builds expire after 7 days; reinstall from Xcode to renew.
- Use `timeIntervalSinceReferenceDate` for Date comparisons (avoids a missing-symbol crash on some iOS versions).
- Not medical advice; Pacewell is for general fitness tracking only.

## Roadmap
Apple Watch app, friend challenges and iCloud sync (needs a paid developer account).

## License
MIT, see [LICENSE](LICENSE).
