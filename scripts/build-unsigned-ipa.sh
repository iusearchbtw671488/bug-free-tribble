#!/bin/bash
set -euo pipefail

PROJECT_DIR="${CM_BUILD_DIR:-${GITHUB_WORKSPACE:-$PWD}}"
BUILD_DIR="$PROJECT_DIR/build"
DERIVED_DATA_DIR="$BUILD_DIR/DerivedData"
PRODUCTS_DIR="$DERIVED_DATA_DIR/Build/Products/Release-iphoneos"
LOG_FILE="$BUILD_DIR/xcodebuild.log"
IPA_FILE="$BUILD_DIR/librcust-unsigned.ipa"

mkdir -p "$BUILD_DIR"
xcodebuild -version
xcodebuild -list -project "$PROJECT_DIR/LibrusDiary.xcodeproj"

xcodebuild \
  -project "$PROJECT_DIR/LibrusDiary.xcodeproj" \
  -scheme LibrusDiary \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED_DATA_DIR" \
  CODE_SIGN_IDENTITY= \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  build 2>&1 | tee "$LOG_FILE"

APP_PATH="$(find "$PRODUCTS_DIR" -maxdepth 1 -type d -name '*.app' -print -quit)"
if [ -z "$APP_PATH" ]; then
  echo "No iOS .app product found in $PRODUCTS_DIR" >&2
  exit 1
fi

IPA_STAGE="$(mktemp -d "$BUILD_DIR/librcust-ipa.XXXXXX")"
trap 'rm -rf "$IPA_STAGE"' EXIT
mkdir -p "$IPA_STAGE/Payload"
cp -R "$APP_PATH" "$IPA_STAGE/Payload/librcust.app"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$IPA_STAGE/Payload" "$IPA_FILE"
test -s "$IPA_FILE"
echo "Created unsigned IPA: $IPA_FILE"
