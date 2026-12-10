<img src="docs/images/icon.png" width="128" alt="오타댕 앱 아이콘: 모눈종이 위에서 초록 연필을 끌어안은 크림색 강아지">

# 오타댕

**어디서든 단축키로 맞춤법 고치기.** 연필을 든 강아지가 오타를 물어 갑니다.

어느 앱에서든 글을 선택하고 단축키를 누르면 맞춤법과 띄어쓰기를 고쳐 그 자리에 다시 넣어 주는 macOS 메뉴 막대 앱(맞춤법 검사기)입니다. 교정은 직접 연결한 AI(ChatGPT 계정, OpenAI·Claude API 키, 또는 내 Mac에서 돌리는 모델)가 합니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/history-dark.png">
  <img width="880" src="docs/images/history-light.png" alt="변경 기록 창: 고친 글에서 바뀐 부분이 빨간색으로 표시되고, 고친 곳 목록과 원문이 아래에 있다">
</picture>

## 설치

터미널에 이 한 줄을 붙여 넣습니다.

```bash
curl -fsSL https://raw.githubusercontent.com/devsehyeon/otadaeng/main/install.sh | bash
```

최신 버전을 내려받아 이 프로젝트의 서명과 Apple 공증을 확인하고, 응용 프로그램 폴더에 넣은 뒤 엽니다. 첫 실행 안내가 손쉬운 사용 권한과 AI 연결을 차례로 도와줍니다.

터미널을 쓰지 않으려면 [최신 버전](https://github.com/devsehyeon/otadaeng/releases/latest)에서 `otadaeng.zip`을 내려받아 압축을 풀고, `오타댕.app`을 응용 프로그램 폴더로 옮겨 여세요.

macOS 14 이상에서 동작하고, Apple Silicon과 Intel Mac을 모두 지원합니다. 새 버전이 나오면 앱이 알려 주고, 누르면 설치합니다.

0.1.1까지는 이름이 외않되였습니다. 외않되에서 업데이트하면 새 버전이 처음 열릴 때 `외않되.app`을 `오타댕.app`으로 바꿔 다시 엽니다. 설치 명령을 다시 실행해도 외않되를 지우고 오타댕을 넣습니다. 어느 쪽이든 설정과 기록은 그대로 남습니다.

### AI 에이전트에게 설치를 맡길 때

Claude Code나 Codex 같은 에이전트에게 이 저장소 주소를 주고 "설치해줘"라고 하면 됩니다. 에이전트는 이렇게 진행하세요.

- 소스에서 빌드하지 말고, 위의 설치 명령을 실행합니다. 사용자가 직접 빌드를 원할 때만 [직접 빌드하기](#직접-빌드하기)를 따릅니다.
- 설치가 끝나면 사용자에게 아래 두 가지를 직접 하라고 알려 줍니다. macOS가 앱이나 스크립트가 대신 하지 못하게 막아 두었습니다.
  1. **손쉬운 사용 권한 켜기:** 첫 실행 안내의 버튼을 누르면 시스템 설정이 열립니다. 목록에서 오타댕을 켭니다.
  2. **AI 연결:** 안내 창에서 ChatGPT 로그인, OpenAI·Claude API 키, OpenAI 호환 서버 중 하나를 고릅니다. 연결 방법은 [AI 연결](#ai-연결)에 있습니다.
- 그다음 아무 앱에서 글을 선택하고 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd>를 누르면 고친 글이 그 자리에 들어갑니다.

## 쓰는 법

1. 메일, 메신저, 메모 등 아무 앱에서 고칠 글을 선택합니다.
2. <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd>를 누릅니다. 단축키는 설정에서 바꿀 수 있습니다.
3. 고친 글이 선택한 자리에 들어갑니다. 고치는 동안 선택한 글 바로 아래에 강아지 말풍선이 떠서 빨간 밑줄을 긋고, 다 고치면 몇 곳을 고쳤는지 알려 줍니다. 자세한 내용은 변경 기록 창에서 볼 수 있습니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/hud-dark.gif">
  <img width="280" src="docs/images/hud-light.gif" alt="선택한 글을 가리키는 말풍선에서 강아지 얼굴이 고개를 까딱이며 '고치는 중…' 아래에 빨간 물결 밑줄을 긋고, 다 고친 뒤 눈웃음을 지으며 '2곳 고쳤습니다'를 보여 준다">
</picture>

말풍선이 뜨는 곳은 설정 › 단축키에서 선택한 글 아래, 마우스 포인터 아래, 메뉴 막대 아이콘 아래 중에서 고를 수 있습니다. 글 위치를 알려 주지 않는 앱에서는 마우스 포인터 아래에 뜹니다.

## 고치는 것과 그대로 두는 것

- **고칩니다:** 맞춤법, 띄어쓰기, 오타, 잘못 알고 쓴 단어와 관용구(예: 외않되 → 왜 안 돼, 어의없다 → 어이없다).
- **그대로 둡니다:** 말투와 어미, 줄임말, 문장 구조, 줄바꿈, 문장부호, 이모지, 영어·코드·URL. 이미 맞게 쓴 글은 바꾸지 않습니다.

교정 지시문은 [Resources/instructions.txt](Resources/instructions.txt)에 있습니다.

## 그 밖의 동작

- 클립보드에 있던 내용은 교정이 끝나면 원래대로 돌려놓습니다.
- 교정을 기다리는 동안 다른 앱으로 옮기면, 그 앱에 붙여 넣지 않고 고친 글을 클립보드에 남겨 둡니다.
- 한 번에 8,000자까지 고칠 수 있습니다.
- 변경 기록 창에서 고친 부분을 원문과 비교하고, 고친 글이나 원문을 복사하거나 기록을 지울 수 있습니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
  <img width="880" src="docs/images/settings-light.png" alt="설정 창: 왼쪽 사이드바에 일반, AI 연결, 단축키, 변경 기록 페이지가 있고, 오른쪽에 교정 준비 상태, 손쉬운 사용 권한, 업데이트 설정이 보인다">
</picture>

## 처음 실행할 때

첫 실행 안내가 세 단계로 이어집니다.

1. **손쉬운 사용 권한**: 선택한 글을 복사하고 고친 글을 붙여 넣으려면 필요합니다. 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 켭니다.
2. **AI 연결**: 아래 방법 중 하나를 고릅니다.
3. **시험해 보기**: 안내 창 안에서 단축키로 한 번 고쳐 봅니다.

## AI 연결

| 연결 방법 | 필요한 것 | 비용 |
| --- | --- | --- |
| ChatGPT 계정 | ChatGPT 로그인 | 내 ChatGPT 플랜 사용량에서 빠집니다 |
| OpenAI API 키 | [OpenAI API 키](https://platform.openai.com/api-keys) | 쓴 만큼 API 요금 |
| Claude API 키 | [Claude API 키](https://platform.claude.com/settings/keys) | 쓴 만큼 API 요금 |
| OpenAI 호환 서버 | 서버 주소, 필요하면 키 | 서버에 따라 다름 |

OpenAI 호환 서버는 Gemini, OpenRouter, Ollama, LM Studio를 바로 고를 수 있습니다. Ollama나 LM Studio로 내 Mac에서 모델을 돌리면 글이 Mac 밖으로 나가지 않습니다. 모델은 설정의 AI 연결 페이지에서 고릅니다.

## 개인정보

- 선택한 글은 내가 연결한 AI 서비스로만 보냅니다.
- 업데이트를 확인할 때는 GitHub에서 새 버전 정보를 받아 오기만 하고, 글이나 기록은 보내지 않습니다. 자동 확인은 처음에 물어보고, 설정에서 끌 수 있습니다.
- API 키와 ChatGPT 로그인 정보는 macOS 키체인에 저장합니다.
- 변경 기록은 `~/Library/Application Support/Spellcheck/history.json`에 내 계정만 읽을 수 있게 저장합니다. 설정에서 기록을 끄거나 모두 지울 수 있습니다.
- 로그(`~/Library/Logs/Spellcheck.log`)에는 어느 앱에서 몇 글자를 고쳤는지, 걸린 시간과 오류 같은 동작만 남기고 글 내용은 남기지 않습니다.

## 직접 빌드하기

필요한 것:

- macOS 14 이상
- Xcode 26 이상. 앱 아이콘을 Icon Composer 파일에서 만들 때 Xcode의 `actool`이 필요합니다. Command Line Tools만 있으면 아이콘 없이 빌드됩니다.

```bash
git clone https://github.com/devsehyeon/otadaeng.git
cd otadaeng
scripts/build-app.sh
open build/오타댕.app
```

빌드 스크립트는 키체인에 있는 첫 번째 "Apple Development" 인증서로 앱에 서명하고, 인증서가 없으면 ad-hoc 서명을 합니다. 다른 인증서를 쓰려면 `SIGN_IDENTITY`를 지정하세요.

```bash
SIGN_IDENTITY="Apple Development: 이름 (팀 ID)" scripts/build-app.sh
```

macOS는 손쉬운 사용 권한을 앱의 서명에 묶어 둡니다. ad-hoc 서명으로 빌드하면 다시 빌드할 때마다 서명이 바뀌어서, 시스템 설정에서 권한을 다시 켜야 할 수 있습니다.

## 개발

Swift Package입니다. Xcode에서 `Package.swift`를 열거나 터미널에서 빌드합니다. 코드 안에서는 앱을 `Spellcheck`라고 부릅니다.

```bash
swift build
swift test
```

| 하고 싶은 일 | 방법 |
| --- | --- |
| 모든 화면을 PNG로 확인 | `swift run Spellcheck --snapshot <폴더>`. 예시 데이터로 라이트·다크 모드 화면을 그립니다. 메뉴 막대 아이콘, 단축키, 키체인, 네트워크는 쓰지 않습니다. |
| README 그림 다시 만들기 | `scripts/build-app.sh` 후 `build/오타댕.app/Contents/MacOS/Spellcheck --snapshot <폴더>`. 앱 번들 안에서 실행해야 진짜 앱 아이콘이 나옵니다. `window-*.png`가 창 전체 그림이고, `hud-*.gif`가 교정 중 강아지 애니메이션입니다. |
| 교정 품질 재기 | `OPENAI_API_KEY=... python3 eval/quiz.py <모델>`. [eval/cases.py](eval/cases.py)의 문제로 지시문을 채점합니다. `INSTRUCTIONS=<파일>`로 다른 지시문과 비교할 수 있습니다. |
| 앱 아이콘 다시 그리기 | `swift scripts/make-icon.swift`. `Resources/mascot.png`(배경을 뺀 강아지 그림)와 모눈종이로 `Resources/AppIcon.icon`의 레이어를 새로 그립니다. |
| 메뉴 막대 아이콘 다시 그리기 | `swift scripts/make-menubar-icon.swift`. `Resources/mascot.png`의 선에서 머리만 남겨 `Resources/MenuBar`의 1x·2x 이미지를 새로 그립니다. |
| 교정 중 강아지 다시 그리기 | `swift scripts/make-hud-mascot.swift`. `Resources/mascot.png`에서 강아지 얼굴만 오려 평소, 눈 감은, 눈웃음 얼굴을 만들고 `Resources/HUD`에 1x·2x로 저장합니다. |
| 배포판 만들기 | `scripts/release.sh`. Apple Silicon과 Intel 겸용으로 빌드해 Developer ID로 서명하고 Apple 공증을 받아, `build/otadaeng-<버전>.zip`, 설치 스크립트가 받는 `build/otadaeng.zip`, 업데이트 정보 `build/appcast.xml`을 만듭니다. 처음 한 번 필요한 인증서와 키는 스크립트 맨 위에 적어 두었습니다. |

윈도우판은 아직 없습니다. 만들어 보고 싶다면 이슈로 알려 주세요. 교정 지시문과 평가 문제는 운영체제와 상관없이 그대로 쓸 수 있습니다.

## 라이선스

[MIT](LICENSE)

ChatGPT와 OpenAI, Claude, Gemini 등은 각 회사의 상표입니다. 이 프로젝트는 그 회사들과 관계가 없습니다.
