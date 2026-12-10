#!/usr/bin/env bash
# Builds build/<CFBundleName>.app (build/오타댕.app) and signs it.
# Signs with the first "Apple Development" identity so macOS keeps the
# Accessibility permission across rebuilds; set SIGN_IDENTITY to override,
# or SIGN_IDENTITY=- for an ad-hoc signature. SIGN_KEYCHAIN names a keychain file
# to take the identity from instead of the login keychain.
# scripts/release.sh sets RELEASE=1: a universal binary for Apple silicon and Intel,
# signed with the hardened runtime and a secure timestamp, as notarization requires.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${RELEASE:-0}" == 1 ]]; then
  build_options=(-c release --arch arm64 --arch x86_64)
  sign_options=(--options runtime --timestamp)
else
  build_options=(-c release)
  sign_options=()
fi
swift build "${build_options[@]}"
bin_path=$(swift build "${build_options[@]}" --show-bin-path)

app="build/$(/usr/libexec/PlistBuddy -c "Print :CFBundleName" Resources/Info.plist).app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_path/Spellcheck" "$app/Contents/MacOS/Spellcheck"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/instructions.txt "$app/Contents/Resources/instructions.txt"
# The menu bar icon faces (scripts/make-menubar-icon.swift) and the correction bubble's dog
# (scripts/make-hud-mascot.swift).
cp Resources/MenuBar/*.png Resources/HUD/*.png "$app/Contents/Resources/"

# The icon is an Icon Composer file; actool (full Xcode) turns it into Assets.car
# for macOS 26+ and AppIcon.icns for older systems. Its paths are absolute: actool hands
# the work to a shared helper that may resolve relative paths against another project.
if xcrun --find actool >/dev/null 2>&1; then
  xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$PWD/$app/Contents/Resources" \
    --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon \
    --output-partial-info-plist "$PWD/build/icon-info.plist" >/dev/null
else
  echo "warning: actool not found (needs Xcode); building without the app icon" >&2
fi

# Sparkle, which installs updates (Sources/Spellcheck/Updates.swift).
mkdir -p "$app/Contents/Frameworks"
ditto "$bin_path/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"

identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}
sign() {
  # bash 3.2 (macOS's own) treats an empty array as unset under set -u, hence the +.
  codesign --force ${sign_options[@]+"${sign_options[@]}"} ${SIGN_KEYCHAIN:+--keychain "$SIGN_KEYCHAIN"} \
    --sign "${identity:--}" "$@"
}
# From the inside out: Sparkle's helpers, Sparkle itself, then the app.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
sign "$app"
echo "built $app (signed: ${identity:--})"
