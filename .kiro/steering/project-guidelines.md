# LiveTV 프로젝트 공통 작업 지침

이 문서는 모든 작업에 자동으로 포함되는 프로젝트 공통 지침이다. 코드를 추가하거나 수정하기 전에 먼저 읽고 따른다.

## 0. 필수 규칙

1. **지침 동기화**: 기능 추가·수정으로 프로젝트의 구조나 특징이 바뀌면 같은 작업 안에서 이 문서(`.kiro/steering/project-guidelines.md`)를 함께 수정한다. 아래 항목이 바뀌면 해당한다.
   - 폴더·파일 구조 (새 화면 폴더, 새 Common 파일 등)
   - 아키텍처·화면 패턴, 공통 베이스 클래스의 역할
   - 외부 의존성 (Swift Package, xcframework) 추가·삭제·교체
   - 빌드 설정 (xcconfig 키, 컴파일 조건, 스킴, 최소 지원 버전, 버전 번호)
   - Info.plist 키, 권한, 백그라운드 모드
   - 전역 컨벤션 (색상·폰트·네이밍·로그·알림 방식 등)
   - 작업을 마치기 전에 "이번 변경이 이 문서의 내용과 어긋나지 않는가"를 확인하고, 어긋나면 문서를 고친다. 변경 내용이 없으면 문서는 건드리지 않는다.
2. **기존 코드 작성 형식 준수**: 새 코드는 아래 "코드 작성 형식"을 그대로 따른다. 새 파일을 만들 때는 같은 역할의 기존 파일(예: `Views/ChannelList/`, `Views/Empty/`)을 기준으로 삼는다. 요청받지 않은 리팩터링이나 포맷 정리는 하지 않는다.
3. 사용자와의 대화·주석·UI 문구는 한국어를 사용한다.

## 1. 프로젝트 개요

- 앱 이름: LiveTV (스토어 표시명 "실시간방송"). 한국 TV·라디오 채널 목록을 보여 주고 선택한 채널의 영상 스트림을 재생하는 iOS/iPadOS 앱이다.
- 동작 방식: 서버(`BASE_URL`)의 `index.php`(TV 목록) HTML을 `WKWebView`로 로드하고, `SwiftSoup`으로 파싱해 채널 목록(`ChannelListModel`)을 만든다. 채널을 선택하면 해당 링크의 JavaScript를 웹뷰에서 실행하고, 주입한 스크립트(`metaRefreshHandler`)가 `<video>`의 URL을 전달하면 `AVPlayer`로 재생한다. Google Cast로 전송할 수도 있다.
- 스포츠 채널: 탭바의 두 번째 탭이다. `SPORTS_BASE_URL`의 `broad.php`를 웹뷰로 정상으로 열면 사이트가 iframe 안에 목록을 그리고, 앱은 모든 프레임에 넣은 스크립트(`SportsWebScript`)로 그려진 목록 화면(HTML)을 받아 SwiftSoup으로 파싱해 축구(`data-category="1"`)·농구(`"2"`) 경기를 `SportsCategory`로 나눠 보여 준다. 종목은 네비게이션 바 아래 고정된 종목 칩(아이콘 + 이름)으로 고르며 서버에 다시 접속하지 않고, 경기 줄에도 종목 아이콘과 이름을 보여 준다. 경기를 선택하면 목록 프레임에서 그 채널 버튼을 눌러 사이트가 만든 플레이어 프레임의 WebRTC 주소를 읽고, 같은 경로의 HLS(m3u8)로 바꿔 `AVPlayer`로 재생한다. 목록을 새로고침할 때마다 `broad.php`를 새로 연다.
- VOD 채널: 탭바의 세 번째 탭이다. 상단 주소창과 `WKWebView`로 VOD 사이트를 열고, 사이트의 웹 플레이어를 그대로 쓴다. 저장하는 값은 URL 하나뿐이다(기본 `VOD_BASE_URL` = `https://tvwiki68.net/popular`, 홈 경로를 따로 저장하지 않는다). 설정 탭에서 바꿀 수 있다(`UserDefaults`). 개발용 빌드(`DEVELOP`)에는 모든 프레임에서 영상 주소(m3u8 등)를 감지해 앱으로 전달하는 스크립트가 들어 있고(네이티브 재생·Cast 가능 여부를 확인하는 용도), 사이트가 개발자 도구를 감지해 탭을 닫으므로 웹 인스펙터 대신 이 스크립트와 `[VOD.` 로그로 확인한다.
- 설정: 탭바의 네 번째 탭이다. VOD URL, Cast 중계 서버(상태·주소를 아이콘으로 표시, 미리 받을 조각 수, 백그라운드 유지), 로그(기록 켜기/끄기, 로그 보기), 앱 버전을 한 화면에서 다룬다. 로그 보기는 날짜별 목록에서 날짜를 고르면 상세 화면(전체/Cast/오류 필터, 복사·공유)이 열리는 구조이고, 삭제는 목록에서 한다(날짜별 스와이프, 전체 삭제는 휴지통 버튼).
- 언어/프레임워크: Swift 5, UIKit (코드 기반 UI, SnapKit + Then), Combine (MVVM 바인딩).
- 최소 지원: iOS 16.0 (`IPHONEOS_DEPLOYMENT_TARGET`, 타깃·프로젝트 설정 모두). iPhone·iPad 모두 지원 (`TARGETED_DEVICE_FAMILY = 1,2`). 접는 iPhone인 iPhone Duo(iOS 27 기기)도 지원하며, Xcode 27.1(iOS 27.1 SDK)의 iPhone Duo 시뮬레이터로 확인한다. UI는 iOS 26 이상에서 Liquid Glass 디자인을 따르고, 그 아래 버전은 같은 구성에 시스템 기본 모양(블러·기본 버튼)으로 보인다(6.4.1 참고).
- **배포 성격**: 앱스토어에서 판매·배포할 목적이 아닌 **개인용 앱**이다(작성자 본인이 직접 설치해 사용한다). 기능을 제안하거나 검토할 때 앱스토어 심사 기준을 이유로 제한하거나 우려를 앞세우지 않는다. 개인용을 전제로 가장 단순하고 실용적인 방법을 고른다. 다만 보안(키·계정 노출), 데이터 손실처럼 사용자에게 실제 영향이 있는 위험은 짧게 알린다.
- 저장소: `appsstudioio/LiveTV` (GitHub). 브랜치는 `main`, `develop`, `feature/*` 형태로 사용해 왔다.

## 2. 디렉터리 구조

`LiveTV.xcodeproj`는 **파일 시스템 동기화 그룹**(`PBXFileSystemSynchronizedRootGroup`)을 사용한다. `LiveTV/` 아래에 파일을 만들면 타깃에 자동 포함되므로 `project.pbxproj`를 직접 수정하지 않는다. 예외는 `Info.plist`와 xcconfig 두 개(타깃 멤버십 제외)이다. 서드파티 바이너리는 폴더에 직접 넣지 않고 Swift Package로 추가한다.

```
LiveTV/
├── AppDelegate.swift            # @main. Firebase, Kingfisher, ProgressHUD, GoogleCast 초기화
├── SceneDelegate.swift          # 모든 기기: MainTabBarController (탭마다 MainSplitViewController, 좁으면 한 칸으로 접힘)
├── Common/
│   ├── BaseControllers/         # BaseViewController(+Extension), BaseNavigationController, BaseWebViewController
│   ├── BaseModel/               # BaseModel.swift (공통 응답 모델, NotificationList)
│   ├── BaseViewModel/           # BaseViewModel, BaseWebViewModel
│   ├── Extensions/              # UIKit 확장 (UIViewController, UIImageView, UINavigationBar 등)
│   └── Functions/               # CommonFunctions.swift (DLog, 모듈 @_exported import, SDK 설정), LogMask.swift (로그·화면에 주소를 보일 때 쿼리 값 가리기), VodSettings.swift (VOD URL 저장), CastRelayServer.swift (헤더가 필요한 스트림을 Cast로 보내는 폰 안의 중계 서버), CastRelaySettings.swift (중계 서버 설정 저장), AppLogStore.swift (앱 안 파일 로그 읽기·삭제)
├── Configurations/
│   ├── GoogleService-Info.plist
│   └── xcconfig/                # Develop.xcconfig(Debug), Release.xcconfig(Release)
├── Network/                     # BaseHostUrlDefine.swift (호스트·경로 정의)
├── Resources/
│   ├── Assets.xcassets          # 앱 아이콘, 이미지
│   ├── Color/                   # Colors.xcassets + ComponentColor.swift
│   ├── Font/                    # ComponentFont.swift, ComponentFont+Extension.swift
│   ├── Base.lproj/LaunchScreen.storyboard, ko.lproj/
│   ├── Info.plist, PrivacyInfo.xcprivacy
└── Views/
    ├── ChannelList/             # 채널 목록. 검색은 Controller의 navigationItem.searchController. Controller / Model / View / ViewModel
    ├── VideoPlayer/             # 영상 재생(AVPlayer, Cast). Controller / Model / ViewModel
    ├── MainTab/                 # 앱 루트 UITabBarController (실시간 채널 | 스포츠 채널 | VOD 채널 | 설정). 탭은 처음 선택될 때 화면을 만든다
    ├── Settings/                # 설정 탭. VOD URL, Cast 중계 서버, 로그 설정 목록 화면. Controller / Model / View / ViewModel
    ├── LogViewer/               # 설정에서 여는 로그 화면. 날짜별 목록(스와이프·전체 삭제) → 상세(전체/Cast/오류 필터, 복사·공유). Controller / Model / View / ViewModel
    ├── VodWeb/                  # VOD 채널(탭 3). 주소창 + 웹뷰. VOD URL은 설정 탭에서 바꾼다. 영상 주소 감지 스크립트는 DEVELOP 빌드 전용. Controller / Model / View / ViewModel
    ├── SportsList/              # 스포츠 채널 목록(축구·농구). 목록은 사이트를 새로 열어 읽고, 볼 수 없는 경기는 흐리게 아래에 둔다. 읽기 쉽도록 접힘(카드)·펼침(목록) 모두 한 줄에 경기 하나씩 보여 준다. Controller / Model / View / ViewModel
    ├── MainSplit/               # 앱 루트 UISplitViewController (펼침: 목록 | 상세, 접힘: 목록 → push). 접힘·펼침 때 재생 화면을 옮긴다. 목록 칼럼 폭은 20%, 최소 280pt(검색 플레이스홀더가 잘리지 않게), 최대 40%
    ├── Empty/                   # 펼친 화면 상세 영역의 "채널을 선택하세요" 화면
    └── CommonViews/             # 재사용 뷰 (ToastView)
```

저장소 루트에는 앱 소스 외에 다음이 있다.

```
README.md                        # 프로젝트 소개·빌드·브랜치/릴리즈 흐름. 기능·설정·흐름이 바뀌면 함께 고친다
CHANGELOG.md                     # 버전별 변경 내역(새 기능·변경·버그 수정·기타). GitHub 릴리즈 노트의 원본
.github/workflows/
├── auto-pr.yml                  # 브랜치 push 시 PR 자동 생성 + 라벨 부여
└── release.yml                  # 버전 태그 push(또는 직접 실행) 시 CHANGELOG.md의 해당 버전 섹션으로 GitHub 릴리즈 생성
```

### 새 화면 추가 규칙

`Views/<화면명>/` 아래에 필요한 하위 폴더만 만든다.

| 폴더 | 파일명 | 비고 |
| --- | --- | --- |
| `Controller/` | `<화면명>ViewController.swift` | `final class`, `BaseViewController` 상속 |
| `View/` | `<화면명>View.swift`, `<화면명>Cell.swift` | 레이아웃 전담 `UIView`, `final class` |
| `ViewModel/` | `<화면명>ViewModel.swift` | `BaseViewModel` 상속 (상태가 단순하면 일반 `final class`도 가능, `VideoPlayerViewModel` 참고) |
| `Model/` | `<화면명>Model.swift` | `struct`와 화면 전용 `enum` |

여러 화면이 쓰는 코드는 `Common/`(로직·확장·베이스) 또는 `Views/CommonViews/`(뷰)에 둔다.

## 3. 아키텍처

- **MVVM + Combine**. ViewController는 `viewModel`과 `subViews`(레이아웃 전담 View)를 프로퍼티로 가진다.
  - `View`: 서브뷰 생성, SnapKit 레이아웃, 스타일만 담당한다. 비즈니스 로직을 넣지 않는다.
  - `ViewModel`: 데이터 보유, 변환, 검색·파싱 등 로직. UIKit 뷰를 직접 참조하지 않는다. ViewController에는 `state`의 `PassthroughSubject`로 알린다.
  - `ViewController`: 바인딩(`setBinding()`), UI 구성(`setupUI()`), 델리게이트 구현.
- ViewModel 구조 (`ChannelListViewModel` 기준)
  - `struct Action`(View → ViewModel 입력), `struct State`(ViewModel → View 출력)을 중첩 선언하고 `var action`, `var state`로 보유한다. 사용하지 않는 `Action`은 주석 처리된 채로 두는 기존 방식이 있으나, 새 코드에서는 필요한 것만 선언한다.
  - 구독 해제는 `cancellables: Set<AnyCancellable>`에 `store(in:)`로 한다. 셀은 `prepareForReuse()`에서 초기화한다.
- **접힘 / 펼침 분기 (iPhone Duo 대응)**: 기기 종류(`userInterfaceIdiom`)로 레이아웃을 고르지 않는다. iPhone Duo는 사용 중에 접고 펴면서 창 크기와 size class가 바뀌고, 펼친 iPhone도 regular 폭이 된다(Apple [Three steps to make your app shine on iPhone Duo](https://developer.apple.com/iphone-duo/prepare/)).
  - 루트는 모든 기기에서 `MainTabBarController`이고, 탭마다 `MainSplitViewController(kind:)`가 하나씩 있다(`.tv` 실시간 채널, `.sports` 스포츠 채널). 목록 칼럼 화면은 `SplitListViewController`(`updateLayoutStyle()`)를 따른다. 기준은 `splitViewController?.isCollapsed`(없으면 접힘으로 본다).
  - 접힘(한 칸): 목록은 카드형 그리드, 채널 선택 시 목록 네비게이션에 `VideoPlayerViewController`를 `push`한다. 재생 화면은 네비게이션 루트가 아니면 직접 만든 뒤로 버튼을 쓴다. 탭바는 split view 안에서 push하면 `hidesBottomBarWhenPushed`가 먹지 않으므로, 푸시된 재생 화면이 `viewWillAppear`에서 `tabBarController?.setTabBarHidden(true)`로 숨기고 `viewWillDisappear`(뒤로 갈 때만)에서 되돌린다. 펼친 화면의 상세 칼럼에서는 탭바를 둔다.
  - 펼침(두 칸): 목록은 한 줄 목록형, 채널 선택 시 `NotificationList.showChannelLoad`(스포츠는 `showSportsChannelLoad`) 알림을 해당 탭의 `MainSplitViewController`가 받아 secondary 영역을 교체한다.
  - 접힘·펼침 전환은 `MainSplitViewController`의 `splitViewControllerDidCollapse`/`DidExpand`에서 처리한다. 보던 채널의 재생 화면을 새로 만들어 반대쪽(push ↔ secondary)으로 옮기고, `ChannelListViewController.updateLayoutStyle()`을 부른다. 접힐 때 상세를 목록 위에 자동으로 합치지 않도록 `topColumnForCollapsingToProposedTopColumn`은 `.primary`를 반환한다.
  - 크기에 따른 레이아웃은 시작할 때 한 번이 아니라 `viewDidLayoutSubviews`(또는 `viewWillTransition(to:with:)`)에서 매번 다시 계산한다. 크기는 `view.bounds`, safe area는 `view.safeAreaInsets`나 `safeAreaLayoutGuide`에서 읽고 `UIApplication.shared.safeAreaInsets`나 기기 방향(`UIDevice.current.orientation`, `interfaceOrientation`), 특정 화면 크기 비교를 쓰지 않는다.
  - iOS 27.1 SDK에서는 iPhone Duo의 툴바가 화면 옆에 세로로 붙는다. 세로 스크롤 목록은 좌우 safe area를 섹션 여백에 더한다(`ChannelListViewController`의 `insetForSectionAt`).
  - 액션 시트는 넓은 화면에서 팝오버가 되므로 기기와 관계없이 `popoverPresentationController`의 기준 뷰(또는 `sourceItem`)를 지정한다.
  - 화면을 추가·수정할 때는 일반 iPhone, iPad, iPhone Duo(접힘·펼침, 재생 중 전환) 동작을 모두 확인한다.
- **화면 간 통지**: `Common/BaseModel/BaseModel.swift`의 `NotificationList` enum에 case와 `name`을 추가해서 사용한다. 문자열 이름을 직접 쓰지 않는다.
- **API/호스트**: URL은 `Network/BaseHostUrlDefine.swift`의 `BaseUrlPathDefine`에 case를 추가하고 `url`에서 반환한다. 호스트는 `Info.plist`의 `BaseURL`(= xcconfig `BASE_URL`)에서 읽는다. 현재 Moya/Alamofire를 쓰지 않고 `WKWebView`와 `URLSession`을 직접 사용한다.
- **스포츠 채널 목록 접근**: 목록 서버(`hulktv.goststream.com`)는 iframe 밖에서 주소를 직접 받으면 "Access Denied" 확인용 빈 페이지만 주고(`frame_ticket` 확인), 사이트 안의 iframe으로 열릴 때만 실제 목록을 준다. 앱은 이 확인을 흉내 내지 않고 `URLSession`으로 직접 받지 않는다. 사이트를 웹뷰로 열어 iframe 안에 그려진 화면을 읽는다. 목록 프레임은 처음에 빈 페이지였다가 곧 목록으로 바뀌므로 스크립트가 몇 초 동안 반복해서 확인한다.
- **스포츠 채널 스트림**: 스트림 서버는 `Referer`(iframe 서버 origin)를 확인한다. `VideoPlayerModel.httpHeaders`에 담아 `AVURLAsset`의 `AVURLAssetHTTPHeaderFieldsKey` 옵션(공개 상수가 없어 키 문자열을 직접 쓴다)으로 보낸다. 헤더가 있는 스트림은 Chromecast가 직접 받을 수 없어 편성표 버튼을 숨기고, Cast는 `CastRelayServer`(아래)로 보낸다. `broad.php`를 여는 웹뷰는 Cloudflare 확인 화면이 지나가야 하므로 `decidePolicyFor navigationResponse`에서 2xx 외 응답을 취소하지 않는다.
- **VOD 플레이어 지원 범위**: VOD는 사이트의 웹 플레이어를 그대로 쓰며, 이 플레이어는 `MediaSource`(iPad, iOS 17.1 이상 iPhone은 `ManagedMediaSource`)로 재생한다. 두 API가 모두 없는 기기(iOS 17.0 이하 iPhone)는 재생할 수 없으므로, 모든 빌드에서 쓰는 `trackVideoFrame` 스크립트가 최상위 프레임에서 `capability`를 보내 앱이 한 번만 안내한다(`[VOD.PLAYER]`). 네이티브 `AVPlayer`로 대신 재생할 수 없다: 영상 키가 사이트 스크립트로 감싸져 있어 `AVPlayer`가 받을 수 없다. 실시간·스포츠 채널은 네이티브 `AVPlayer`라서 iOS 16에서도 된다.
- **VOD Cast·네이티브 재생**: 모든 빌드의 `trackVideoFrame` 스크립트가 사이트 플레이어가 영상·source 요소 src에 넣는 `?cast=` 주소를 찾아 `cast` 메시지로 보낸다. 앱은 이 주소가 있을 때만 화면 맨 위 오른쪽의 유리 버튼 줄(Cast 버튼, 네이티브 재생 버튼)을 보이고(하단 바와 함께 스크롤하면 사라짐), 다른 페이지로 이동하면 주소를 지운다. Cast 버튼은 연결된 기기가 있으면 바로, 없으면 기기 선택 후 `didStart`에서 중계 서버로 보낸다. 네이티브 재생 버튼은 `VideoPlayerModel(httpHeaders: Referer, isLive: false)`로 `VideoPlayerViewController`를 push한다(네비게이션 바를 먼저 보인다). 두 경우 모두 웹 영상은 멈춘다. 로그는 `[VOD.CAST]`. Cast 주소는 약 4시간만 유효하다.
- **VOD 웹뷰**: `WKPreferences.isElementFullscreenEnabled`는 켜지 않는다(켜면 사이트 플레이어가 요소 전체 화면을 써서 전환 후 영상과 웹뷰가 비어 보인다. 꺼 두면 영상 자체의 네이티브 전체 화면을 쓴다). 탭을 벗어날 때 영상을 멈추는 `viewDidDisappear`는 영상 전체 화면이 화면을 덮을 때도 불리므로, 이 탭이 아직 선택되어 있으면 멈추지 않는다. 상단 네비게이션 바를 숨기고(`viewWillAppear`), 뒤로·앞으로 버튼과 주소창은 하단 한 줄의 Liquid Glass 바(`UIVisualEffectView(effect: UIGlassEffect())`)에 둔다. 바는 키보드 위로 따라 올라가고(`keyboardLayoutGuide`), 웹뷰 스크롤을 내리면 서서히 사라지고(fade, 숨긴 동안은 터치를 받지 않는다) 올리면 보이며 맨 위에서는 항상 보인다(`WKWebView.scrollView`의 `contentOffset`을 관찰한다. `scrollView.delegate`는 WebKit이 쓰므로 바꾸지 않는다). 주소창에는 `/경로`(저장한 URL의 호스트에 붙임), 전체 주소, 호스트만 입력할 수 있다(`VodWebViewModel.resolveUrl`). 저장하는 값은 URL 하나다. 기본값은 xcconfig `VOD_BASE_URL`(Info.plist `VodBaseURL`)이고, 설정 탭에서 저장한 값(`vod.url`)이 우선한다(`VodSettings`). 홈은 이 URL 그대로 연다. 저장하거나 되돌리면 `NotificationList.changedVodBaseUrl`로 VOD 화면이 홈을 다시 연다. http/https 외 스킴(intent, market 등)은 막고, 같은 사이트 안의 새 창만 현재 화면에서 열고 나머지(광고 팝업)는 막는다. 영상 주소 감지 결과의 토큰은 로그에 남기지 않고(쿼리 값은 길이만), 화면의 복사 버튼으로만 전체 주소를 내보낸다. 감지 스크립트는 확장자가 없는 주소도 놓치지 않도록 요청 내용이 `#EXTM3U`로 시작하는지 확인하고, 프레임마다 `frame-ready`를 보내 스크립트가 실행됐는지 알려 주고(감지 스크립트는 DEVELOP 전용이다. 모든 빌드에서는 영상이 있는 프레임을 알려 주는 작은 스크립트 `trackVideoFrame`만 넣고, 하단 바의 PiP 버튼이 그 프레임에서 `webkitSetPresentationMode`로 PiP를 켜고 끈다), 영상이 준비되면 PiP 가능 정보(`media-info`)를 보낸다.PROBE]` 로그를 남긴다.
- **Cast 중계 서버**: `VideoPlayerModel.httpHeaders`가 있는 스트림은 `CastRelayServer.shared.start(upstream:headers:)`로 폰 안에 작은 HTTP 서버(`NWListener`)를 켜고, `http://폰IP:포트/<토큰>/playlist.m3u8`을 `application/x-mpegURL`로 Chromecast에 보낸다. 폰이 헤더를 붙여 원본에서 받아 넘기고, 재생 목록 안의 조각·키 주소는 모두 이 서버 주소로 바꾼다. 주소의 토큰이 맞지 않으면 응답하지 않고, 채널을 바꾸면 토큰을 새로 만든다. 같은 Wi-Fi(en0)에서만 동작하고, 서버가 켜져 있는 동안은 무음 오디오(`UIBackgroundModes = audio`)로 앱이 백그라운드에서 멈추지 않게 한다. 조각은 원본에서 받아 그대로 넘기면 폰의 Wi-Fi를 두 번 쓰고 지연이 겹치므로, 요청된 조각 뒤의 4개를 미리 받아 두고(최대 10개 보관, 순서대로 요청된다고 가정) 받는 중인 조각은 끝나기를 기다렸다가 넘긴다. `[CAST.RELAY] served ... upstreamMs=`로 원본 응답 시간을, `[CAST.STATE]`로 수신기의 재생 상태(버퍼링 횟수, idleReason)를 볼 수 있다. Cast 연결이 끝나거나 시작에 실패하면 서버를 끈다(싱글턴이 `GCKSessionManagerListener`로 직접 등록). 일반 재생 주소는 키를 사이트 스크립트가 감싸서 쓸 수 없지만, 사이트가 Cast용으로 만드는 `?cast=` 재생 목록은 표준 AES-128 키(16바이트)이고 `Referer`만 요구하므로 VOD도 이 서버로 Cast한다(`CastRelayServer.cast(url:title:headers:isLive:)`, VOD는 `isLive: false`). 개발용 빌드(`DEVELOP`)에서는 서버를 켤 때 폰 자신(127.0.0.1)으로 재생 목록과 첫 조각을 받아 보는 자체 확인(`[CAST.RELAY] selftest`)과 중계 주소(`test-url`)를 로그로 남겨, Chromecast 없이도 동작을 확인한다.
- **웹뷰**: 모바일 User-Agent를 고정해서 쓰고(`customUserAgent`), 쿠키는 `HTTPCookieStorage` → `WKHTTPCookieStore`로 동기화한다. DEVELOP 빌드에서만 `isInspectable = true`를 켠다.
- **오디오**: 재생 화면에서는 `setAudioSessionActive(true)`로 세션을 켜고 `viewDidDisappear`에서 끈다(전체 화면 모달이 덮은 경우는 제외). `AVAudioSession`의 `setCategory`·`setActive`는 블로킹 호출이므로 메인 스레드에서 부르지 않는다. 카테고리 옵션은 카테고리마다 달라서(`allowAirPlay`·`allowBluetoothHFP`는 `playAndRecord` 전용) `.playback`에는 옵션을 넣지 않는다(넣으면 -50 오류로 카테고리가 바뀌지 않는다). `setAudioSessionActive`는 `BaseViewController+Extension.swift`의 전용 직렬 큐(`audioSessionQueue`)에서 실행하며, 오디오 세션 작업을 추가할 때도 이 큐를 쓴다. 오류는 `try?`로 버리지 않고 `DLog(level: .error)`로 남긴다. `Info.plist`의 `UIBackgroundModes = audio`, `NSBonjourServices`(`_googlecast._tcp`, `_CC1AD845._googlecast._tcp`)에 의존한다. 두 번째 값은 기본 수신 앱 ID(`kGCKDefaultMediaReceiverApplicationID` = `CC1AD845`)로, 수신 앱 ID를 바꾸면 함께 바꾼다.
- **Cast**: 미디어 로드는 `remoteMediaClient.loadMedia(with: GCKMediaLoadRequestData)`를 쓴다(`loadMedia(_:)`과 `autoplay` 변형은 비권장·deprecated). `GCKRequestDelegate.request(_:didFailWithError:)`에서 `GCKErrorCode.cancelled`(사용자가 Cast 이용약관 거부 등)는 자동 재시도하지 않는다. `VideoPlayerViewController`는 `GCKSessionManagerListener`로 등록되어(`sessionManager.add(self)`, `deinit`에서 `remove(self)`) 연결이 끝나면(`didStart`) 기기 재생을 멈추고 현재 채널을 바로 전송한다. SDK는 리스너를 약하게 보유하므로 등록한 객체는 반드시 해제 시 제거한다. `GCKRemoteMediaClient`(리스너 등록, `loadMedia`)와 `GCKSessionManager` 호출은 메인 스레드에서만 한다. `await`를 거친 비동기 함수는 다른 스레드에서 이어질 수 있으므로 SDK를 부르는 함수에는 `@MainActor`를 붙인다(`CastRelayServer.cast`). 같은 Cast 연결 이벤트를 받는 화면이 둘 이상이면(VOD 화면과 그 위의 재생 화면) 보이는 화면만 전송한다.

## 4. 빌드 구성과 설정

| 구분 | Debug | Release |
| --- | --- | --- |
| xcconfig | `Develop.xcconfig` | `Release.xcconfig` |
| 스킴 | `LiveTV-Dev` | `LiveTV` |
| 컴파일 조건 | `DEVELOP DEBUG` | `RELEASE` |
| 앱 표시명 | LiveTV | 실시간방송 |
| `APPSTORE_ID` | 6473762430 | 1352848474 |
| App Group | `group.io.appstudio.LiveTV.dev` | `group.io.appstudio.LiveTV` |

- Bundle ID(`io.appstudio.LiveTV`), `MARKETING_VERSION`(현재 1.2.1), `CURRENT_PROJECT_VERSION`은 두 xcconfig에 각각 있다. **버전을 올릴 때는 두 파일을 같이 수정한다.** 타깃 빌드 설정(`project.pbxproj`)의 `MARKETING_VERSION`은 `$(inherited)`로 두어 xcconfig 값을 따르게 한다(Xcode General 탭에서 버전을 고치면 타깃 값이 덮어써지므로 xcconfig에서 고친다).
- 앱 타깃에는 `LM_FORCE_LINK_GENERATION = YES`가 있다. App Intents를 쓰지 않는 앱에서 나는 `Metadata extraction skipped, no AppIntents.framework dependency found` 워닝을 없애려는 설정이다(Swift 패키지 타깃과 같은 방식). App Intents를 도입해도 그대로 둬도 된다.
- iOS 17 이상에서 deprecated 워닝이 나지 않도록 `UIScreen.main` 대신 `view.bounds`나 `view.window?.windowScene?.screen`을 쓴다. `traitCollectionDidChange`는 iOS 17에서 deprecated지만 iOS 16도 지원해야 하므로 `registerForTraitChanges`(iOS 17)는 `#available`로 감싸서 쓴다.
- 환경별 값(호스트, Firebase 파일명, 스토어 ID 등)은 xcconfig 키로 추가하고 `Info.plist`에 `$(KEY)`로 노출한 뒤 `Bundle.getInfoPlistValue(forKey:)`로 읽는다. 스포츠 채널 호스트(`SPORTS_BASE_URL` → `SportsBaseURL`)와 VOD 채널의 `VOD_BASE_URL`(홈 경로 포함 전체 URL)은 CommonUtils의 키 목록에 없어 `Bundle.getInfoPlistValue(forKeyString:)`로 읽는다(`BaseHostUrlDefine.sportsHostURL`). 이 함수가 xcconfig 이스케이프의 백슬래시(`\/\/`)를 지우므로 `Bundle.main.infoDictionary`를 직접 읽지 않는다. 코드에 하드코딩하지 않는다.
- xcconfig의 URL은 `//`가 주석으로 해석되므로 `http:\/\/host` 형태로 이스케이프한다.
- `GoogleService-Info.plist`, 서명·키 값은 임의로 변경·출력하지 않는다.
- Crashlytics 수집은 켜져 있다(`AppDelegate`의 `setCrashlyticsCollectionEnabled(true)`). 개인용 앱이라 동의 화면을 두지 않는다. 배포 대상이 늘어나면 동의 흐름을 먼저 만든다. 심볼 업로드는 타깃의 Run Script 단계("Crashlytics 심볼 업로드", `firebase-ios-sdk/Crashlytics/run`)가 하며, 이 스크립트가 패키지 폴더를 읽어야 하므로 `ENABLE_USER_SCRIPT_SANDBOXING = NO`로 두고 Debug도 `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`이다. 디버거를 붙여 실행하면 크래시가 올라가지 않는다.
- `Info.plist`에는 `NSAllowsArbitraryLoads = true`가 있다(서버가 `http`). 이 설정과 `PrivacyInfo.xcprivacy`를 변경해야 하는 작업은 사용자에게 먼저 확인한다.

## 5. 외부 의존성

Swift Package Manager로 관리한다. 해석된 버전은 `LiveTV.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`에 있다.

| 패키지 | 용도 |
| --- | --- |
| `CommonUtils` (appsstudioio, 자체 라이브러리) | `DebugLog`, `HangeulSearch`, `.identifier`, `.localization`, `pushView`/`presentView`/`moveBack`, `tapPublisher`/`textPublisher`/`keyboardHeight()`, `CommonUtils.getAppName`, `Bundle.getInfoPlistValue` 등 공통 헬퍼 |
| SnapKit, Then | 오토레이아웃, 선언형 초기화 |
| Kingfisher, ProgressHUD, SwiftSoup | 이미지 캐시, 로딩 HUD, HTML 파싱 |
| Firebase 12.x (Analytics, Crashlytics, Performance, AppDistribution) | 분석·크래시·성능. **13으로 올리지 않는다** (아래 참고) |
| Moya, Alamofire, RxSwift, ReactiveSwift | 의존성에 포함되어 있으나 현재 코드에서 사용하지 않음. 새 코드에 도입하지 않는다 |
| LookinServer | UI 디버깅용 |
| Google Cast SDK 4.8.x (`google-cast-ios-sdk`, `GoogleCastDynamic` 제품) | Chromecast 전송. 동적 프레임워크라 Xcode가 자동으로 Embed한다. `import GoogleCast` |

- **Firebase 버전 고정 이유**: `google-cast-ios-sdk` 4.8.6은 `gtm-session-fetcher` 3.x만 허용하고, Firebase 13은 4.0.0 이상을 요구해 패키지 해석이 실패한다. Firebase 12.x(`gtm-session-fetcher` 3.4.1..<6.0.0)는 두 조건을 함께 만족하므로 Firebase는 `12.19.3`부터 다음 메이저 전까지(upToNextMajor)로 둔다. Cast 패키지가 `gtm-session-fetcher` 4.x 이상을 허용하는 버전을 내면 Firebase를 13으로 올릴 수 있다.

- 위 `CommonUtils` 헬퍼들은 이 프로젝트 소스 어디에도 정의되어 있지 않아 외부 패키지에서 제공되는 것으로 판단했다(패키지 소스는 로컬에서 확인하지 못했다). 정확한 시그니처가 필요하면 Xcode의 Package Dependencies에서 `CommonUtils` 소스를 열어 확인하고, 임의로 같은 이름의 확장을 프로젝트에 중복 정의하지 않는다.
- 헬퍼가 필요하면 먼저 `CommonUtils`와 `Common/` 안에 있는지 확인하고, 있으면 재사용한다.
- 공통 모듈은 `CommonFunctions.swift`에서 `@_exported import`로 전역 공개한다(Combine, CommonUtils, SnapKit, Then, Kingfisher, ProgressHUD, Network, SwiftSoup). 이 모듈들은 파일마다 다시 import하지 않아도 되지만, 기존 파일처럼 UI 파일은 `import UIKit`, `SnapKit`, `Then`, `Combine`을 명시한다.
- 의존성을 추가·제거하면 이 표와 5장 설명을 갱신한다.

## 6. 코드 작성 형식

### 6.1 파일 헤더

모든 Swift 파일은 Xcode 기본 헤더를 사용한다. 작성자와 날짜 형식은 최근 파일을 따른다.

```swift
//
//  ChannelListCell.swift
//  LiveTV
//
//  Created by 10-N3344 on 10/18/24.
//

import UIKit
```

- 날짜는 `M/d/yy` (예: `10/24/24`). 파일명은 헤더와 실제 파일명이 일치해야 한다.
- import는 헤더 아래 한 줄을 띄우고 시스템 프레임워크 → 서드파티 순으로 적는다. WebKit은 `@preconcurrency import WebKit`을 사용한다.

### 6.2 네이밍

- 타입: UpperCamelCase. 접미사로 역할을 드러낸다: `…ViewController`, `…View`, `…Cell`, `…ViewModel`, `…Model`.
- 프로퍼티·함수: lowerCamelCase. 바인딩은 `setBinding()`, UI 구성은 `setupUI()`, 셀 갱신은 `updateUI(...)`, 뷰모델 입력은 `set…`/`change…` 동사로 시작한다.
- 확장 파일: `<타입명>+Extension.swift` (예: `BaseViewController+Extension.swift`).
- 색상 이름: `ComponentColor`의 case 이름과 `Colors.xcassets` 이름이 일치해야 한다.

### 6.3 클래스 구성 순서

화면 클래스는 아래 순서와 `// MARK:` 구분을 따른다.

1. `let subViews = …View()`, `let viewModel = …ViewModel()`, 그 외 프로퍼티
2. `init`(필요한 경우), `required init?(coder:)`는 `fatalError("init(coder:) has not been implemented")`
3. 라이프사이클: `loadView()` → `// MARK: - viewDidLoad()` → `viewDidLoad` → `viewWillAppear` → `viewIsAppearing` → `viewDidAppear` → `viewWillDisappear` → `viewDidDisappear` → `hidesBottomBarWhenPushed` → `traitCollectionDidChange`
4. `// MARK: - functions` : `private func setBinding()`, `private func setupUI()` 등
5. `// MARK: - extensions` 또는 `// MARK: - <프로토콜명>` 블록: 델리게이트·데이터소스는 클래스 본문이 아니라 `extension ClassName: Protocol`로 분리한다.

```swift
final class ChannelListViewController: BaseViewController {

    let subViews = ChannelListView()
    let viewModel = ChannelListViewModel()

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
    }

    // MARK: - functions
    private func setBinding() {
        viewModel.state.updateUI.sink { [weak self] _ in
            self?.subViews.collectionView.reloadData()
        }.store(in: &cancellables)
    }
}

// MARK: - UICollectionViewDelegate
extension ChannelListViewController: UICollectionViewDelegate { … }
```

### 6.4 UI 코드

- 코드 기반 UI만 사용한다(Storyboard는 `LaunchScreen`만). 서브뷰는 `Then`으로 선언하고 `setupUI()`에서 `addSubview` + `snp.makeConstraints`를 한다. 여러 뷰를 추가할 때는 `[a, b].forEach { addSubview($0) }`를 쓴다.
- 색상: `UIColor.named(.contentPrimary)` 또는 `.named(...)`만 사용한다. 새 색상은 `Colors.xcassets`에 colorset을 추가하고 `ComponentColor`에 case를 추가한다. `UIColor(red:…)`나 hex 리터럴을 직접 쓰지 않는다(`progressHUDConfig` 예외 외).
- 폰트·텍스트: `"문구".toAttributed(fontType: .sb15px, color: .named(.contentSecondary), alignment: .center)`로 `attributedText`에 설정한다. 폰트는 `ComponentFont`(`r`=regular, `sb`=semibold, `b`=bold + 크기 `08px…34px`)에서 고르고 `UIFont.systemFont`를 직접 쓰지 않는다.
- 셀 재사용 식별자는 `Cell.identifier`(CommonUtils)를 쓴다.
- 레이아웃이 화면 크기에 따라 다르면 기기 종류가 아니라 split view 접힘 상태, size class, 사용 가능한 폭으로 분기한다(3장 "접힘 / 펼침 분기" 참고).
- 사용자에게 보이는 알림은 `alertWith`, `alertConfirmWith`(UIViewController 확장), 토스트는 `ToastView.show(.error, message:)`, 로딩은 `showLoading`/`hideLoading` 또는 `ProgressHUD`를 사용한다.

### 6.4.1 Liquid Glass (iOS 26 이상, 그 아래는 대체 모양)

시스템 바와 컨트롤은 별도 코드 없이 Liquid Glass가 적용된다. 아래 커스텀은 그 효과를 지우므로 쓰지 않는다.

- **네비게이션 바**: 배경을 지정하지 않는다. `BaseNavigationController`가 호출하는 `UINavigationBar.setDefaultNavigationBarStyle()`(프로젝트 확장)은 `configureWithDefaultBackground()`에 타이틀 글꼴·색상만 지정한다. CommonUtils의 `setNavigationBarStyle(_:fontColor:font:largeFont:)`와 그것을 감싼 `UIViewController.setNavigationBarStyle`은 불투명 배경을 쓰므로 호출하지 않는다. `barTintColor`, `backgroundColor`, `configureWithOpaqueBackground()`도 쓰지 않는다.
- **바 버튼**: 이미지·텍스트 버튼은 `UIBarButtonItem(image:style:target:action:)` 같은 기본 항목으로 만든다. 탭 처리는 CommonUtils의 `UIBarButtonItem.tapPublisher`를 쓴다. CommonUtils의 `createUIBarButtonItem`(흰색 아이콘 customView), `buttonToBarButtonItem`, `hideNavigationLeftButton(hidden:button:buttonSize:)`처럼 고정 크기 `UIButton`을 customView로 넣는 방식은 쓰지 않는다. customView는 SDK가 그리는 버튼(`GCKUICastButton`)처럼 대체할 수 없는 경우에만 `UIBarButtonItem(customView:)`로 쓴다.
- **검색**: `UISearchBar`를 화면에 직접 넣지 않고 `UISearchController`를 `navigationItem.searchController`에 둔다(`ChannelListViewController` 참고). 검색 필드의 배경·테두리·`value(forKey: "searchField")` 접근 같은 커스텀은 하지 않는다. 위치는 시스템 기본값(iPhone 하단 툴바 영역)을 따르고, 바꿀 때는 `preferredSearchBarPlacement`를 쓴다. 검색 시작·종료 처리는 `UISearchControllerDelegate`(`willPresent`/`willDismissSearchController`)에서 한다.
- **스크롤 콘텐츠**: 목록은 상단을 safe area가 아닌 view에 맞춰 바 아래로 스크롤되게 하고 여백은 `contentInsetAdjustmentBehavior`(기본값)에 맡긴다. 한 화면에 스크롤 뷰가 여러 개면(예: 숨겨진 `WKWebView`) `setContentScrollView(_:for:)`로 바가 따라갈 스크롤 뷰를 지정한다. 당겨서 새로고침은 `collectionView.refreshControl`에 넣는다.
- **스크롤하지 않는 콘텐츠**: 스크롤 엣지 효과가 없는 뷰는 기본적으로 상단을 `safeAreaLayoutGuide`에 맞춘다(투명한 바 아래 어두운 콘텐츠 위에서 타이틀이 보이지 않는 문제 방지). 예외로 재생 화면(`VideoPlayerViewController`)은 영상을 바 아래까지 채운다(위아래는 `equalToSuperview()`). 좌우는 `safeAreaLayoutGuide`에 맞춘다. iOS 26 split view는 상세 칼럼을 목록 칼럼 밑까지 깔고 그 폭을 safe area로 비우므로, 좌우를 화면 끝에 맞추면 콘텐츠가 목록에 가려진다. 대신 그 화면의 `navigationItem`에 `configureWithTransparentBackground()` + 흰색(`contentWhite`) 타이틀 appearance를 지정하고, `preferredStatusBarStyle = .lightContent`를 쓴다(`BaseNavigationController`·`MainSplitViewController`(접힘일 때)의 `childForStatusBarStyle`이 따른다). 바 배경색은 지정하지 않는다.
- **영상 전체 화면**: 재생 화면 바의 전체 화면 버튼은 새 `AVPlayerViewController`를 `.fullScreen` 모달로 띄우고 같은 `AVPlayer`를 옮겨 붙인다(화면 안 플레이어에서는 뗀다). 돌아오면 `viewIsAppearing`에서 다시 붙인다. 모달이 덮은 동안에는 `viewDidDisappear`에서 재생·오디오 세션을 멈추지 않는다. iPhone Duo를 접거나 펴서 재생 화면을 옮기기 전에는 `dismissFullScreenPlayer`로 모달을 먼저 닫는다.
- **떠 있는 버튼**: 콘텐츠 위에 떠 있는 버튼은 흰 배경·그림자 대신 `UIButton.Configuration.glass()`(강조는 `.prominentGlass()`)를 쓴다. 커스텀 뷰에 유리 효과가 필요하면 `UIVisualEffectView(effect: UIGlassEffect())`를 쓴다.
- **팝오버·액션 시트**: 바 버튼에서 띄울 때 `popoverPresentationController?.sourceItem`에 그 버튼을 지정한다.
- 목록 셀 같은 콘텐츠에는 Liquid Glass를 쓰지 않는다. `Info.plist`에 `UIDesignRequiresCompatibility`를 추가하지 않는다.

### 6.5 Swift 스타일

- 들여쓰기는 스페이스 4칸. 중괄호는 같은 줄에서 연다. 파일 끝은 개행으로 끝낸다.
- 클로저에서 `self` 캡처는 `[weak self]` + `guard let self = self else { return }`(또는 `self?.`) 패턴을 쓴다.
- 구독은 `.sink { … }.store(in: &cancellables)` 형태로 쓴다.
- 접근 제어: 외부에서 쓰지 않는 함수는 `private`. 화면 클래스는 `final`. 상속이 필요한 베이스만 `class`/`public class`로 둔다.
- `guard`로 조기 반환한다. 인덱스 접근 전에는 `guard list.count > indexPath.item else { return … }`처럼 범위를 확인한다.
- 강제 언래핑(`!`)과 `try!`는 새로 추가하지 않는다. 기존의 `as! ChannelListCell` 같은 셀 캐스팅은 관례이므로 새 셀에서만 동일하게 써도 된다.
- 문자열 리터럴 UI 문구는 한국어로 쓴다. 이미 `"cancel".localization`처럼 키를 쓰는 곳은 그 방식을 유지한다.
- 최소 버전은 iOS 16이다. iOS 17 이상 API(`UITab` 18, `setTabBarHidden` 18, `isInspectable` 16.4, Liquid Glass 26 등)는 `#available`로 감싸고 else에 iOS 16에서 되는 대체를 둔다. 반복되는 분기는 확장으로 모은다: 유리 버튼은 `UIButton.Configuration.adaptiveGlass(isProminent:)`, 유리 배경은 `UIVisualEffect.adaptiveGlass()`(iOS 26 미만은 `.gray()`/`.filled()`와 블러)를 쓴다. 탭바는 `UITab` 대신 `viewControllers`로 구성한다. 새 API를 쓸 때 iOS 16에서 가용한지 확인한다.
- 주석은 한국어, `//` 한 줄 주석을 사용하며 "왜"를 설명한다. 사용하지 않는 코드는 새로 주석으로 남기지 않는다.

### 6.6 로그

- 코드에서 `print`를 직접 쓰지 않고 `DLog(_:level:)`을 사용한다. 레벨은 `.info`(기본), `.debug`, `.error`.
- Xcode 콘솔 출력은 `DEBUG` 빌드에서만 한다. `CommonFunctions.swift`의 `DLog` 안에서 `print`로 출력한다(`[LEVEL] 메시지 (파일:줄)`). CommonUtils 1.0.17의 `DebugLog(isDebugPrint: true)`는 `os.Logger` 출력인데 이 프로젝트의 Xcode 콘솔에는 나오지 않아 쓰지 않는다. 별도 로그 함수를 만들지 않는다.
- **파일 로그**: 실사용 빌드에서도 `DLog`가 오류(`level: .error`)와 `[영역.기능]` 태그로 시작하는 로그를 CommonUtils `DebugLoggerManager`로 `Documents/Logs`에 쌓는다(하루 단위, 30일, 최대 50MB, 디스크 여유 1GB 미만이면 중단). 태그 없는 info·debug 로그(채널 목록 HTML 등 큰 로그)는 파일에 남기지 않는다. 설정의 "로그 기록"으로 끌 수 있고, 설정 → 로그 보기(`AppLogStore`가 읽는다)에서 앱 안에서 바로 읽는다. 문제가 생기면 로그 보기에서 복사·공유해 전달한다. 오류와 Cast·VOD 동작은 반드시 태그를 붙여 남긴다.
- 기능별로 검색하기 쉽게 메시지는 `[영역.기능] 이벤트 key=value` 형식으로 쓴다. 예: `DLog("[VOD.WEB] nav-start url=\(LogMask.url(text))")`. 영역은 `APP.SETTINGS`, `VOD.WEB`(웹뷰 이동·오류), `VOD.SCRIPT`(스크립트 설정·실행), `VOD.NET`(스크립트가 본 요청), `VOD.MEDIA`(감지한 영상 주소), `VOD.CAST`(Cast 주소 감지·전송·네이티브 재생), `VOD.PIP`(영상 PiP 가능 여부), `SPORTS.LIST`, `SPORTS.PLAY`를 쓰고 새 영역은 같은 형식으로 추가한다. 콘솔 검색창에 `[VOD.`처럼 영역으로, `[VOD.SCRIPT]`처럼 기능으로 거른다. 이벤트 이름은 `nav-start`, `load-failed`처럼 하이픈으로 잇는다.
- 개인정보·쿠키·토큰을 로그로 남기지 않는다. 주소는 `LogMask.url(_:)`로 쿼리 값을 가려서 넣는다.
- 분석용 화면 로그는 `viewDidAppear`에 주석으로 남아 있는 `AnalyticsManager.setScreenName` 형식을 참고한다(현재 비활성).

## 7. 작업 절차

1. 요청 범위를 파악하고, 영향받는 화면(iPhone/iPad/iPhone Duo 접힘·펼침)과 공통 코드를 확인한다.
2. 같은 역할의 기존 파일을 열어 형식을 맞춘 뒤 구현한다. 공통 헬퍼가 있으면 재사용한다.
3. 새 파일은 위 구조 규칙에 맞는 폴더에 만든다. 파일 시스템 동기화 그룹이므로 `project.pbxproj`는 수정하지 않는다.
4. 빌드 설정·의존성·Info.plist를 건드렸다면 4·5장을 갱신한다.
5. 구조나 특징이 달라졌다면 이 문서를 수정한다(0장 1번).
6. 빌드 확인이 필요하면 사용자의 Xcode 환경을 기준으로 안내한다. 예: `xcodebuild -project LiveTV.xcodeproj -scheme LiveTV-Dev -destination 'generic/platform=iOS Simulator' build`. 요청이 없으면 테스트 코드를 추가하지 않는다(현재 테스트 타깃 없음).
7. 커밋 메시지는 기존 이력처럼 날짜와 작업 내용을 짧은 한국어로 적는다(예: `2024.10.25 ipad UI 추가.`). 사용자가 요청하기 전에는 커밋하지 않는다.
8. 브랜치·PR·릴리즈는 GitHub Actions로 자동화되어 있다.
   - 브랜치 이름이 PR 대상과 라벨을 정한다: `feature/*` → `develop`(`enhancement`), `fix/*` → `develop`(`bug`), `hotfix/*` → `main`(`bug`), `develop` → `main`(`release`). 새 작업 브랜치는 이 접두어를 쓴다.
   - PR 제목은 브랜치의 첫 커밋 제목이 되므로 첫 커밋 메시지를 작업 내용이 드러나게 쓴다.
   - 릴리즈 노트의 원본은 `CHANGELOG.md`다. 사용자에게 보이는 변경(기능 추가, 동작 변경, 버그 수정)을 한 PR에 담을 때 `## [Unreleased]` 아래 `### 새 기능` / `### 변경` / `### 버그 수정` / `### 기타` 중 맞는 곳에 한국어 한 줄로 추가한다. 릴리즈할 때 `[Unreleased]` 내용을 `## [x.y.z] - YYYY-MM-DD` 섹션으로 옮긴다.
   - 릴리즈 워크플로는 태그와 같은 `[x.y.z]` 섹션을 `CHANGELOG.md`에서 꺼내 노트로 쓴다. 섹션이 없거나 비어 있으면 실패하므로, 버전을 올리면(`MARKETING_VERSION`) 같은 작업에서 `CHANGELOG.md`도 함께 쓴다.
   - 버전 태그는 `MARKETING_VERSION`과 같은 `x.y.z` 형식이다(`v` 접두어 없음, 기존 태그 `1.0.0`, `1.0.1`). 직접 실행 시 버전을 비우면 `Release.xcconfig` 값을 쓴다.
   - PR 자동 생성은 저장소 설정 "Allow GitHub Actions to create and approve pull requests"가 켜져 있어야 한다.
   - 워크플로의 셸에는 브랜치 이름·커밋 메시지 같은 값을 `${{ }}`로 직접 넣지 않고 `env`로 넘긴다(스크립트 주입 방지).

## 8. 알려진 특이사항 (수정 요청이 없으면 그대로 둔다)

- `ChannelListViewController`와 `ChannelListView`가 각각 `WKWebView`를 만든다. 목록은 화면 뒤에 깔린 웹뷰의 HTML에서 얻으므로 웹뷰를 제거하거나 숨김 해제하지 않는다.
- `BaseUrlPathDefine.radioList`는 정의만 있고 사용하지 않는다.
- `SceneDelegate`에 `sleep(1)`이 있다(런치 화면 노출용).
- `BaseWebViewController`(진입점인 `showWebView`는 호출처가 없다)와 `UIViewController+Extension`의 카메라·사진 선택 함수처럼, 현재 화면에서 호출하지 않는 공통 코드가 있다. 삭제 요청이 없으면 그대로 둔다.
- `Base.lproj`(앱 루트)는 비어 있고, 런치 화면은 `Resources/Base.lproj`에 있다.
