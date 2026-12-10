# Project workflow instructions

- Keep the Codemagic and GitHub Actions iOS build workflows in sync for every build-related change.
- Both CI workflows should call `scripts/build-unsigned-ipa.sh` so the Xcode build and unsigned IPA packaging stay identical.
- Keep the unsigned artifact named `librcust-unsigned.ipa` and publish the Xcode build log from both CI systems.
