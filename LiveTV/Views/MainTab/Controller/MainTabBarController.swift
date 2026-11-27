//
//  MainTabBarController.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/26/26.
//

import UIKit

final class MainTabBarController: UITabBarController {

    // MARK: - viewDidLoad()
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    // 접힌 화면의 상태 바 글자색은 보고 있는 탭의 맨 위 화면이 정한다(MainSplitViewController가 이어서 넘긴다).
    override var childForStatusBarStyle: UIViewController? {
        return selectedViewController
    }

    // MARK: - functions
    private func setupUI() {
        // 탭은 처음 선택될 때 화면을 만든다. 스포츠 채널은 첫 진입 전에는 서버에 접속하지 않는다.
        let tvTab = UITab(title: "실시간 채널",
                          image: UIImage(systemName: "tv"),
                          identifier: "tv") { _ in
            return MainSplitViewController(kind: .tv)
        }
        let sportsTab = UITab(title: "스포츠 채널",
                              image: UIImage(systemName: "soccerball"),
                              identifier: "sports") { _ in
            return MainSplitViewController(kind: .sports)
        }
        tabs = [tvTab, sportsTab]
    }
}
