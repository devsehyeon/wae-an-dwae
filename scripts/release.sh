#!/usr/bin/env bash
# Builds the download for GitHub Releases: 오타댕.app signed with a Developer ID,
# notarized by Apple, with the ticket stapled, zipped as build/otadaeng-<version>.zip
# and again as build/otadaeng.zip, the name install.sh downloads from the latest release.
# A notarized app opens without a Gatekeeper warning, and because the signature stays
# the same across versions, macOS keeps the Accessibility permission after updates.
# It also writes build/appcast.xml, the update feed the app's Sparkle reads from the
# latest release (SUFeedURL in Resources/Info.plist).
#
# For each release: raise CFBundleShortVersionString and CFBundleVersion in
# Resources/Info.plist, run this script, then attach both zips and appcast.xml to a GitHub
# release tagged v<version>. The script prints the gh command.
#
# One-time setup, with a paid Apple Developer account:
#   1. A "Developer ID Application" certificate in the login keychain: Xcode > Settings >
#      Accounts > Manage Certificates > + > Developer ID Application.
#   2. Notary credentials saved in the keychain under a profile name:
#        xcrun notarytool store-credentials spellcheck-notary
#      It asks for an Apple ID with an app-specific password and the team ID, or for an
#      App Store Connect API key.
#   3. The Sparkle key that signs updates, in the keychain under the account "wae-an-dwae"
#      (.build/artifacts/sparkle/Sparkle/bin/generate_keys --account wae-an-dwae). The
#      account keeps the app's first name, 외않되; only the keychain sees it.
#      Its public half is SUPublicEDKey in Info.plist. Back it up: without it, apps already
#      installed can't take updates (generate_keys --account wae-an-dwae -x <file>).
#
# Environment:
#   SIGN_IDENTITY   signing identity; default: the first "Developer ID Application" one
#   SIGN_KEYCHAIN   keychain file that holds the certificate, when it isn't in the login
#                   keychain (it must be unlocked: security unlock-keychain <file>)
#   NOTARY_PROFILE  notarytool keychain profile; default: spellcheck-notary
#   NOTARY_KEYCHAIN keychain file that holds that profile; default: the login keychain
#   GITHUB_REPO     owner/name the release goes to; default: devsehyeon/otadaeng
#   NOTARIZE=0      sign and zip without notarizing, to try the steps; the zip's and the
#                   feed's names then end in -unnotarized so they aren't uploaded by mistake
set -euo pipefail
cd "$(dirname "$0")/.."

notarize=${NOTARIZE:-1}
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning ${SIGN_KEYCHAIN:+"$SIGN_KEYCHAIN"} | awk -F'"' '/Developer ID Application/ {print $2; exit}')}
if [[ -z "$identity" ]]; then
  echo "error: no Developer ID Application certificate in the keychain; see the top of $0" >&2
  exit 1
fi
profile=${NOTARY_PROFILE:-spellcheck-notary}
notary_auth=(--keychain-profile "$profile" ${NOTARY_KEYCHAIN:+--keychain "$NOTARY_KEYCHAIN"})
repo=${GITHUB_REPO:-devsehyeon/otadaeng}
plist() { /usr/libexec/PlistBuddy -c "Print :$1" Resources/Info.plist; }
version=$(plist CFBundleShortVersionString)
build=$(plist CFBundleVersion)
name=$(plist CFBundleName)
app="build/$name.app"
slug=otadaeng
sparkle_account=wae-an-dwae
sparkle_bin=.build/artifacts/sparkle/Sparkle/bin

RELEASE=1 SIGN_IDENTITY="$identity" scripts/build-app.sh
codesign --verify --strict --verbose=2 "$app"

if [[ "$notarize" == 1 ]]; then
  zip=build/$slug-$version.zip
  feed=build/appcast.xml
  rm -f "$zip"
  ditto -c -k --keepParent "$app" "$zip"
  echo "notarizing (this usually takes a few minutes)…"
  result=$(xcrun notarytool submit "$zip" "${notary_auth[@]}" --wait --output-format json)
  status=$(plutil -extract status raw -o - - <<<"$result")
  if [[ "$status" != Accepted ]]; then
    echo "error: notarization finished with status $status" >&2
    id=$(plutil -extract id raw -o - - <<<"$result")
    xcrun notarytool log "$id" "${notary_auth[@]}" >&2
    exit 1
  fi
  # Staple the ticket to the app so it opens without asking Apple, then zip it again.
  xcrun stapler staple "$app"
  spctl --assess --type execute --verbose=2 "$app"
  rm "$zip"
else
  zip=build/$slug-$version-unnotarized.zip
  feed=build/appcast-unnotarized.xml
  rm -f "$zip"
fi

ditto -c -k --keepParent "$app" "$zip"

# The update feed: one item for this version, signed with the Sparkle key. Sparkle only
# needs the newest version, and every release carries its own appcast.xml.
signature=$("$sparkle_bin/sign_update" --account "$sparkle_account" "$zip")
cat > "$feed" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$name</title>
    <item>
      <title>$version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(plist LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/$repo/releases/tag/v$version</sparkle:fullReleaseNotesLink>
      <enclosure url="https://github.com/$repo/releases/download/v$version/$slug-$version.zip"
                 type="application/octet-stream" $signature/>
    </item>
  </channel>
</rss>
XML

shasum -a 256 "$zip"
echo "release: $zip"
echo "feed:    $feed"
if [[ "$notarize" == 1 ]]; then
  # The same zip under a name without the version, so .../releases/latest/download/otadaeng.zip
  # always points at the newest one (install.sh).
  latest=build/$slug.zip
  cp "$zip" "$latest"
  echo "publish: gh release create v$version $zip $latest $feed --repo $repo --title $version --notes-file <notes>"
fi
