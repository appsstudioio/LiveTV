# LiveTV (실시간방송)

한국 TV·라디오 채널, 스포츠 경기, VOD를 보는 개인용 iOS / iPadOS 앱입니다. 앱스토어 배포를 목적으로 하지 않습니다.

- 앱 표시명: **실시간방송** (Debug 빌드는 LiveTV)
- 지원 기기: iPhone, iPad, iPhone Duo(접는 iPhone)
- 최소 지원: iOS 16.0 (iOS 26 이상에서는 Liquid Glass 디자인. VOD 채널은 iPhone iOS 17.1 이상 또는 iPad)

## 주요 기능

| 기능 | 설명 |
| --- | --- |
| 탭바 | 실시간 채널, 스포츠 채널, VOD 채널, 설정 탭으로 나뉩니다. 탭은 처음 열 때 화면을 만들고, 영상 재생 화면에서는 탭바를 숨깁니다. |
| 설정 | VOD URL 바꾸기·되돌리기, Cast 중계 서버(상태·폰 IP 주소를 아이콘으로 표시, 미리 받을 조각 수, 백그라운드 유지), 로그 기록 켜기/끄기, 앱 버전을 한 화면에서 다룹니다. |
| 로그 | 오류와 Cast·VOD 동작이 앱 안에 파일로 쌓입니다(실사용 빌드 포함). 설정 → 로그 보기에서 날짜별 목록으로 고르고, 상세 화면에서 전체/Cast/오류로 나눠 읽고 복사·공유하며, 목록에서 날짜별 또는 전체로 삭제합니다. |
| VOD Cast·네이티브 재생 | 사이트 플레이어가 Cast용 주소를 만들면 화면 위 오른쪽에 Cast 버튼과 네이티브 재생 버튼이 나타납니다. Cast는 폰 안의 중계 서버를 거칩니다. |
| VOD 채널 | 하단의 뒤로·앞으로 버튼과 주소창 바(Liquid Glass, 스크롤하면 서서히 사라짐)와 웹뷰로 VOD 사이트를 열어 사이트의 웹 플레이어로 재생합니다. URL(기본 `https://tvwiki67.net/popular`)은 설정 탭에서 바꿀 수 있습니다. |
| 스포츠 채널 | 축구·농구 경기 목록을 종목 선택(상단 분할 버튼)으로 나눠 보여 줍니다. 볼 수 있는 경기는 위에, 방송 전 경기는 흐리게 아래에 둡니다. 목록과 재생 주소는 요청할 때마다 사이트를 새로 열어 읽습니다. |
| 채널 목록 | 서버의 채널 목록 페이지를 불러와 채널을 보여 줍니다. 당겨서 새로고침을 지원합니다. |
| 채널 검색 | 상단(iPhone은 하단) 검색창에서 채널명으로 찾습니다. |
| 실시간 재생 | `AVPlayer`로 재생합니다. 백그라운드 오디오, PiP, AirPlay를 지원합니다. |
| 전체 화면 | 재생 화면 바의 전체 화면 버튼으로 시스템 전체 화면 플레이어를 띄웁니다. |
| Google Cast | Chromecast 기기로 보고 있는 채널을 보냅니다. 스포츠·VOD는 요청 헤더가 필요해 폰 안의 중계 서버를 거쳐 보냅니다(같은 Wi-Fi, Cast 중에는 앱을 켜 두세요). |
| 편성표 | 재생 중인 채널의 편성표를 Safari 화면으로 엽니다. |
| 화면 크기 대응 | 좁은 화면은 카드형 목록 → 재생 화면 이동, 넓은 화면은 목록 \| 재생 두 칸으로 보여 줍니다. iPhone Duo를 접고 펴면 보던 채널을 이어서 보여 줍니다. |

## 동작 방식

```
채널 목록 HTML(WKWebView) → SwiftSoup 파싱 → 채널 목록
채널 선택 → 링크의 JavaScript 실행 → 주입 스크립트가 <video> URL 전달 → AVPlayer 재생 / Cast 전송
```

스포츠 채널은 요청할 때마다 아래 순서로 새로 읽습니다.

```
broad.php(WKWebView) → iframe 안에 그려진 목록(스크립트로 읽기) → SwiftSoup 파싱 → 경기 목록
경기 선택 → 사이트 화면에서 채널 버튼 누르기 → 플레이어 프레임의 webrtc 주소 → HLS(m3u8)로 바꿈 → AVPlayer 재생 (Referer 헤더)
```

VOD 채널은 사이트를 웹뷰로 열어 사이트의 웹 플레이어로 재생하고, Cast용 주소가 잡히면 아래처럼 보냅니다.

```
Cast 버튼 → 폰 안의 중계 서버(Referer 붙이고 m3u8 주소 바꿔 주기) → Chromecast
```

## 개발 환경

| 항목 | 값 |
| --- | --- |
| Xcode | 27.1 이상 (iOS 27.1 SDK, iPhone Duo 시뮬레이터 포함) |
| 언어 | Swift 5 |
| UI | UIKit 코드 기반 (SnapKit, Then) |
| 구조 | MVVM + Combine |
| 패키지 관리 | Swift Package Manager |

## 빌드

```bash
git clone https://github.com/appsstudioio/LiveTV.git
cd LiveTV
open LiveTV.xcodeproj
```

Xcode가 Swift 패키지를 자동으로 받습니다. 스킴을 고른 뒤 실행합니다.

| 구분 | Debug | Release |
| --- | --- | --- |
| 스킴 | `LiveTV-Dev` | `LiveTV` |
| 설정 파일 | `Develop.xcconfig` | `Release.xcconfig` |
| 컴파일 조건 | `DEVELOP DEBUG` | `RELEASE` |
| 앱 표시명 | LiveTV | 실시간방송 |

명령줄 빌드 예:

```bash
xcodebuild -project LiveTV.xcodeproj -scheme LiveTV-Dev \
  -destination 'platform=iOS Simulator,name=iPhone Duo' build
```

서버 주소(`BASE_URL`, 스포츠 채널 `SPORTS_BASE_URL`, VOD 채널 `VOD_BASE_URL`)와 스토어 ID 같은 환경별 값은 `LiveTV/Configurations/xcconfig/`의 xcconfig 파일에 있고, `Info.plist`를 거쳐 코드에서 읽습니다.

## 프로젝트 구조

```
LiveTV/
├── AppDelegate.swift          # Firebase, Kingfisher, ProgressHUD, Google Cast 초기화
├── SceneDelegate.swift        # 루트: MainTabBarController
├── Common/                    # 베이스 클래스, 공통 모델, UIKit 확장, 공통 함수
├── Configurations/            # GoogleService-Info.plist, xcconfig
├── Network/                   # 호스트·경로 정의
├── Resources/                 # 에셋, 색상, 폰트, Info.plist, 런치 화면
└── Views/
    ├── MainTab/               # 탭바 (실시간 채널 | 스포츠 채널 | VOD 채널 | 설정)
    ├── ChannelList/           # 채널 목록·검색
    ├── Settings/              # 설정 탭 (VOD URL, Cast 중계 서버, 로그)
    ├── LogViewer/             # 로그 보기 (날짜별 목록 → 상세)
    ├── VodWeb/                # VOD 채널 (주소창 + 웹뷰)
    ├── SportsList/            # 스포츠(축구·농구) 채널 목록
    ├── VideoPlayer/           # 영상 재생, Cast, 전체 화면
    ├── MainSplit/             # 목록 | 재생 split view (좁으면 한 칸으로 접힘)
    ├── Empty/                 # "채널을 선택하세요" 화면
    └── CommonViews/           # ToastView 등 공통 뷰
```

코드 작성 규칙은 [`.kiro/steering/project-guidelines.md`](.kiro/steering/project-guidelines.md)에 있습니다.

## 주요 의존성

| 패키지 | 용도 |
| --- | --- |
| CommonUtils | 공통 헬퍼 (자체 라이브러리) |
| SnapKit, Then | 오토레이아웃, 선언형 초기화 |
| Kingfisher | 이미지 캐시 |
| ProgressHUD | 로딩 표시 |
| SwiftSoup | HTML 파싱 |
| Firebase 12.x | Analytics, Crashlytics, Performance |
| Google Cast SDK 4.8.x | Chromecast 전송 |
| LookinServer | UI 디버깅 |

## 브랜치와 배포 흐름

```
feature/* ──PR──▶ develop ──PR──▶ main ──태그(1.2.0)──▶ GitHub 릴리즈
fix/*     ──PR──▶ develop
hotfix/*  ──PR──▶ main
```

GitHub Actions가 다음을 자동으로 합니다.

| 워크플로 | 실행 시점 | 하는 일 |
| --- | --- | --- |
| [PR 자동 생성](.github/workflows/auto-pr.yml) | `feature/*`, `fix/*`, `hotfix/*`, `develop` push | 대상 브랜치로 PR을 만듭니다. 열린 PR이 있으면 건너뜁니다. |
| [릴리즈 노트 생성](.github/workflows/release.yml) | 버전 태그 push, 또는 Actions에서 직접 실행 | [CHANGELOG.md](CHANGELOG.md)에서 같은 버전의 섹션을 찾아 GitHub 릴리즈 노트로 씁니다. |

### 변경 내역(CHANGELOG.md) 쓰는 법

릴리즈 노트는 [CHANGELOG.md](CHANGELOG.md)가 기준입니다. 사람이 읽을 문장으로 직접 씁니다.

```markdown
## [1.2.0] - 2026-12-01

### 새 기능
- 무엇이 새로 생겼는지

### 변경
- 무엇이 달라졌는지

### 버그 수정
- 무엇이 고쳐졌는지

### 기타
- 개발·문서 등 사용자에게 보이지 않는 변경
```

- 작업하는 동안에는 맨 위 `## [Unreleased]` 아래에 적습니다.
- 릴리즈할 때 `## [Unreleased]` 내용을 `## [버전] - 날짜` 섹션으로 옮깁니다. 제목의 버전은 태그와 같은 `x.y.z` 형식(`v` 없음)입니다.
- 해당 버전 섹션이 없거나 비어 있으면 릴리즈 워크플로가 실패합니다.

### 릴리즈 하는 법

1. `Develop.xcconfig`, `Release.xcconfig`의 `MARKETING_VERSION`을 함께 올립니다.
2. [CHANGELOG.md](CHANGELOG.md)에 새 버전 섹션을 씁니다.
3. `develop`을 올리면 `main`으로 가는 릴리즈 PR이 생깁니다. 확인 후 머지합니다.
4. 아래 둘 중 하나로 릴리즈를 만듭니다.
   - 버전 태그를 만들어 올리기: `git tag 1.2.0` 다음 태그 push
   - Actions → **릴리즈 노트 생성** → Run workflow (버전을 비우면 `Release.xcconfig` 값 사용)

### 처음 한 번 설정

PR 자동 생성은 저장소 설정을 켜야 동작합니다.

Settings → Actions → General → Workflow permissions → **Allow GitHub Actions to create and approve pull requests** 체크

## 라이선스

[Apache License 2.0](LICENSE)
