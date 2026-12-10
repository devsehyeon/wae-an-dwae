#!/bin/bash
# Installs 오타댕 from the latest GitHub release:
#
#   curl -fsSL https://raw.githubusercontent.com/devsehyeon/otadaeng/main/install.sh | bash
#
# Downloads the app, checks that it is signed with this project's Developer ID and
# notarized by Apple, puts it in /Applications (~/Applications when /Applications isn't
# writable) and opens it. Running it again installs the newest version over the old one,
# and replaces a copy installed under the app's first name, 외않되.
#
# Environment:
#   INSTALL_DIR  folder to install into instead of /Applications
set -euo pipefail

repo=devsehyeon/otadaeng
team=RN6SHJPKHL
bundle_id=com.devsehyeon.spellcheck
app_name=오타댕.app
old_app_name=외않되.app
url=https://github.com/$repo/releases/latest/download/otadaeng.zip

fail() {
  printf '설치하지 못했습니다: %s\n' "$*" >&2
  exit 1
}

[[ "$(uname -s)" == Darwin ]] || fail "macOS에서만 쓸 수 있는 앱입니다."
macos=$(sw_vers -productVersion)
(( ${macos%%.*} >= 14 )) || fail "macOS 14 이상이 필요합니다. 이 Mac은 $macos입니다."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "오타댕 최신 버전을 내려받는 중…"
curl -fsSL --retry 3 -o "$work/app.zip" "$url" || fail "내려받지 못했습니다 ($url)."
ditto -x -k "$work/app.zip" "$work/unzipped" || fail "압축을 풀지 못했습니다."
app="$work/unzipped/$app_name"
[[ -d "$app" ]] || fail "내려받은 파일에 $app_name이 없습니다."

# Only an app this project signed and Apple notarized gets installed.
codesign --verify --deep --strict "$app" 2>/dev/null || fail "앱 서명이 올바르지 않습니다."
signature=$(codesign -dvv "$app" 2>&1)
grep -qx "TeamIdentifier=$team" <<<"$signature" || fail "이 프로젝트가 서명한 앱이 아닙니다."
spctl --assess --type execute "$app" 2>/dev/null || fail "Apple 공증을 확인하지 못했습니다."

dir=${INSTALL_DIR:-/Applications}
if [[ -z "${INSTALL_DIR:-}" && ! -w "$dir" ]]; then
  dir="$HOME/Applications"
fi
mkdir -p "$dir"
target="$dir/$app_name"
old="$dir/$old_app_name"
bundle_id_of() { /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$1/Contents/Info.plist" 2>/dev/null; }

# A running copy is quit first so it can be replaced. It is found by the app's executable
# rather than its path: a Korean folder name can be stored in another Unicode form than
# the one written here.
if pgrep -f "\.app/Contents/MacOS/Spellcheck" >/dev/null; then
  osascript -e "tell application id \"$bundle_id\" to quit" >/dev/null 2>&1 || true
  sleep 2
  pkill -f "\.app/Contents/MacOS/Spellcheck" 2>/dev/null || true
fi
rm -rf "$target"
ditto "$app" "$target"
# Versions up to 0.1.1 were called 외않되. Left in place, the old copy would still show up
# in Spotlight and Launchpad and open the old version, so it goes.
if [[ -d "$old" && "$(bundle_id_of "$old")" == "$bundle_id" ]]; then
  rm -rf "$old"
  echo "예전 이름으로 설치된 $old_app_name을 지웠습니다. 설정과 기록은 그대로 남아 있습니다."
fi
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$target/Contents/Info.plist")
echo "설치했습니다: $target (버전 $version)"

open "$target"
cat <<'EOF'

처음 실행하면 안내 창이 열립니다. 다음 두 가지는 macOS가 앱이나 스크립트가 대신 하지
못하게 막아 두어서, 직접 해야 합니다.
  1. 손쉬운 사용 권한 켜기: 안내 창의 버튼으로 시스템 설정을 열고 목록에서 오타댕을 켭니다.
  2. AI 연결: ChatGPT 로그인, OpenAI·Claude API 키, 또는 Ollama 같은 내 Mac의 모델 중
     하나를 고릅니다.
그다음 아무 앱에서 글을 선택하고 ⇧⌘S를 누르면 고친 글이 그 자리에 들어갑니다.
EOF
