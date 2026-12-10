# Project workflow instructions

- Keep the Codemagic and GitHub Actions iOS build workflows in sync for every build-related change.
- Both CI workflows should call `scripts/build-unsigned-ipa.sh` so the Xcode build and unsigned IPA packaging stay identical.
- Keep the unsigned artifact named `librcust-unsigned.ipa` and publish the Xcode build log from both CI systems.
- On launch, finish restoring the Librus session and initial sync before showing the login form; show a branded loading screen during that check.
- Keep Attendance/Frekwencja as its own tab and open diary entries with in-app navigation, not modal sheets.
- Present only useful, human-readable entry details; hide API IDs, internal keys, and placeholder values such as `-1`.
