//
//  SportsListCell.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import UIKit
import Then
import SnapKit

final class SportsListCell: UICollectionViewCell {

    let contentBoxView = UIView().then {
        $0.backgroundColor = UIColor.named(.backgroundBoxColor)
    }

    // 종목 아이콘 (축구, 농구)
    let categoryIconView = UIImageView().then {
        $0.contentMode = .scaleAspectFit
    }

    // 종목, 리그, 시작 시간
    let infoLabel = UILabel().then {
        $0.numberOfLines = 1
    }

    // 방송 중이면 LIVE, 방송 전이면 "방송 전"
    let statusLabel = UILabel().then {
        $0.numberOfLines = 1
    }

    let titleLabel = UILabel().then {
        $0.numberOfLines = 2
    }

    // 목록형에서만 보이는 아래 구분선
    let bottomLineView = UIView().then {
        $0.backgroundColor = UIColor.named(.borderOpaque)
        $0.isHidden = true
    }

    private var isCardStyle: Bool = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        contentView.addSubview(contentBoxView)

        contentBoxView.snp.makeConstraints {
            $0.edges.equalToSuperview()
        }

        [categoryIconView, infoLabel, statusLabel, titleLabel, bottomLineView].forEach {
            contentBoxView.addSubview($0)
        }

        statusLabel.setContentHuggingPriority(.required, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        statusLabel.snp.makeConstraints {
            $0.top.equalToSuperview().inset(10)
            $0.trailing.equalToSuperview().inset(12)
        }

        categoryIconView.snp.makeConstraints {
            $0.leading.equalToSuperview().inset(12)
            $0.centerY.equalTo(infoLabel)
            $0.width.height.equalTo(16)
        }

        infoLabel.snp.makeConstraints {
            $0.top.equalToSuperview().inset(10)
            $0.leading.equalTo(categoryIconView.snp.trailing).offset(6)
            $0.trailing.lessThanOrEqualTo(statusLabel.snp.leading).offset(-8)
        }

        titleLabel.snp.makeConstraints {
            $0.top.equalTo(infoLabel.snp.bottom).offset(6)
            $0.leading.trailing.equalToSuperview().inset(12)
            $0.bottom.lessThanOrEqualToSuperview().inset(10)
        }

        bottomLineView.snp.makeConstraints {
            $0.leading.trailing.bottom.equalToSuperview()
            $0.height.equalTo(1)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if isCardStyle {
            contentBoxView.layer.cornerRadius = 8
            contentBoxView.layer.borderWidth = 1
            contentBoxView.layer.borderColor = UIColor.named(.borderOpaque).cgColor
            contentBoxView.layer.makeShadow(y: 2, blur: 4)
            contentBoxView.backgroundColor = UIColor.named(.backgroundBoxColor)
        } else {
            // 카드형에서 쓰던 모서리·테두리·그림자를 지운다.
            contentBoxView.layer.cornerRadius = 0
            contentBoxView.layer.borderWidth = 0
            contentBoxView.layer.shadowOpacity = 0
            contentBoxView.backgroundColor = UIColor.named(.backgroundColor)
        }
    }
}

extension SportsListCell {
    func updateUI(match: SportsMatchModel, isCardStyle: Bool) {
        if self.isCardStyle != isCardStyle {
            self.isCardStyle = isCardStyle
            setNeedsLayout()
        }
        bottomLineView.isHidden = isCardStyle

        // 어떤 종목인지 바로 알 수 있도록 종목 아이콘과 이름을 앞에 둔다.
        categoryIconView.image = UIImage(systemName: match.category.symbolName)
        categoryIconView.tintColor = .named(.contentSecondary)
        let info = [match.category.title, match.league, match.time].filter { $0.isEmpty == false }.joined(separator: " · ")
        infoLabel.attributedText = info.toAttributed(fontType: .sb12px, color: .named(.contentSecondary))

        if match.isOnAir {
            // 볼 수 있는 경기: 또렷하게 보이고 LIVE 표시를 붙인다.
            contentView.alpha = 1
            statusLabel.attributedText = "LIVE".toAttributed(fontType: .b12px, color: .named(.error), alignment: .right)
            titleLabel.attributedText = match.title.toAttributed(fontType: .sb15px, color: .named(.contentPrimary))
        } else {
            // 볼 수 없는 경기: 흐리게 보여 주고 누를 수 없다.
            contentView.alpha = 0.45
            statusLabel.attributedText = "방송 전".toAttributed(fontType: .r12px, color: .named(.contentTertiary), alignment: .right)
            titleLabel.attributedText = match.title.toAttributed(fontType: .sb15px, color: .named(.contentSecondary))
        }
    }
}
