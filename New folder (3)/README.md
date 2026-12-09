# Dziennik — iOS app

This is a native SwiftUI iOS app project. Open `LibrusDiary.xcodeproj` in Xcode on a Mac, select an iPhone simulator or device, choose a signing team, then run the `LibrusDiary` target.

## Implemented

- Polish and English UI, monochrome light/dark themes.
- Synergia sign-in using its current cookie/OAuth portal flow. Optional saved credentials are kept in the iOS Keychain; requests go from the app directly to Librus.
- Read and display data from Synergia's undocumented gateway: standard, point, descriptive and behaviour grades; grade comments and teachers; uwagi; attendance and justifications; weekly timetable; homework and agenda; messages and message details; school notices; trips, files, library loans, days off, timetable changes, completed lessons, and lucky number.
- Session refresh, pull-to-refresh, refresh on app activation, and a 15-minute foreground sync interval.
- Local notifications for newly observed records after the initial sync, subject to notification permission.

## Limits

This uses Librus's private, reverse-engineered API. Librus publishes no supported API contract, and this use may violate its terms or stop working when Librus changes its login or response formats. Some modules are disabled or unavailable depending on the school, account type, and permissions. This project has not been built or tested against a real Librus account in this Windows workspace; the environment has no Xcode or Swift compiler.

iOS may suspend the app, so background polling and local notifications cannot guarantee prompt delivery while the app is closed. Guaranteed remote push would require Librus to provide a supported push API or an always-on server. This app currently does not submit homework, upload attachments, send messages, or perform every write action in Synergia.
