<div align="center">
  <img src="docs/images/icon.png" width="120" alt="오타댕 앱 아이콘: 모눈종이 위에서 초록 연필을 끌어안은 크림색 강아지">

  <h1>오타댕</h1>

  <p>
    <strong>어디서든 단축키 한 번으로 끝내는 macOS 한국어 맞춤법 검사기</strong><br>
    연필을 든 강아지가 말투는 그대로 두고, 오타와 띄어쓰기만 물어 갑니다.
  </p>

  <p>
    <a href="https://github.com/devsehyeon/otadaeng/releases/latest"><img src="https://img.shields.io/github/v/release/devsehyeon/otadaeng?label=Release&style=flat-square&color=5a9b75" alt="최신 버전"></a>
    <img src="https://img.shields.io/badge/macOS-14%2B%20%C2%B7%20Universal-333333?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 이상, Apple Silicon 및 Intel 지원">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-6c757d?style=flat-square" alt="MIT License"></a>
  </p>

  <p>
    <a href="#특징">특징</a> ·
    <a href="#사용법">사용법</a> ·
    <a href="#설치">설치</a> ·
    <a href="#ai-연결">AI 연결</a> ·
    <a href="#개인정보-보호">개인정보 보호</a> ·
    <a href="#직접-빌드하기">직접 빌드</a>
  </p>

  <br>

  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hud-dark.gif">
    <img width="280" src="docs/images/hud-light.gif" alt="선택한 글을 가리키는 말풍선에서 강아지 얼굴이 고개를 까딱이며 '고치는 중…' 아래에 빨간 물결 밑줄을 긋고, 다 고친 뒤 눈웃음을 지으며 '2곳 고쳤습니다'를 보여 준다">
  </picture>
</div>

<br>

맞춤법을 확인하려고 글을 복사해 웹 검사기에 붙여 넣고 다시 가져오는 번거로움을 없앴습니다.
Slack, 메일, 메모, 브라우저 등 macOS 어느 앱에서든 글을 선택하고 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd>만 누르면, 연결해 둔 AI가 맞춤법과 띄어쓰기를 고쳐 그 자리에 바로 넣어 줍니다.

---

## 특징

- **말투는 그대로, 틀린 곳만 교정** — AI에게 맞춤법을 부탁할 때 문장을 멋대로 다듬거나 말투를 바꾸는 일을 막았습니다. 반말·존댓말, `~용`·`ㅋㅋ` 같은 표현, 줄바꿈, 문장부호, 이모지, 영어·코드·URL은 그대로 두고 오타·띄어쓰기·잘못 쓴 단어만 고칩니다.
- **내 AI를 자유롭게 연결** — 쓰던 ChatGPT 계정에 로그인하거나 OpenAI·Claude·Gemini·OpenRouter API 키를 연결할 수 있습니다. Ollama나 LM Studio로 내 Mac에서 직접 모델을 돌리면 글이 외부로 나가지 않습니다.
- **작업 흐름을 해치지 않는 동작** — 교정이 끝나면 클립보드에 있던 원래 내용을 자동으로 돌려놓습니다. 기다리는 동안 다른 앱으로 창을 옮기면 엉뚱한 곳에 덮어쓰지 않고, 고친 글을 클립보드에 안전하게 남겨 둡니다.
- **한눈에 보는 교정 과정과 변경 기록** — 선택한 글 바로 아래에 강아지 말풍선이 떠서 진행 상태를 알려 주고, 변경 기록 창에서 원문과 고친 부분을 비교하거나 복사할 수 있습니다.
- **Apple 공증 및 자동 업데이트** — Apple Silicon과 Intel Mac을 모두 지원하는 macOS 네이티브 메뉴 막대 앱입니다. Apple 공증을 거쳤으며, 새 버전이 나오면 앱 안에서 바로 업데이트할 수 있습니다.

### 어떻게 고쳐 주나요?

| 입력 | 교정 결과 | 비고 |
| --- | --- | --- |
| `이거 외않되? 어의없네 ㅋㅋ` | `이거 왜 안 돼? 어이없네 ㅋㅋ` | 오타·관용구 교정, `ㅋㅋ` 유지 |
| `감기 빨리 낳으세요! 넵 알겠습니당` | `감기 빨리 나으세요! 넵 알겠습니당` | 오용 표현 교정, `~당` 말투 유지 |
| `일해라 절해라 하지 마` | `이래라저래라 하지 마` | 소리 나는 대로 잘못 쓴 표현 교정 |
| `PR #123 리뷰 부탁드립니다 https://github.com/foo/bar` | *(변경 없음)* | 영어·코드·URL·맞는 문장 유지 |

> 전체 교정 기준은 [Resources/instructions.txt](Resources/instructions.txt)에서 확인할 수 있습니다.

---

## 사용법

1. 메일, 메신저, 메모 등 아무 앱에서 고칠 글을 선택합니다. *(한 번에 최대 8,000자)*
2. <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd>를 누릅니다. *(단축키는 `설정 › 단축키`에서 바꿀 수 있습니다)*
3. 고친 글이 선택한 자리에 바로 들어갑니다. 교정하는 동안 강아지 말풍선이 진행 상태를 보여 주고, 끝나면 몇 곳을 고쳤는지 알려 줍니다.

- **말풍선 위치**: `설정 › 단축키`에서 **선택한 글 아래**, **마우스 포인터 아래**, **메뉴 막대 아이콘 아래** 중 고를 수 있습니다. 글 위치를 알려 주지 않는 앱에서는 마우스 포인터 아래에 뜹니다.
- **변경 기록**: 메뉴 막대 아이콘에서 최근 고친 글 5건을 바로 확인하거나, **변경 기록 창**에서 원문과 바뀐 부분을 비교·복사·삭제할 수 있습니다.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/history-dark.png">
    <img width="880" src="docs/images/history-light.png" alt="변경 기록 창: 고친 글에서 바뀐 부분이 빨간색으로 표시되고, 고친 곳 목록과 원문이 아래에 있다">
  </picture>
</p>

---

## 설치

> **요구 사양:** macOS 14(Sonoma) 이상 · Apple Silicon 및 Intel Mac

### 터미널로 한 줄 설치 (권장)

```bash
curl -fsSL https://raw.githubusercontent.com/devsehyeon/otadaeng/main/install.sh | bash
```

최신 버전을 내려받아 이 프로젝트의 서명과 Apple 공증을 확인한 뒤, `응용 프로그램` 폴더에 설치하고 바로 엽니다.

### 직접 내려받아 설치

터미널을 쓰지 않으려면 [최신 릴리스](https://github.com/devsehyeon/otadaeng/releases/latest)에서 `otadaeng.zip`을 내려받아 압축을 풀고, `오타댕.app`을 `응용 프로그램` 폴더로 옮겨 실행하세요.

<details>
<summary>AI 에이전트(Claude Code, Codex 등)에게 설치를 맡길 때</summary>

Claude Code나 Codex 같은 에이전트에게 이 저장소 주소를 주고 "설치해 줘"라고 하면 됩니다. 에이전트는 아래 순서대로 진행하세요.

- 소스에서 빌드하지 말고, 위의 한 줄 설치 명령(`install.sh`)을 실행합니다. 사용자가 직접 빌드를 원할 때만 [직접 빌드하기](#직접-빌드하기)를 따릅니다.
- 설치가 끝나면 사용자에게 아래 두 가지를 직접 완료하라고 안내합니다. macOS가 앱이나 스크립트의 자동 설정을 막아 두었습니다.
  1. **손쉬운 사용 권한 켜기:** 첫 실행 안내의 버튼을 눌러 시스템 설정을 열고, 목록에서 **오타댕**을 켭니다.
  2. **AI 연결:** 안내 창에서 ChatGPT 로그인, OpenAI·Claude API 키, OpenAI 호환 서버 중 하나를 고릅니다. 자세한 내용은 [AI 연결](#ai-연결)을 참고합니다.
- 설정이 끝나면 아무 앱에서 글을 선택하고 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>S</kbd>를 눌러 바로 사용해 보라고 알려 줍니다.

</details>

<details>
<summary>예전 이름(외않되 ≤ 0.1.1)에서 업데이트하는 경우</summary>

`0.1.1`까지는 앱 이름이 **외않되**였습니다.
외않되에서 앱 내 업데이트를 진행하면 새 버전이 처음 열릴 때 `외않되.app`을 `오타댕.app`으로 바꿔 다시 엽니다. 한 줄 설치 명령을 다시 실행해도 `외않되.app`을 정리하고 `오타댕.app`을 설치하며, 어느 쪽이든 기존 설정과 변경 기록은 그대로 남습니다.

</details>

---

## 처음 설정하기

설치 후 앱을 처음 열면 세 단계의 안내 창이 차례로 진행됩니다.

1. **손쉬운 사용 권한** — 선택한 글을 복사하고 고친 글을 붙여 넣기 위해 필요합니다. 안내 창의 버튼으로 `시스템 설정 › 개인정보 보호 및 보안 › 손쉬운 사용`을 열어 **오타댕**을 켜 주세요.
2. **AI 연결** — 아래 [AI 연결](#ai-연결) 방법 중 하나를 선택해 연결합니다.
3. **시험해 보기** — 안내 창 안의 예시 문장에서 단축키를 눌러 교정이 잘 되는지 바로 확인합니다.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img width="800" src="docs/images/settings-light.png" alt="설정 창: 왼쪽 사이드바에 일반, AI 연결, 단축키, 변경 기록 페이지가 있고, 오른쪽에 교정 준비 상태, 손쉬운 사용 권한, 업데이트 설정이 보인다">
  </picture>
</p>

---

## AI 연결

`설정 › AI 연결`에서 원하는 AI 서비스와 모델을 고를 수 있습니다.

| 연결 방법 | 필요한 것 | 비용 |
| --- | --- | --- |
| **ChatGPT 계정** | ChatGPT 로그인 | 내 ChatGPT 플랜 사용량에서 차감 |
| **OpenAI API 키** | [OpenAI API 키](https://platform.openai.com/api-keys) | 쓴 만큼 API 요금 |
| **Claude API 키** | [Claude API 키](https://platform.claude.com/settings/keys) | 쓴 만큼 API 요금 |
| **OpenAI 호환 서버** | 서버 주소 *(필요하면 API 키)* | 서버에 따라 다름 *(로컬 모델 무료)* |

- OpenAI 호환 서버에서는 **Gemini**, **OpenRouter**, **Ollama**, **LM Studio**를 프리셋으로 바로 고를 수 있습니다.
- **Ollama**나 **LM Studio**로 내 Mac에서 모델을 돌리면 글이 Mac 밖으로 전혀 나가지 않습니다.

---

## 개인정보 보호

- **단축키를 누를 때만 읽습니다** — 백그라운드에서 키 입력을 감시하지 않으며, 단축키를 눌렀을 때 선택한 글만 읽습니다.
- **연결한 AI로만 전송합니다** — 선택한 글은 사용자가 직접 연결한 AI 서비스(또는 로컬 모델)로만 보냅니다.
- **키체인에 안전하게 보관합니다** — API 키와 ChatGPT 로그인 정보는 macOS 키체인에 저장합니다.
- **변경 기록은 로컬에만 저장합니다** — `~/Library/Application Support/Spellcheck/history.json`에 내 계정만 읽을 수 있게 저장합니다. 설정에서 기록을 끄거나 모두 지울 수 있습니다.
- **로그에는 글 내용을 남기지 않습니다** — `~/Library/Logs/Spellcheck.log`에는 어느 앱에서 몇 글자를 고쳤는지, 소요 시간과 오류 같은 동작 정보만 남깁니다.
- **업데이트 확인 시 데이터를 보내지 않습니다** — GitHub에서 새 버전 정보만 받아 오며 글이나 기록은 보내지 않습니다. 자동 확인은 처음에 물어보고, 설정에서 끌 수 있습니다.

---

## 직접 빌드하기

### 필요한 것

- macOS 14 이상
- Xcode 26 이상 *(Icon Composer 파일에서 앱 아이콘을 만들 때 `actool`이 필요합니다. Command Line Tools만 있으면 아이콘 없이 빌드됩니다)*

### 빌드 및 실행

```bash
git clone https://github.com/devsehyeon/otadaeng.git
cd otadaeng
scripts/build-app.sh
open build/오타댕.app
```

빌드 스크립트는 키체인에 있는 첫 번째 `Apple Development` 인증서로 앱에 서명하고, 인증서가 없으면 ad-hoc 서명을 합니다. 다른 인증서를 쓰려면 `SIGN_IDENTITY`를 지정하세요.

```bash
SIGN_IDENTITY="Apple Development: 이름 (팀 ID)" scripts/build-app.sh
```

> [!NOTE]
> macOS는 손쉬운 사용 권한을 앱의 서명에 묶어 둡니다. ad-hoc 서명으로 빌드하면 다시 빌드할 때마다 서명이 바뀌어, 시스템 설정에서 권한을 다시 켜야 할 수 있습니다.

---

## 개발

Swift Package로 구성되어 있습니다. Xcode에서 `Package.swift`를 열거나 터미널에서 빌드·테스트할 수 있으며, 코드 내부에서는 앱 타깃을 `Spellcheck`라고 부릅니다.

```bash
swift build
swift test
```

<details>
<summary>스냅샷 · 교정 평가 · 아이콘 · 배포 스크립트 보기</summary>

| 하고 싶은 일 | 방법 |
| --- | --- |
| 모든 화면을 PNG로 확인 | `swift run Spellcheck --snapshot <폴더>` — 예시 데이터로 라이트·다크 모드 화면을 그립니다. 메뉴 막대 아이콘, 단축키, 키체인, 네트워크는 쓰지 않습니다. |
| README 이미지 다시 만들기 | `scripts/build-app.sh` 후 `build/오타댕.app/Contents/MacOS/Spellcheck --snapshot <폴더>` — 앱 번들 안에서 실행해야 진짜 앱 아이콘이 나옵니다. `window-*.png`가 창 전체 그림, `hud-*.gif`가 교정 중 강아지 애니메이션입니다. |
| 교정 품질 채점 | `OPENAI_API_KEY=... python3 eval/quiz.py <모델>` — [eval/cases.py](eval/cases.py)의 문제로 지시문을 채점합니다. `INSTRUCTIONS=<파일>`로 다른 지시문과 비교할 수 있습니다. |
| 앱 아이콘 다시 그리기 | `swift scripts/make-icon.swift` — `Resources/mascot.png`와 모눈종이로 `Resources/AppIcon.icon` 레이어를 새로 만듭니다. |
| 메뉴 막대 아이콘 다시 그리기 | `swift scripts/make-menubar-icon.swift` — `Resources/mascot.png`의 선에서 머리만 남겨 `Resources/MenuBar`의 1x·2x 이미지를 새로 만듭니다. |
| 교정 중 강아지 다시 그리기 | `swift scripts/make-hud-mascot.swift` — `Resources/mascot.png`에서 강아지 얼굴만 오려 평소·눈 감은·눈웃음 얼굴을 만들고 `Resources/HUD`에 1x·2x로 저장합니다. |
| 배포판 만들기 | `scripts/release.sh` — Apple Silicon과 Intel 겸용으로 빌드해 Developer ID 서명 및 Apple 공증을 받고, `build/otadaeng-<버전>.zip`, `build/otadaeng.zip`, `build/appcast.xml`을 생성합니다. 필요한 인증서와 키는 스크립트 맨 위에 적어 두었습니다. |

</details>

Windows 버전은 아직 없습니다. 직접 만들어 보고 싶다면 [Issue](https://github.com/devsehyeon/otadaeng/issues)로 알려 주세요. 교정 지시문([Resources/instructions.txt](Resources/instructions.txt))과 평가 문제([eval/cases.py](eval/cases.py))는 운영체제와 상관없이 그대로 쓸 수 있습니다.

---

## 라이선스

[MIT](LICENSE)

ChatGPT, OpenAI, Claude, Gemini 등은 각 회사의 상표입니다. 이 프로젝트는 해당 회사들과 관계가 없습니다.
