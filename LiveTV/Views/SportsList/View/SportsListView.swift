//
//  SportsListView.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import UIKit
@preconcurrency import WebKit
import SnapKit
import Then

final class SportsListView: UIView {

    // 사이트(broad.php)를 열어 iframe 주소를 읽는 용도다. 화면 뒤에 깔아 두고 숨김 해제하지 않는다.
    var webView: WKWebView!

    var refreshControl = UIRefreshControl()

    let collectionView = UICollectionView(frame: CGRect.zero, collectionViewLayout: UICollectionViewLayout()).then {
        $0.backgroundColor = UIColor.named(.backgroundColor)
        $0.register(SportsListCell.self, forCellWithReuseIdentifier: SportsListCell.identifier)
        $0.showsHorizontalScrollIndicator = false
        $0.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        $0.isPagingEnabled = false
        $0.isUserInteractionEnabled = true
        $0.bounces = true
        $0.alwaysBounceVertical = true
    }

    // 종목 선택. 네비게이션 바의 titleView로 쓴다.
    let categoryControl = UISegmentedControl(items: SportsCategory.allCases.map { $0.title }).then {
        $0.selectedSegmentIndex = 0
    }

    let emptyLabel = UILabel().then {
        $0.attributedText = "표시할 경기가 없습니다.".toAttributed(fontType: .sb15px, color: .named(.contentTertiary), alignment: .center)
        $0.isHidden = true
    }

    // true: 접힌 화면(한 칸)의 카드형 그리드, false: 펼친 화면 목록 칼럼의 한 줄 목록.
    // 기기 종류가 아니라 split view의 접힘 상태로 정한다(iPhone Duo는 접고 펼 때 바뀐다).
    private(set) var isCardStyle: Bool = true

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
        webView = WKWebView(frame: .zero, configuration: config)
        webView.backgroundColor = UIColor.named(.backgroundColor)
        // 커스텀 User-Agent 설정 (모바일 에이전트로 고정)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

        [webView, collectionView, emptyLabel].forEach {
            addSubview($0)
        }

        webView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }

        // 목록은 Liquid Glass 바 아래까지 스크롤되도록 상단을 뷰 끝에 맞춘다.
        collectionView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }

        emptyLabel.snp.makeConstraints {
            $0.center.equalToSuperview()
            $0.leading.trailing.equalToSuperview().inset(16)
        }

        collectionView.refreshControl = refreshControl
        collectionView.collectionViewLayout = makeCollectionViewLayout(isCardStyle: isCardStyle)
    }

    private func makeCollectionViewLayout(isCardStyle: Bool) -> UICollectionViewFlowLayout {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        // 좌우 safe area(iPhone Duo의 세로 바 등)는 SportsListViewController의 insetForSectionAt에서 더한다.
        if isCardStyle {
            layout.minimumInteritemSpacing = 16
            layout.minimumLineSpacing = 10
            layout.sectionInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        } else {
            layout.minimumInteritemSpacing = 0
            layout.minimumLineSpacing = 0
            layout.sectionInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        }
        return layout
    }
}

// MARK: - extensions
extension SportsListView {
    func updateLayout(isCardStyle: Bool) {
        guard self.isCardStyle != isCardStyle else { return }
        self.isCardStyle = isCardStyle
        collectionView.setCollectionViewLayout(makeCollectionViewLayout(isCardStyle: isCardStyle), animated: false)
    }
}
