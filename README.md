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
- Xcode (recent), an iPhone, an Apple ID (a free Personal Team works)
- Real device recommended: HealthKit, motion, GPS and Live Activities need it

## Setup
1. Create a new iOS App project in Xcode named Pacewell and add all `.swift` files from this folder.
2. Add a Widget Extension target named `PacewellWidget` and add the files in `PacewellWidget/`.
3. Give `WalkShared.swift` target membership in both the app and the widget extension.
4. Capabilities: HealthKit, App Groups (`group.com.avwenagha.stepcounter`), Background Modes (Audio, Location updates).
5. Info keys: Health Share and Update usage descriptions, Motion usage, Location When In Use, Supports Live Activities = YES.
6. Choose your iPhone as the run destination and press Run.

Change the bundle ID and App Group to your own values.

## Notes
- Free Apple ID builds expire after 7 days; reinstall from Xcode to renew.
- Use `timeIntervalSinceReferenceDate` for Date comparisons (avoids a missing-symbol crash on some iOS versions).
- Not medical advice; Pacewell is for general fitness tracking only.

## Roadmap
Apple Watch app, friend challenges and iCloud sync (needs a paid developer account).

## License
MIT, see [LICENSE](LICENSE).
