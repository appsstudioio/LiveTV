//
//  LogViewerView.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import UIKit
import SnapKit
import Then

// 날짜별 로그 목록 화면
final class LogViewerView: UIView {

    let tableView = UITableView(frame: .zero, style: .insetGrouped).then {
        $0.backgroundColor = UIColor.named(.backgroundColor)
        $0.register(UITableViewCell.self, forCellReuseIdentifier: UITableViewCell.identifier)
    }

    let emptyLabel = UILabel().then {
        $0.attributedText = "쌓인 로그가 없습니다.".toAttributed(fontType: .sb15px, color: .named(.contentTertiary), alignment: .center)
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
        [tableView, emptyLabel].forEach {
            addSubview($0)
        }

        // 목록은 상단을 뷰 끝에 맞춰 Liquid Glass 네비게이션 바 아래로 스크롤되게 한다.
        tableView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }

        emptyLabel.snp.makeConstraints {
            $0.center.equalToSuperview()
            $0.leading.trailing.equalToSuperview().inset(16)
        }
    }
}
