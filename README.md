# librcust — iOS app

librcust is a native SwiftUI iOS diary app branded by vorzik. Open `LibrusDiary.xcodeproj` in Xcode on a Mac and run the `LibrusDiary` target.

## Unsigned IPA from GitHub Actions

GitHub Actions and Codemagic both call `scripts/build-unsigned-ipa.sh` to build the device app without code signing and package `librcust-unsigned.ipa`. Both also publish the Xcode build log so compiler errors can be downloaded when a build fails.

The IPA is unsigned and cannot be installed directly on an iPhone. It must be signed with a development or distribution certificate and a matching provisioning profile before installation. This workflow does not need Apple signing secrets.

## Implemented

- Polish and English UI, monochrome light/dark themes, custom vorzik mark and librcust app icon.
- Synergia sign-in using its current cookie/OAuth portal flow. Optional saved credentials are kept in the iOS Keychain; requests go from the app directly to Librus.
- Read and display data from Synergia's undocumented gateway: standard, point, descriptive and behaviour grades; grade comments and teachers; uwagi; attendance and justifications; weekly timetable; homework and agenda; messages and message details; school notices; trips, files, library loans, days off, timetable changes, completed lessons, and lucky number.
- Session refresh, pull-to-refresh, refresh on app activation, and a 15-minute foreground sync interval.
- Subject and grade-category filters, a weekday timetable with linked substitutions, and colored positive/negative/neutral markers for uwagi.
- Local notifications only for new grades, uwagi, substitutions, and absences. They use the provided GTA V alert converted to an iOS-compatible CAF during the Xcode build.

## Limits

This uses Librus's private, reverse-engineered API. Librus publishes no supported API contract, and this use may violate its terms or stop working when Librus changes its login or response formats. Some modules are disabled or unavailable depending on the school, account type, and permissions. This project has not been built or tested against a real Librus account in this Windows workspace; the environment has no Xcode or Swift compiler.

iOS may suspend the app, so background polling and local notifications cannot guarantee prompt delivery while the app is closed. Guaranteed remote push would require Librus to provide a supported push API or an always-on server. This app currently does not submit homework, upload attachments, send messages, or perform every write action in Synergia.
