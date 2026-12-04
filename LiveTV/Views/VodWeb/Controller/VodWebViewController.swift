//
//  VodWebViewController.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import UIKit
import AVKit
@preconcurrency import WebKit
import GoogleCast
import SnapKit
import Then
import Combine

final class VodWebViewController: BaseViewController {

    let subViews = VodWebView()
    let viewModel = VodWebViewModel()

    // 스크롤 방향을 알아내려고 마지막 위치를 기억한다.
    private var lastOffsetY: CGFloat = 0

    // 사이트 플레이어가 만든 Cast용 재생 목록 주소. 이 주소가 있을 때만 상단 Cast·네이티브 재생 버튼이 나타난다.
    private var castSource: (url: String, frameUrl: String)?

    // 플레이어 미지원 안내를 한 번만 보여 주려고 기억한다.
    private var didShowPlayerNotice = false

    // 영상이 들어 있는 프레임(플레이어 iframe). PiP 버튼이 이 프레임에서 스크립트를 실행한다.
    private var videoFrameInfo: WKFrameInfo?

    deinit {
        GCKCastContext.sharedInstance().sessionManager.remove(self)
    }

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
        loadHome()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 이 화면은 주소창과 버튼을 하단 바에 두므로 상단 네비게이션 바를 숨긴다.
        navigationController?.setNavigationBarHidden(true, animated: animated)
        // 웹 영상의 소리가 무음 스위치에 막히지 않도록 재생용 오디오 세션을 켠다.
        setAudioSessionActive(true)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // 다른 탭으로 옮겨 가면 웹 영상 재생을 멈춘다. 실시간 채널과 소리가 겹치지 않게 한다.
        // 영상 전체 화면이 이 화면을 덮을 때도 viewDidDisappear가 불리므로, 이 탭이 아직 선택되어 있으면 멈추지 않는다.
        guard tabBarController?.selectedViewController !== navigationController else { return }
        DLog("[VOD.PLAYER] pause reason=tab-changed")
        subViews.webView.pauseAllMediaPlayback(completionHandler: nil)
    }

    // MARK: - functions
    private func setBinding() {
        // 웹 페이지 뒤로·앞으로 이동은 네비게이션 바가 아니라 하단 바의 버튼으로 둔다. 이 화면은 탭의 첫 화면이다.
        subViews.backButton.tapPublisher.sink { [weak self] in
            guard let self = self, self.subViews.webView.canGoBack else { return }
            self.subViews.webView.goBack()
        }.store(in: &cancellables)

        subViews.forwardButton.tapPublisher.sink { [weak self] in
            guard let self = self, self.subViews.webView.canGoForward else { return }
            self.subViews.webView.goForward()
        }.store(in: &cancellables)

        subViews.pipButton.tapPublisher.sink { [weak self] in
            self?.togglePictureInPicture()
        }.store(in: &cancellables)

        // 이미 Cast 기기에 연결되어 있으면 바로 보내고, 연결 전이면 SDK가 기기 선택 창을 띄운다(연결이 끝나면 sessionManager(_:didStart:)).
        subViews.castButton.tapPublisher.sink { [weak self] in
            guard GCKCastContext.sharedInstance().sessionManager.currentSession != nil else { return }
            self?.castCurrent()
        }.store(in: &cancellables)

        subViews.nativePlayButton.tapPublisher.sink { [weak self] in
            self?.playNatively()
        }.store(in: &cancellables)

        // 리스너는 SDK가 약하게 보유하므로 deinit에서 해제한다.
        GCKCastContext.sharedInstance().sessionManager.add(self)

        // 앱 설정에서 기본 URL을 바꾸면 새 주소의 홈으로 이동한다.
        NotificationCenter.default.publisher(for: NotificationList.changedVodBaseUrl.name)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DLog("[VOD.WEB] baseUrl-changed → reload home")
                self?.loadHome()
            }.store(in: &cancellables)

        // 스크롤을 내리면 하단 바를 숨기고, 올리면 보여 준다. 맨 위에서는 계속 보인다.
        subViews.webView.scrollView.publisher(for: \.contentOffset)
            .removeDuplicates()
            .sink { [weak self] offset in
                self?.handleScroll(offsetY: offset.y)
            }.store(in: &cancellables)

        // 주소창은 입력 중이 아닐 때만 현재 페이지 주소로 바꾼다.
        subViews.webView.publisher(for: \.url)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] url in
                guard let self = self, self.subViews.urlTextField.isFirstResponder == false else { return }
                self.subViews.urlTextField.text = url?.absoluteString
            }.store(in: &cancellables)

        subViews.webView.publisher(for: \.canGoBack)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] canGoBack in
                self?.subViews.backButton.isEnabled = canGoBack
            }.store(in: &cancellables)

        subViews.webView.publisher(for: \.canGoForward)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] canGoForward in
                self?.subViews.forwardButton.isEnabled = canGoForward
            }.store(in: &cancellables)

        subViews.webView.publisher(for: \.estimatedProgress)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] progress in
                guard let self = self else { return }
                self.subViews.progressView.isHidden = (progress >= 1)
                self.subViews.progressView.setProgress(Float(progress), animated: true)
            }.store(in: &cancellables)

    }

    private func setupUI() {
        view.backgroundColor = .named(.backgroundColor)
        view.addSubview(subViews)

        subViews.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }

        subViews.urlTextField.delegate = self
        subViews.webView.navigationDelegate = self
        subViews.webView.uiDelegate = self

        // 영상이 있는 프레임을 알아 두고, PiP 버튼이 그 프레임에서 PiP를 켠다. 감지 스크립트와 달리 모든 빌드에서 쓴다.
        let videoContentController = subViews.webView.configuration.userContentController
        videoContentController.add(self, name: VodWebScript.videoHandlerName)
        videoContentController.addUserScript(WKUserScript(source: VodWebScript.trackVideoFrame, injectionTime: .atDocumentStart, forMainFrameOnly: false))

#if DEVELOP
        if #available(iOS 16.4, *) {
            subViews.webView.isInspectable = true
        }
        // 플레이어 iframe까지 모든 프레임에서 영상 주소를 감지해 앱으로 전달한다.
        let contentController = subViews.webView.configuration.userContentController
        contentController.add(self, name: VodWebScript.handlerName)
        let userScript = WKUserScript(source: VodWebScript.detectMedia, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        contentController.addUserScript(userScript)
        DLog("[VOD.SCRIPT] setup handler=\(VodWebScript.handlerName) allFrames=true build=DEVELOP")
        // PiP는 시뮬레이터에서 지원되지 않는다. 기기가 PiP를 지원하는지 먼저 남겨 둔다.
        DLog("[VOD.PIP] device-supported=\(AVPictureInPictureController.isPictureInPictureSupported()) webview-allowsPiP=\(subViews.webView.configuration.allowsPictureInPictureMediaPlayback)")
#else
        DLog("[VOD.SCRIPT] setup skipped reason=not-DEVELOP-build")
#endif
    }

    private func handleScroll(offsetY: CGFloat) {
        let scrollView = subViews.webView.scrollView
        let topY = -scrollView.adjustedContentInset.top
        let delta = offsetY - lastOffsetY
        lastOffsetY = offsetY

        // 맨 위(위로 당겨 튕기는 구간 포함)에서는 항상 보인다.
        guard offsetY > topY + 1 else {
            subViews.setBottomBar(visible: true)
            return
        }
        // 주소를 입력하는 중이거나, 사용자가 스크롤하지 않은 위치 변화(페이지 로드 등)는 무시한다.
        guard subViews.urlTextField.isFirstResponder == false,
              scrollView.isDragging || scrollView.isDecelerating else { return }
        // 아래 끝에서 튕기는 구간은 방향이 흔들리므로 무시한다.
        let maxY = scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
        guard offsetY < maxY else { return }

        if delta > 6 {
            subViews.setBottomBar(visible: false)
        } else if delta < -6 {
            subViews.setBottomBar(visible: true)
        }
    }

    // 사이트 플레이어가 쓰는 MediaSource를 이 기기의 웹뷰가 지원하는지 확인한다.
    // 지원하지 않으면(iOS 17.0 이하 iPhone) 영상이 재생되지 않으므로 한 번만 알려 준다.
    private func handlePlayerCapability(mse: Bool, mms: Bool) {
        DLog("[VOD.PLAYER] capability os=\(UIDevice.current.systemVersion) mse=\(mse) managedMse=\(mms)")
        guard mse == false, mms == false, didShowPlayerNotice == false else { return }
        didShowPlayerNotice = true
        ToastView.show(.error, message: "이 기기의 iOS에서는 VOD 영상을 재생할 수 없습니다. (iPhone은 iOS 17.1 이상 필요)")
    }

    // 영상이 있는 프레임에서 PiP를 켜거나 끈다. 화면 안 플레이어의 PiP 버튼 대신 앱 하단 바의 버튼으로 쓴다.
    private func togglePictureInPicture() {
        guard let frame = videoFrameInfo else {
            DLog("[VOD.PIP] toggle skipped reason=no-video-frame")
            ToastView.show(.info, message: "재생 중인 영상이 없습니다.")
            return
        }
        subViews.webView.evaluateJavaScript(VodWebScript.togglePictureInPicture, in: frame, in: .page) { result in
            switch result {
            case .success(let value):
                DLog("[VOD.PIP] toggle result=\(value)")
                if let text = value as? String, text == "no-video" || text == "unsupported" {
                    ToastView.show(.error, message: "이 영상은 PiP를 지원하지 않습니다.")
                }
            case .failure(let error):
                DLog("[VOD.PIP] toggle failed error=\(error.localizedDescription)", level: .error)
                ToastView.show(.error, message: "PiP를 켜지 못했습니다.")
            }
        }
    }

    // 사이트 플레이어가 만든 Cast용 주소를 받아 둔다. 주소가 있으면 Cast·네이티브 재생 버튼이 나타난다.
    private func handleCastSource(url: String, frameUrl: String) {
        guard url.hasPrefix("http"), castSource?.url != url else { return }
        castSource = (url, frameUrl)
        DLog("[VOD.CAST] source-detected url=\(LogMask.url(url)) frame=\(LogMask.origin(frameUrl))")
        subViews.setCastAvailable(true)
    }

    // 영상 서버는 플레이어 프레임이 속한 사이트의 Referer만 받는다. Chromecast는 헤더를 못 보내므로 폰의 중계 서버가 붙여 준다.
    private func streamHeaders(for source: (url: String, frameUrl: String)) -> [String: String] {
        return ["Referer": LogMask.origin(source.frameUrl) + "/"]
    }

    private func castCurrent() {
        guard let source = castSource else { return }
        let headers = streamHeaders(for: source)
        let title = subViews.webView.title ?? "VOD"
        DLog("[VOD.CAST] cast url=\(LogMask.url(source.url)) referer=\(headers["Referer"] ?? "")")
        // 폰과 TV에서 소리가 겹치지 않도록 웹 영상은 멈춘다.
        subViews.webView.pauseAllMediaPlayback(completionHandler: nil)
        Task {
            do {
                try await CastRelayServer.shared.cast(url: source.url, title: title, headers: headers, isLive: false)
            } catch {
                DLog("[VOD.CAST] cast-failed error=\(error.localizedDescription)", level: .error)
                ToastView.show(.error, message: error.localizedDescription)
            }
        }
    }

    // 사이트 플레이어 대신 앱의 네이티브 플레이어(AVPlayer)로 재생한다. iOS 17.1 미만 iPhone에서 사이트 플레이어가 안 될 때도 쓸 수 있다.
    private func playNatively() {
        guard let source = castSource else { return }
        let title = subViews.webView.title ?? "VOD"
        DLog("[VOD.CAST] native-play url=\(LogMask.url(source.url))")
        subViews.webView.pauseAllMediaPlayback(completionHandler: nil)
        let model = VideoPlayerModel(videoUrl: source.url, titleName: title, httpHeaders: streamHeaders(for: source), isLive: false)
        let playerViewController = VideoPlayerViewController(viewModel: VideoPlayerViewModel(item: model))
        // 이 화면은 네비게이션 바를 숨기고 있으므로, 재생 화면의 바 버튼이 보이도록 먼저 보인다. 돌아오면 viewWillAppear에서 다시 숨긴다.
        navigationController?.setNavigationBarHidden(false, animated: false)
        pushView(playerViewController)
    }

    private func loadHome() {
        guard let url = viewModel.homeUrl else {
            DLog("[VOD.WEB] home-invalid url=\(VodSettings.baseUrl)", level: .error)
            ToastView.show(.error, message: "홈 주소가 올바르지 않습니다. 설정 탭에서 확인해 주세요.")
            return
        }
        load(url)
    }

    private func load(_ url: URL) {
        DLog("[VOD.WEB] load url=\(LogMask.url(url.absoluteString))")
        viewModel.clearDetectedMedia()
        subViews.setBottomBar(visible: true)
        subViews.webView.load(URLRequest(url: url))
    }

}

// MARK: - UITextFieldDelegate
extension VodWebViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        guard let url = viewModel.resolveUrl(textField.text ?? "") else {
            ToastView.show(.error, message: "주소가 올바르지 않습니다.")
            return true
        }
        load(url)
        return true
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        textField.selectAll(nil)
    }

    // 입력을 마치면 현재 페이지 주소로 되돌린다.
    func textFieldDidEndEditing(_ textField: UITextField) {
        textField.text = subViews.webView.url?.absoluteString
    }
}

// MARK: - WKScriptMessageHandler
extension VodWebViewController: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == VodWebScript.videoHandlerName {
            let body = message.body as? [String: Any]
            switch body?["kind"] as? String {
            case "capability":
                handlePlayerCapability(mse: body?["mse"] as? Bool ?? false, mms: body?["mms"] as? Bool ?? false)
            case "cast":
                handleCastSource(url: body?["url"] as? String ?? "", frameUrl: body?["frame"] as? String ?? "")
            default:
                videoFrameInfo = message.frameInfo
            }
            return
        }
        guard message.name == VodWebScript.handlerName,
              let body = message.body as? [String: Any],
              let kind = body["kind"] as? String else { return }
        viewModel.handleScriptMessage(kind: kind,
                                      url: body["url"] as? String ?? "",
                                      frameUrl: body["frame"] as? String ?? "",
                                      isTopFrame: body["top"] as? Bool ?? false)
    }
}

// MARK: - WKNavigationDelegate
extension VodWebViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        // intent://, market:// 같은 앱 이동 주소는 웹뷰가 열 수 없어 오류만 나므로 막는다.
        let scheme = url.scheme?.lowercased() ?? ""
        let isAllowed = ["http", "https", "about", "blob", "data"].contains(scheme)
        if isAllowed == false {
            DLog("[VOD.WEB] nav-blocked scheme=\(scheme) mainFrame=\(navigationAction.targetFrame?.isMainFrame ?? false)")
        }
        decisionHandler(isAllowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        // 다른 페이지로 이동하면 이전 영상의 Cast 주소는 쓰지 않는다.
        castSource = nil
        subViews.setCastAvailable(false)
        DLog("[VOD.WEB] nav-start url=\(LogMask.url(webView.url?.absoluteString ?? ""))")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DLog("[VOD.WEB] nav-finish url=\(LogMask.url(webView.url?.absoluteString ?? "")) title=\(webView.title ?? "")")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    private func handleNavigationError(_ error: Error) {
        let nsError = error as NSError
        DLog("[VOD.WEB] nav-error domain=\(nsError.domain) code=\(nsError.code) desc=\(error.localizedDescription)", level: .error)
        guard nsError.code != NSURLErrorCancelled else { return }
        ToastView.show(.error, message: error.localizedDescription)
    }
}

// MARK: - WKUIDelegate
extension VodWebViewController: WKUIDelegate {

    // 새 창은 같은 사이트 안의 링크만 현재 화면에서 열고, 광고 팝업은 막는다.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil,
           let url = navigationAction.request.url,
           let currentHost = webView.url?.host, url.host == currentHost {
            webView.load(URLRequest(url: url))
        } else {
            DLog("[VOD.WEB] popup-blocked url=\(LogMask.url(navigationAction.request.url?.absoluteString ?? ""))")
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        self.alertWith(title: "", message: message) { _ in
            completionHandler()
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        self.alertConfirmWith(title: "alert_title".localization, message: message) { isOkay in
            completionHandler(isOkay)
        }
    }
}

// MARK: - GCKSessionManagerListener
extension VodWebViewController: GCKSessionManagerListener {

    // 기기 선택 창에서 연결이 끝나면 보고 있던 영상을 바로 보낸다.
    func sessionManager(_ sessionManager: GCKSessionManager, didStart session: GCKSession) {
        DLog("[VOD.CAST] session-started hasSource=\(castSource != nil)")
        guard castSource != nil else { return }
        // 이 화면이 보이지 않을 때(네이티브 재생 화면이 위에 있거나 다른 탭일 때)는 그 화면이 보내므로 중복해서 보내지 않는다.
        guard view.window != nil else { return }
        castCurrent()
    }

    func sessionManager(_ sessionManager: GCKSessionManager, didFailToStart session: GCKSession, withError error: Error) {
        DLog("[VOD.CAST] session-failed error=\(error.localizedDescription)", level: .error)
    }
}
