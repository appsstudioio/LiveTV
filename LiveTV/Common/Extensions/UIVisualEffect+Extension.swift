//
//  UIVisualEffect+Extension.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/30/26.
//

import UIKit

extension UIVisualEffect {

    // 커스텀 뷰의 배경 효과. iOS 26 이상은 Liquid Glass, 그 아래는 반투명 블러다.
    static func adaptiveGlass() -> UIVisualEffect {
        if #available(iOS 26.0, *) {
            return UIGlassEffect()
        }
        return UIBlurEffect(style: .systemChromeMaterial)
    }
}
