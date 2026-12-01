//
//  LogDetailView.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import UIKit
import SnapKit
import Then

final class LogDetailView: UIView {

    // 종류를 고르는 줄. 스크롤하지 않는 콘텐츠이므로 배경을 화면 맨 위(네비게이션 바 뒤)까지 채운다.
    private let filterBarView = UIView().then {
        $0.backgroundColor = UIColor.named(.backgroundColor)
    }

    let filterControl = UISegmentedControl(items: LogFilter.allCases.map { $0.title }).then {
        $0.selectedSegmentIndex = 0
    }

    let textView = UITextView().then {
        $0.isEditable = false
        $0.backgroundColor = UIColor.named(.backgroundColor)
        $0.textColor = UIColor.named(.contentPrimary)
        $0.font = ComponentFont.r11px.font
        $0.alwaysBounceVertical = true
        $0.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
    }

    let emptyLabel = UILabel().then {
        $0.attributedText = "해당하는 로그가 없습니다.".toAttributed(fontType: .sb15px, color: .named(.contentTertiary), alignment: .center)
        $0.isHidden = true
    }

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
        [textView, filterBarView, emptyLabel].forEach {
            addSubview($0)
        }
        filterBarView.addSubview(filterControl)

        filterBarView.snp.makeConstraints {
            $0.top.leading.trailing.equalToSuperview()
            $0.bottom.equalTo(filterControl).offset(8)
        }

        filterControl.snp.makeConstraints {
            $0.top.equalTo(safeAreaLayoutGuide).offset(8)
            $0.leading.trailing.equalTo(safeAreaLayoutGuide).inset(16)
        }

        textView.snp.makeConstraints {
            $0.top.equalTo(filterBarView.snp.bottom)
            $0.leading.trailing.bottom.equalToSuperview()
        }

        emptyLabel.snp.makeConstraints {
            $0.center.equalTo(textView)
            $0.leading.trailing.equalToSuperview().inset(16)
        }
    }
}
