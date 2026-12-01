//
//  UIButtonConfiguration+Extension.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/30/26.
//

import UIKit

extension UIButton.Configuration {

    // 콘텐츠 위에 떠 있는 버튼 스타일. iOS 26 이상은 Liquid Glass, 그 아래는 같은 자리에 쓰는 기본 스타일이다.
    // isProminent가 true면 선택·강조된 버튼이다.
    static func adaptiveGlass(isProminent: Bool = false) -> UIButton.Configuration {
        if #available(iOS 26.0, *) {
            return isProminent ? .prominentGlass() : .glass()
        }
        return isProminent ? .filled() : .gray()
    }
}
