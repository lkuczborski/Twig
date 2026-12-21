#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
case "$MODE" in
  run|--build|--preview|--demo|--demo-welcome|--demo-details|--demo-activity|--debug|--logs|--telemetry|--verify) ;;
  *) echo "Usage: $0 [--build|--preview|--demo|--demo-welcome|--demo-details|--demo-activity|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
source "$ROOT_DIR/script/toolchain.sh"
if [[ "$MODE" == --preview || "$MODE" == --demo || "$MODE" == --demo-welcome || "$MODE" == --demo-details || "$MODE" == --demo-activity ]]; then TWIG_SWIFT_ARGS+=(-Xswiftc -DTWIG_PREVIEW); fi
APP_BUNDLE="$ROOT_DIR/dist/Twig.app"
if [[ "$MODE" != --build ]]; then /usr/bin/pkill -x Twig >/dev/null 2>&1 || true; fi
/usr/bin/swift build "${TWIG_SWIFT_ARGS[@]}"
BUILD_DIR="$(/usr/bin/swift build "${TWIG_SWIFT_ARGS[@]}" --show-bin-path)"
source "$ROOT_DIR/script/bundle.sh"
twig_stage_bundle "$BUILD_DIR/Twig" "$APP_BUNDLE"
# Without a feed the updater stays off, so a development build never replaces itself with a release.
/usr/libexec/PlistBuddy -c 'Delete :SUFeedURL' "$APP_BUNDLE/Contents/Info.plist"
twig_sign_bundle "$APP_BUNDLE" --sign - 2>/dev/null
case "$MODE" in
  --build) echo "Built $APP_BUNDLE" ;;
  run) /usr/bin/open -n "$APP_BUNDLE" ;;
  --preview) /usr/bin/open -n "$APP_BUNDLE" --args --twig-preview-window ;;
  --demo|--demo-welcome|--demo-details|--demo-activity)
    DEMO_ROOT="$(/usr/bin/python3 "$ROOT_DIR/script/make_demo.py" "$ROOT_DIR/dist/demos" "$MODE")"
    # Demo data runs in the real menu-bar app. TWIG_PREVIEW_WINDOW=1 opens the
    # fixed development window instead, which suits automated captures.
    DEMO_ARGS=(--twig-demo-root "$DEMO_ROOT")
    if [[ "${TWIG_PREVIEW_WINDOW:-0}" == 1 ]]; then DEMO_ARGS+=(--twig-preview-window); fi
    /usr/bin/open -n "$APP_BUNDLE" --args "${DEMO_ARGS[@]}"
    echo "Demo repositories and preferences: $DEMO_ROOT"
    echo "Twig is in the menu bar; click its branch icon or press Control-Shift-T."
    ;;
  --debug) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/lldb -n Twig ;;
  --logs) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate 'process == "Twig"' ;;
  --telemetry) /usr/bin/open -n "$APP_BUNDLE"; /usr/bin/log stream --info --style compact --predicate 'subsystem == "com.luku.Twig"' ;;
  --verify)
    /usr/bin/open -n "$APP_BUNDLE"
    sleep 2
    /usr/bin/pgrep -x Twig >/dev/null
    echo "Twig launched successfully. Look for the branch icon in the menu bar."
    ;;
esac
