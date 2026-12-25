#!/usr/bin/env bash
set -euo pipefail
MODE="${1:-run}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="FamilyRx"
BUNDLE_ID="org.sweenlab.familyrx"
BUILD_DIR="${FAMILYRX_DERIVED_DATA:-$ROOT_DIR/DerivedData}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
# Stop only a running development copy of this exact product.
pkill -f "$BUILD_DIR/Build/Products/Debug/FamilyRx.app/Contents/MacOS/FamilyRx" >/dev/null 2>&1 || true
extra_args=()
if [[ -n "${FAMILYRX_SWIFT_FLAGS:-}" ]]; then extra_args+=("OTHER_SWIFT_FLAGS=$FAMILYRX_SWIFT_FLAGS"); fi
xcodebuild -project "$ROOT_DIR/FamilyRx.xcodeproj" -scheme FamilyRx -configuration Debug -destination 'platform=macOS' -derivedDataPath "$BUILD_DIR" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual ONLY_ACTIVE_ARCH=YES "${extra_args[@]}" build
APP_BUNDLE="$BUILD_DIR/Build/Products/Debug/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
case "$MODE" in
    run) /usr/bin/open -n "$APP_BUNDLE" ;;
    --debug|debug) lldb -- "$APP_BINARY" ;;
    --logs|logs) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\"" ;;
    --telemetry|telemetry) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\"" ;;
    --verify|verify) /usr/bin/open -n "$APP_BUNDLE"; sleep 2; pgrep -x "$APP_NAME" >/dev/null ;;
    *) echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
