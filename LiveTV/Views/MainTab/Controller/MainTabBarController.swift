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
        // iOS 16부터 쓸 수 있도록 UITab(iOS 18) 대신 viewControllers로 구성한다.
        // 탭의 화면(view)은 처음 선택될 때 만들어지므로, 스포츠·VOD 탭은 선택하기 전에는 서버에 접속하지 않는다.
        let tvViewController = MainSplitViewController(kind: .tv)
        tvViewController.tabBarItem = UITabBarItem(title: "실시간 채널", image: UIImage(systemName: "tv"), selectedImage: nil)

        let sportsViewController = MainSplitViewController(kind: .sports)
        sportsViewController.tabBarItem = UITabBarItem(title: "스포츠 채널", image: UIImage(systemName: "soccerball"), selectedImage: nil)

        let vodViewController = BaseNavigationController(rootViewController: VodWebViewController())
        vodViewController.tabBarItem = UITabBarItem(title: "VOD 채널", image: UIImage(systemName: "play.rectangle"), selectedImage: nil)

        let settingsViewController = BaseNavigationController(rootViewController: SettingsViewController())
        settingsViewController.tabBarItem = UITabBarItem(title: "설정", image: UIImage(systemName: "gearshape"), selectedImage: nil)

        viewControllers = [tvViewController, sportsViewController, vodViewController, settingsViewController]
    }
}
