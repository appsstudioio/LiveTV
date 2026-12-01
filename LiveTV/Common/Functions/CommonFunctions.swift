//
//  CommonFunctions.swift
//  LiveTV
//
//  Created by 10-N3344 on 10/17/24.
//

import Foundation
import UIKit
import SystemConfiguration
@_exported import Combine
#if canImport(CommonUtils)
@_exported import CommonUtils
#endif
#if canImport(SnapKit)
@_exported import SnapKit
#endif
#if canImport(Then)
@_exported import Then
#endif
#if canImport(Kingfisher)
@_exported import Kingfisher
#endif
#if canImport(ProgressHUD)
@_exported import ProgressHUD
#endif
#if canImport(Network)
@_exported import Network
#endif
#if canImport(SwiftSoup)
@_exported import SwiftSoup
#endif

func DLog(_ message: Any? = "",
          level: DebugLogLevel = .info,
          file: String = #file,
          funcName: String = #function,
          line: Int = #line,
          param: [String: Any] = [:]) {
#if DEBUG
    // Xcode 콘솔에는 print로 바로 출력한다. DebugLog의 os.Logger 출력(isDebugPrint)은 이 프로젝트의 Xcode 콘솔에 나오지 않았다.
    let fileName = (file as NSString).lastPathComponent
    print("[\(level.rawValue.uppercased())] \(String(describing: message ?? "")) (\(fileName):\(line))")
#endif
    // 파일 로그는 개발용이 아닌 실사용 빌드에서도 쌓는다. 오류와 "[영역.기능]" 태그가 붙은 로그만 남겨,
    // 채널 목록 HTML 같은 큰 로그가 파일을 채우지 않게 한다. 설정에서 끌 수 있고, 설정의 로그 보기에서 읽는다(AppLogStore).
    if AppLogStore.isEnabled, level == .error || String(describing: message ?? "").hasPrefix("[") {
        DebugLoggerManager.shared.log(message, level: level, file: file, funcName: funcName, line: line, param: param)
    }
    // 크래시 로그 전송(Crashlytics)은 사용자 동의 흐름 없이 켜지 않으므로 보류한다.
//    if level == .error {
//        let logMessage = message
//        let reasonParam: [String: Any] = param
//        CrashlyticsManager.crashlyticLog(.error,
//                                         message: logMessage as? String,
//                                         param: reasonParam,
//                                         file: file,
//                                         funcName: funcName,
//                                         line: line)
//    }
}

class CommonFunctions {

   static func showAlertGoToSetting() {
       guard let viewVC = UIApplication.shared.topViewController() else { return }
       viewVC.alertConfirmWith(title: "알림",
                               message: "현재 카메라 사용에 대한 접근 권한이 없습니다.\n설정에서 접근을 활성화 할 수 있습니다.",
                               cancleButton: "닫기",
                               okayButton: "설정") { isOkay in
           if isOkay {
               CommonUtils.openSetting()
           }
       }
   }
}

// MARK: - SDK Config & app setting
extension CommonFunctions {

   static func kingfisherConfig() {
#if canImport(Kingfisher)
       /* Kingfisher Image Cache config */
       // Limit memory cache size to 200 MB.(200 * 1024 * 1024)
       ImageCache.default.memoryStorage.config.totalCostLimit = 200 * 1024 * 1024
       // Limit memory cache to hold 10 images at most.
       ImageCache.default.memoryStorage.config.countLimit = 10
       // Limit disk cache size to 2 GB.
       ImageCache.default.diskStorage.config.sizeLimit = 2000 * 1024 * 1024
       // Memory image expires after 1 minutes.
       ImageCache.default.memoryStorage.config.expiration = .seconds(60 * 1)
       // Disk image never expires.
       ImageCache.default.diskStorage.config.expiration = .days(10)
       // Remove only expired.
       ImageCache.default.cleanExpiredCache {
           DLog("cleanExpiredCache")
           ImageCache.default.calculateDiskStorageSize { result in
               switch result {
               case .success(let size):
                   DLog("======= Disk cache size: \(Double(size) / 1024 / 1024) MB")
               case .failure(let error):
                   DLog(error)
               }
           }
       }
#endif
   }

   static func progressHUDConfig() {
       ProgressHUD.animationType = .circleStrokeSpin
       ProgressHUD.colorHUD = UIColor(red: 255/255, green: 255/255, blue: 255/255, alpha: 0.4)
       ProgressHUD.colorBackground = UIColor(red: 40/255, green: 40/255, blue: 40/255, alpha: 0.15)
       ProgressHUD.colorAnimation = UIColor.named(.mainColor)
       ProgressHUD.colorProgress = UIColor.named(.mainColor)
       ProgressHUD.colorStatus = .label
       ProgressHUD.fontStatus = ComponentFont.font(weight: .semibold, size: 16)
   }
}
