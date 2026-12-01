//
//  CastRelaySettings.swift
//  LiveTV
//
//  Created by 10-N3344 on 12/1/26.
//

import Foundation

// Cast 중계 서버(CastRelayServer) 설정. 설정 화면에서 바꾸고, 다음 Cast부터 적용된다.
enum CastRelaySettings {

    // 고를 수 있는 미리 받기 조각 수. 0은 미리 받지 않는다.
    static let prefetchOptions = [0, 2, 4, 6, 8]

    private static let prefetchKey = "castRelay.prefetchCount"
    private static let keepAliveKey = "castRelay.keepAlive"

    // 요청된 조각 뒤로 미리 받아 둘 조각 수. 많을수록 끊김이 줄지만 폰의 데이터와 메모리를 더 쓴다.
    static var prefetchCount: Int {
        get { return UserDefaults.standard.object(forKey: prefetchKey) as? Int ?? 4 }
        set { UserDefaults.standard.set(newValue, forKey: prefetchKey) }
    }

    // 중계 중 무음 오디오를 재생해 화면을 끄거나 다른 앱을 써도 앱이 멈추지 않게 한다.
    static var keepsAliveInBackground: Bool {
        get { return UserDefaults.standard.object(forKey: keepAliveKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: keepAliveKey) }
    }
}
