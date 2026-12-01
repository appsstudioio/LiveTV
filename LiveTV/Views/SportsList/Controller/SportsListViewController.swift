//
//  SportsListViewController.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import UIKit
@preconcurrency import WebKit
import SnapKit
import Then
import Combine

final class SportsListViewController: BaseViewController {

    let subViews = SportsListView()
    let viewModel = SportsListViewModel()

    // 목록 새로고침이나 채널 선택이 진행 중이면 다른 요청을 받지 않는다.
    private var isLoading = false

    // 사이트(broad.php)를 정상으로 열면 iframe 안에 목록이 그려지고, 경기를 누르면 그 안에 플레이어 iframe이 생긴다.
    // 사이트가 iframe 밖의 직접 접근을 막으므로, 앱은 그려진 화면을 모든 프레임에서 읽는다(SportsWebScript).
    private let listWaiter = OneShotWaiter<String>() // 목록 화면의 HTML
    private let streamWaiter = OneShotWaiter<(url: String, frameUrl: String)>() // 플레이어 프레임의 영상 주소
    private var expectedChannel = ""
    private var listFrameInfo: WKFrameInfo? // 목록이 그려진 프레임. 채널 버튼을 누를 때 쓴다.
    private var listLoadedAt = Date.distantPast

    // 크기가 바뀌었을 때만 셀 크기를 다시 계산하려고 마지막 폭과 safe area를 기억한다.
    private var lastCollectionViewWidth: CGFloat = 0
    private var lastSafeAreaInsets: UIEdgeInsets = .zero

    // split view가 접혀 있거나(한 칸) split view 밖에 있으면 카드형, 펼쳐져 있으면 목록형.
    private var isCollapsedLayout: Bool {
        return splitViewController?.isCollapsed ?? true
    }

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setBinding()
        reloadList()
    }

    // iPhone Duo는 사용 중에 접고 펴면서 크기가 바뀐다. 크기에 따른 레이아웃은 시작할 때 한 번이 아니라 여기서 매번 맞춘다.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateLayoutStyle()
        // 폭이나 좌우 safe area(세로 바 위치)가 바뀌면 셀 크기와 여백을 다시 계산한다.
        let collectionViewWidth = subViews.collectionView.bounds.width
        let safeAreaInsets = subViews.collectionView.safeAreaInsets
        if lastCollectionViewWidth != collectionViewWidth || lastSafeAreaInsets != safeAreaInsets {
            lastCollectionViewWidth = collectionViewWidth
            lastSafeAreaInsets = safeAreaInsets
            subViews.collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    override var hidesBottomBarWhenPushed: Bool {
        get { return true }
        set { super.hidesBottomBarWhenPushed = newValue }
    }

    // MARK: - functions
    private func setBinding() {
        viewModel.state.updateUI.sink { [weak self] _ in
            guard let self = self else { return }
            self.subViews.emptyLabel.isHidden = (self.viewModel.listData.isEmpty == false)
            self.subViews.collectionView.reloadData()
        }.store(in: &cancellables)

        subViews.categorySelected.sink { [weak self] category in
            self?.changeCategory(category)
        }.store(in: &cancellables)
    }

    private func setupUI() {
        view.backgroundColor = .named(.backgroundColor)
        view.addSubview(subViews)
        hideNavigationLeftButton(hidden: true)
        setNavigationBarTitle("스포츠 채널")

        makeSubViewsConstraints(isCardStyle: subViews.isCardStyle)
        // 화면 뒤의 웹뷰도 스크롤 뷰를 가지므로, 바의 스크롤 엣지 효과가 따라갈 스크롤 뷰를 지정한다.
        setContentScrollView(subViews.collectionView, for: .all)

        subViews.webView.navigationDelegate = self
        // 목록 프레임과 플레이어 프레임의 화면을 읽어 앱으로 전달한다.
        let contentController = subViews.webView.configuration.userContentController
        contentController.add(self, name: SportsWebScript.handlerName)
        contentController.addUserScript(WKUserScript(source: SportsWebScript.readFrames, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
#if DEVELOP
        if #available(iOS 16.4, *) {
            subViews.webView.isInspectable = true
        }
#endif
        subViews.collectionView.delegate = self
        subViews.collectionView.dataSource = self

        subViews.refreshControl.addTarget(self, action: #selector(reloadList), for: UIControl.Event.valueChanged)
    }

    private func makeSubViewsConstraints(isCardStyle: Bool) {
        subViews.snp.remakeConstraints {
            // 상단은 safe area가 아닌 view에 맞춰 목록이 Liquid Glass 네비게이션 바 아래로 스크롤되게 한다.
            $0.top.equalToSuperview()
            if isCardStyle {
                $0.leading.trailing.bottom.equalToSuperview()
            } else {
                $0.leading.trailing.bottom.equalTo(self.view.safeAreaLayoutGuide)
            }
        }
    }

    // 종목을 바꾸면 목록을 처음부터 보여 준다. 서버에는 다시 접속하지 않는다.
    private func changeCategory(_ category: SportsCategory) {
        viewModel.changeCategory(category)
        subViews.updateSelectedCategory(category)
        let topOffset = CGPoint(x: 0, y: -subViews.collectionView.adjustedContentInset.top)
        subViews.collectionView.setContentOffset(topOffset, animated: false)
    }

    private func beginLoading() -> Bool {
        guard isLoading == false else { return false }
        isLoading = true
        if subViews.refreshControl.isRefreshing == false {
            ProgressHUD.animate(interaction: false)
        }
        return true
    }

    private func endLoading() {
        isLoading = false
        if subViews.refreshControl.isRefreshing {
            subViews.refreshControl.endRefreshing()
        }
        ProgressHUD.dismiss()
    }

    // 목록을 가져올 때마다 사이트를 새로 열어 iframe 안에 그려진 목록을 읽는다.
    @objc private func reloadList() {
        Task { [weak self] in
            guard let self = self else { return }
            guard self.beginLoading() else {
                self.subViews.refreshControl.endRefreshing()
                return
            }
            defer { self.endLoading() }
            do {
                let html = try await self.openSportsPage()
                let matches = try self.viewModel.parseList(html)
                self.viewModel.setListData(matches)
                DLog("[SPORTS.LIST] load-ok total=\(matches.count) onAir=\(matches.filter { $0.isOnAir }.count)")
            } catch {
                DLog("[SPORTS.LIST] load-failed error=\(error.localizedDescription)", level: .error)
                ToastView.show(.error, message: error.localizedDescription)
            }
        }
    }

    // 채널을 선택할 때마다 사이트 화면에서 그 채널을 눌러, 새로 만들어진 플레이어 프레임의 영상 주소를 읽는다.
    private func playMatch(_ match: SportsMatchModel) {
        guard let channel = match.channel else { return }
        Task { [weak self] in
            guard let self = self else { return }
            guard self.beginLoading() else { return }
            defer { self.endLoading() }
            do {
                try await self.ensureListFrame()
                let stream = try await self.requestStream(channel: channel)
                guard let hlsUrl = self.viewModel.extractStreamUrl(stream.url) else { throw SportsListError.streamNotFound }
                // 영상 서버는 플레이어 프레임이 속한 사이트의 Referer만 받는다.
                let referer = LogMask.origin(stream.frameUrl) + "/"
                DLog("[SPORTS.PLAY] resolved channel=\(channel) url=\(LogMask.url(hlsUrl)) referer=\(referer)")
                let videoData = VideoPlayerModel(videoUrl: hlsUrl, titleName: match.title, httpHeaders: ["Referer": referer])
                self.showVideoPlayer(videoData)
            } catch {
                DLog("[SPORTS.PLAY] resolve-failed channel=\(channel) error=\(error.localizedDescription)", level: .error)
                ToastView.show(.error, message: error.localizedDescription)
            }
        }
    }

    private func showVideoPlayer(_ videoData: VideoPlayerModel) {
        // 접힌 화면(한 칸)이면 push, 펼친 화면이면 MainSplitViewController가 상세 칼럼을 바꾼다.
        if isCollapsedLayout {
            let videoViewModel = VideoPlayerViewModel(item: videoData)
            let videoPlayerVC = VideoPlayerViewController(viewModel: videoViewModel)
            self.pushView(videoPlayerVC)
        } else {
            NotificationCenter.default.post(name: NotificationList.showSportsChannelLoad.name,
                                            object: videoData,
                                            userInfo: nil)
        }
    }
}

// MARK: - extensions
extension SportsListViewController {

    // split view의 접힘 상태에 맞춰 카드형/목록형을 바꾼다. MainSplitViewController가 접힘·펼침 때도 부른다.
    func updateLayoutStyle() {
        // 시작할 때 split view가 접히면 목록 화면의 view가 아직 없을 수 있다. 그때는 viewDidLayoutSubviews에서 맞춘다.
        guard isViewLoaded, subViews.superview != nil else { return }
        let isCardStyle = isCollapsedLayout
        guard subViews.isCardStyle != isCardStyle else { return }
        subViews.updateLayout(isCardStyle: isCardStyle)
        makeSubViewsConstraints(isCardStyle: isCardStyle)
        subViews.collectionView.reloadData()
    }

    // 사이트를 새로 열고 iframe 안에 목록이 그려질 때까지 기다린다. 목록 화면의 HTML을 돌려준다.
    // 사이트가 Cloudflare 확인 화면을 먼저 보여 줄 수 있어, 목록이 나타날 때까지 기다린다.
    private func openSportsPage() async throws -> String {
        // 호스트가 비어 있으면 "/broad.php"처럼 스킴 없는 주소가 되어 웹뷰가 "URL을 표시할 수 없음"으로 실패한다.
        let sportsUrl = BaseUrlPathDefine.sportsList.url
        DLog("[SPORTS.LIST] open-page url=\(sportsUrl)")
        guard BaseHostUrlDefine.sportsHostURL.hasPrefix("http") else { throw SportsListError.invalidHost }
        guard let url = URL(string: sportsUrl) else { throw SportsListError.invalidUrl }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        listFrameInfo = nil
        return try await listWaiter.wait(seconds: 30) {
            subViews.webView.load(request)
        }
    }

    // 최근에 연 목록 프레임이 있으면 그대로 쓰고, 없으면 사이트를 다시 연다.
    private func ensureListFrame() async throws {
        if listFrameInfo != nil, Date().timeIntervalSince(listLoadedAt) < 300 { return }
        _ = try await openSportsPage()
    }

    // 목록 프레임에서 채널 버튼을 눌러, 사이트가 만든 플레이어 프레임의 영상 주소를 받는다.
    private func requestStream(channel: String) async throws -> (url: String, frameUrl: String) {
        // 스크립트에 넘기는 값이므로 live + 숫자만 허용한다.
        guard channel.range(of: "^live\\d{1,6}$", options: .regularExpression) != nil,
              let frame = listFrameInfo else { throw SportsListError.streamNotFound }
        expectedChannel = channel
        return try await streamWaiter.wait(seconds: 20) {
            subViews.webView.callAsyncJavaScript(SportsWebScript.clickChannel, arguments: ["channel": channel], in: frame, in: .page) { [weak self] result in
                switch result {
                case .success(let value):
                    DLog("[SPORTS.PLAY] click channel=\(channel) result=\(String(describing: value))")
                    if (value as? String) == "no-button" {
                        // 목록이 바뀌어 버튼이 없다. 다음에는 사이트를 다시 열게 한다.
                        self?.listFrameInfo = nil
                        self?.streamWaiter.finish(.failure(SportsListError.streamNotFound))
                    }
                case .failure(let error):
                    DLog("[SPORTS.PLAY] click-failed channel=\(channel) error=\(error.localizedDescription)", level: .error)
                    self?.listFrameInfo = nil
                    self?.streamWaiter.finish(.failure(SportsListError.streamNotFound))
                }
            }
        }
    }
}

// MARK: - SplitListViewController
extension SportsListViewController: SplitListViewController {}

// MARK: - UICollectionViewDataSource
extension SportsListViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 1
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel.listData.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: SportsListCell.identifier, for: indexPath) as! SportsListCell
        guard viewModel.listData.count > indexPath.item else { return cell }
        cell.updateUI(match: viewModel.listData[indexPath.item], isCardStyle: subViews.isCardStyle)
        return cell
    }
}

// MARK: - UICollectionViewDelegate
extension SportsListViewController: UICollectionViewDelegate {

    // 방송 전인 경기는 선택할 수 없다.
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        guard viewModel.listData.count > indexPath.item else { return false }
        return viewModel.listData[indexPath.item].isOnAir
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.listData.count > indexPath.item else { return }
        playMatch(viewModel.listData[indexPath.item])
    }
}

// MARK: - UICollectionViewDelegateFlowLayout
extension SportsListViewController: UICollectionViewDelegateFlowLayout {
    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        // 섹션 여백에 좌우 safe area를 더했으므로(insetForSectionAt) 폭도 safe area 안쪽으로 계산한다.
        let safeAreaInsets = collectionView.safeAreaInsets
        let availableWidth = collectionView.bounds.width - safeAreaInsets.left - safeAreaInsets.right
        // 경기명과 시간을 읽기 쉽도록 어떤 화면에서도 한 줄에 경기 하나씩 보여 준다.
        // 접힌 화면은 카드 모양(좌우 여백), 펼친 화면은 목록 모양이다.
        if subViews.isCardStyle {
            let sideInset = (collectionViewLayout as? UICollectionViewFlowLayout)?.sectionInset ?? .zero
            let cardWidth = floor(availableWidth - sideInset.left - sideInset.right)
            guard cardWidth > 0 else { return .zero }
            return CGSize(width: cardWidth, height: 84)
        } else {
            return CGSize(width: max(availableWidth, 0), height: 76)
        }
    }

    // iOS 27.1 SDK의 iPhone Duo는 툴바가 화면 옆에 세로로 붙는다. 세로 스크롤 목록은 좌우 safe area가 contentInset에 들어가지 않으므로 직접 더한다.
    public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        let baseInset = (collectionViewLayout as? UICollectionViewFlowLayout)?.sectionInset ?? .zero
        let safeAreaInsets = collectionView.safeAreaInsets
        return UIEdgeInsets(top: baseInset.top,
                            left: baseInset.left + safeAreaInsets.left,
                            bottom: baseInset.bottom,
                            right: baseInset.right + safeAreaInsets.right)
    }
}

// MARK: - WKScriptMessageHandler
extension SportsListViewController: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == SportsWebScript.handlerName,
              let body = message.body as? [String: Any],
              let kind = body["kind"] as? String else { return }
        let frameUrl = body["frame"] as? String ?? ""
        switch kind {
        case "list":
            guard let html = body["html"] as? String else { return }
            listFrameInfo = message.frameInfo
            listLoadedAt = Date()
            DLog("[SPORTS.LIST] frame-list htmlBytes=\(html.utf8.count) frame=\(LogMask.origin(frameUrl))")
            listWaiter.finish(.success(html))
        case "stream":
            guard let url = body["url"] as? String else { return }
            DLog("[SPORTS.PLAY] frame-stream url=\(LogMask.url(url)) frame=\(LogMask.origin(frameUrl))")
            // 방금 누른 채널의 주소만 받는다. 이전 채널의 프레임이 늦게 보낸 주소는 무시한다.
            guard expectedChannel.isEmpty == false, url.contains("/\(expectedChannel)") else { return }
            streamWaiter.finish(.success((url, frameUrl)))
        default:
            break
        }
    }
}

// MARK: - WKNavigationDelegate
extension SportsListViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DLog("[SPORTS.LIST] nav-finish url=\(LogMask.url(webView.url?.absoluteString ?? ""))")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    private func handleNavigationError(_ error: Error) {
        DLog("[SPORTS.LIST] nav-error code=\((error as NSError).code) desc=\(error.localizedDescription)", level: .error)
        // 확인 화면이 넘어가면서 이전 요청이 취소된 경우는 실패가 아니다.
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        listWaiter.finish(.failure(error))
    }
}

// MARK: - OneShotWaiter
// 값이 올 때까지 한 번만 기다리는 도우미. 시간이 지나면 timeout 오류로 끝낸다.
@MainActor
private final class OneShotWaiter<Value> {

    private var continuation: CheckedContinuation<Value, Error>?
    private var timeoutTask: Task<Void, Never>?

    func wait(seconds: Double, start: () -> Void) async throws -> Value {
        // 이전 대기가 남아 있으면 먼저 끝낸다.
        finish(.failure(CancellationError()))
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                guard Task.isCancelled == false else { return }
                self?.finish(.failure(SportsListError.timeout))
            }
            start()
        }
    }

    func finish(_ result: Result<Value, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let continuation = continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }
}
