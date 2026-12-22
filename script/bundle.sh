# Shared bundle staging for development and distribution. Source after ROOT_DIR is set.
# Signing remains explicit in the calling workflow.
SPARKLE_DIR="$ROOT_DIR/.build/artifacts/sparkle/Sparkle"

twig_stage_bundle() {
    local binary="$1" app_bundle="$2"
    local sparkle="$SPARKLE_DIR/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
    [[ -d "$sparkle" ]] || { echo "Missing Sparkle.framework. Run swift package resolve first." >&2; return 1; }
    [[ -x "$binary" ]] || { echo "Missing executable: $binary" >&2; return 1; }
    [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]] || {
        echo "Missing app icon. Run ./script/make_icons.sh first." >&2; return 1;
    }
    mkdir -p "$app_bundle/Contents/MacOS" "$app_bundle/Contents/Resources"
    cp "$binary" "$app_bundle/Contents/MacOS/Twig"
    cp "$ROOT_DIR/Support/Info.plist" "$app_bundle/Contents/Info.plist"
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$app_bundle/Contents/Resources/AppIcon.icns"
    cp "$ROOT_DIR/LICENSE" "$app_bundle/Contents/Resources/LICENSE"
    # Agent icons shown when the agent's own app is not installed.
    rm -rf "$app_bundle/Contents/Resources/SourceIcons"
    mkdir -p "$app_bundle/Contents/Resources/SourceIcons"
    cp "$ROOT_DIR"/Resources/SourceIcons/*.png "$ROOT_DIR/Resources/SourceIcons/README.md" \
        "$app_bundle/Contents/Resources/SourceIcons/"
    cp "$SPARKLE_DIR/LICENSE" "$app_bundle/Contents/Resources/Sparkle-LICENSE"
    rm -rf "$app_bundle/Contents/Frameworks"
    mkdir -p "$app_bundle/Contents/Frameworks"
    /usr/bin/ditto "$sparkle" "$app_bundle/Contents/Frameworks/Sparkle.framework"
    # Sparkle needs its XPC services only in sandboxed apps, and Twig is not sandboxed.
    rm -rf "$app_bundle/Contents/Frameworks/Sparkle.framework/XPCServices" \
        "$app_bundle/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"
    chmod +x "$app_bundle/Contents/MacOS/Twig"
    /usr/bin/plutil -lint "$app_bundle/Contents/Info.plist" >/dev/null
}

# Signs nested code first, as Sparkle requires; codesign --deep would sign it incorrectly.
# Usage: twig_sign_bundle <app> <codesign options, including --sign>...
twig_sign_bundle() {
    local app_bundle="$1" code
    shift
    local sparkle="$app_bundle/Contents/Frameworks/Sparkle.framework"
    for code in "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" "$sparkle" "$app_bundle"; do
        /usr/bin/codesign --force "$@" "$code" || return 1
    done
}
