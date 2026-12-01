//
//  SettingsView.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import UIKit
import SnapKit
import Then

final class SettingsView: UIView {

    let tableView = UITableView(frame: .zero, style: .insetGrouped).then {
        $0.backgroundColor = UIColor.named(.backgroundColor)
        $0.register(UITableViewCell.self, forCellReuseIdentifier: UITableViewCell.identifier)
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
        addSubview(tableView)

        // 목록은 상단을 뷰 끝에 맞춰 Liquid Glass 네비게이션 바 아래로 스크롤되게 한다.
        tableView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }
    }
}
