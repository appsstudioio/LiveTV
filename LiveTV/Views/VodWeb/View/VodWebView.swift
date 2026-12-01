//
//  VodWebView.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import UIKit
@preconcurrency import WebKit
import GoogleCast
import SnapKit
import Then

final class VodWebView: UIView {

    // 하단 컨트롤 바의 높이와 바깥 여백. 웹 페이지 끝이 바에 가려지지 않도록 웹뷰 아래 여백으로도 쓴다.
    private static let barHeight: CGFloat = 60
    private static let barBottomMargin: CGFloat = 8

    var webView: WKWebView!

    // 하단 컨트롤 바: 뒤로·앞으로 버튼과 주소 입력. Liquid Glass 배경을 쓴다.
    let bottomBarView = UIVisualEffectView(effect: UIVisualEffect.adaptiveGlass()).then {
        $0.layer.cornerRadius = 30
        $0.layer.cornerCurve = .continuous
        $0.clipsToBounds = true
    }

    // 상단 버튼 줄: Cast와 네이티브 재생. 영상이 Cast로 보낼 수 있는 상태일 때만 나타난다.
    let topControlsView = UIVisualEffectView(effect: UIVisualEffect.adaptiveGlass()).then {
        $0.layer.cornerRadius = 22
        $0.layer.cornerCurve = .continuous
        $0.clipsToBounds = true
        $0.alpha = 0
        $0.isUserInteractionEnabled = false
    }

    // Cast 버튼은 SDK가 연결 상태 아이콘을 직접 그린다.
    let castButton = GCKUICastButton().then {
        $0.tintColor = UIColor.named(.contentPrimary)
    }

    let nativePlayButton = UIButton(configuration: .plain()).then {
        $0.configuration?.image = UIImage(systemName: "play.rectangle")
        $0.configuration?.baseForegroundColor = UIColor.named(.contentPrimary)
        $0.accessibilityLabel = "네이티브 플레이어로 재생"
    }

    let backButton = UIButton(configuration: .plain()).then {
        $0.configuration?.image = UIImage(systemName: "chevron.backward")
        $0.configuration?.baseForegroundColor = UIColor.named(.contentPrimary)
        $0.accessibilityLabel = "뒤로"
        $0.isEnabled = false
    }

    let forwardButton = UIButton(configuration: .plain()).then {
        $0.configuration?.image = UIImage(systemName: "chevron.forward")
        $0.configuration?.baseForegroundColor = UIColor.named(.contentPrimary)
        $0.accessibilityLabel = "앞으로"
        $0.isEnabled = false
    }

    let pipButton = UIButton(configuration: .plain()).then {
        $0.configuration?.image = UIImage(systemName: "pip.enter")
        $0.configuration?.baseForegroundColor = UIColor.named(.contentPrimary)
        $0.accessibilityLabel = "PiP"
    }

    let urlTextField = UITextField().then {
        $0.font = ComponentFont.r14px.font
        $0.textColor = UIColor.named(.contentPrimary)
        $0.backgroundColor = UIColor.named(.backgroundBoxColor).withAlphaComponent(0.6)
        $0.layer.cornerRadius = 10
        $0.keyboardType = .URL
        $0.returnKeyType = .go
        $0.autocapitalizationType = .none
        $0.autocorrectionType = .no
        $0.clearButtonMode = .whileEditing
        $0.textContentType = .none
        $0.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        $0.leftViewMode = .always
    }


    let progressView = UIProgressView(progressViewStyle: .bar).then {
        $0.progressTintColor = UIColor.named(.mainColor)
        $0.trackTintColor = .clear
        $0.isHidden = true
    }

    private(set) var isBottomBarVisible = true
    private var isCastAvailable = false

    // MARK: - init()
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - functions
    private func setupUI() {
        backgroundColor = UIColor.named(.backgroundColor)

        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // 영상은 화면 안에서 재생하고, PiP와 AirPlay를 허용한다.
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        // isElementFullscreenEnabled는 켜지 않는다. 켜면 사이트 플레이어가 요소 전체 화면(requestFullscreen)을 써서,
        // 이 화면 구성(하단 바, 숨긴 네비게이션 바)에서 전체 화면 전환 후 영상과 웹뷰가 비어 보인다.
        // 끄면 iPhone Safari처럼 영상 자체의 전체 화면(네이티브 플레이어, PiP 버튼 포함)을 쓴다.
        webView = WKWebView(frame: .zero, configuration: config)
        webView.backgroundColor = UIColor.named(.backgroundColor)
        webView.allowsBackForwardNavigationGestures = true
        // 커스텀 User-Agent 설정 (모바일 에이전트로 고정)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        // 하단 바가 떠 있어도 페이지 끝까지 스크롤할 수 있도록 아래 여백을 둔다.
        let bottomInset = Self.barHeight + Self.barBottomMargin * 2
        webView.scrollView.contentInset.bottom = bottomInset
        webView.scrollView.verticalScrollIndicatorInsets.bottom = bottomInset

        [webView, bottomBarView, topControlsView].forEach {
            addSubview($0)
        }

        let topStackView = UIStackView(arrangedSubviews: [castButton, nativePlayButton])
        topStackView.axis = .horizontal
        topStackView.spacing = 4
        topControlsView.contentView.addSubview(topStackView)

        let buttons: [UIView] = [backButton, forwardButton, pipButton]
        [urlTextField, progressView].forEach {
            bottomBarView.contentView.addSubview($0)
        }
        buttons.forEach {
            bottomBarView.contentView.addSubview($0)
        }

        // 웹뷰는 상태 바 아래에서 시작한다. 이 화면은 상단 네비게이션 바를 숨긴다.
        webView.snp.makeConstraints {
            $0.top.leading.trailing.bottom.equalTo(safeAreaLayoutGuide)
        }

        // 상단 버튼 줄은 화면 맨 위 오른쪽에 떠 있다(네비게이션 바를 숨겼으므로 상태 바 아래).
        topControlsView.snp.makeConstraints {
            $0.top.equalTo(safeAreaLayoutGuide).offset(8)
            $0.trailing.equalTo(safeAreaLayoutGuide).inset(12)
            $0.height.equalTo(44)
        }

        topStackView.snp.makeConstraints {
            $0.edges.equalToSuperview().inset(UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8))
        }

        [castButton, nativePlayButton].forEach {
            $0.snp.makeConstraints { make in
                make.width.height.equalTo(36)
            }
        }

        // 하단 바는 키보드가 올라오면 키보드 위로 따라 올라간다.
        bottomBarView.snp.makeConstraints {
            $0.leading.trailing.equalTo(safeAreaLayoutGuide).inset(12)
            $0.bottom.equalTo(keyboardLayoutGuide.snp.top).offset(-Self.barBottomMargin)
            $0.height.equalTo(Self.barHeight)
        }

        progressView.snp.makeConstraints {
            $0.top.leading.trailing.equalToSuperview()
            $0.height.equalTo(2)
        }

        // 한 줄 배치: [뒤로][앞으로][주소 입력][PiP]
        backButton.snp.makeConstraints {
            $0.leading.equalToSuperview().inset(8)
            $0.centerY.equalToSuperview()
            $0.width.height.equalTo(40)
        }

        forwardButton.snp.makeConstraints {
            $0.leading.equalTo(backButton.snp.trailing)
            $0.centerY.equalToSuperview()
            $0.width.height.equalTo(40)
        }

        pipButton.snp.makeConstraints {
            $0.trailing.equalToSuperview().inset(8)
            $0.centerY.equalToSuperview()
            $0.width.height.equalTo(40)
        }

        urlTextField.snp.makeConstraints {
            $0.leading.equalTo(forwardButton.snp.trailing).offset(4)
            $0.trailing.equalTo(pipButton.snp.leading).offset(-4)
            $0.centerY.equalToSuperview()
            $0.height.equalTo(38)
        }
    }
}

// MARK: - extensions
extension VodWebView {

    // 스크롤을 내리면 하단 바를 서서히 숨기고, 올리거나 맨 위에 있으면 다시 보여 준다.
    // 숨긴 동안에는 바 뒤의 웹 화면을 누를 수 있도록 터치를 받지 않는다.
    func setBottomBar(visible: Bool, animated: Bool = true) {
        guard isBottomBarVisible != visible else { return }
        isBottomBarVisible = visible
        bottomBarView.isUserInteractionEnabled = visible
        let changes: () -> Void = { [weak self] in
            self?.bottomBarView.alpha = visible ? 1 : 0
        }
        if animated {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: changes)
        } else {
            changes()
        }
        updateTopControls(animated: animated)
    }

    // 영상이 Cast로 보낼 수 있는 상태가 되면 상단 버튼 줄을 보이고, 아니면 숨긴다.
    func setCastAvailable(_ isAvailable: Bool) {
        guard isCastAvailable != isAvailable else { return }
        isCastAvailable = isAvailable
        updateTopControls(animated: true)
    }

    // 상단 버튼 줄은 Cast가 가능할 때만, 그리고 하단 바와 함께 보인다.
    private func updateTopControls(animated: Bool) {
        let isVisible = isCastAvailable && isBottomBarVisible
        topControlsView.isUserInteractionEnabled = isVisible
        let changes: () -> Void = { [weak self] in
            self?.topControlsView.alpha = isVisible ? 1 : 0
        }
        if animated {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: changes)
        } else {
            changes()
        }
    }
}
