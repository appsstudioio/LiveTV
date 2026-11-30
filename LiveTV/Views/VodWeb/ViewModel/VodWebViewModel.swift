//
//  VodWebViewModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation
import Combine

final class VodWebViewModel: BaseViewModel {

    struct State {
        var mediaDetected = PassthroughSubject<VodMediaModel, Never>()
    }

    // MARK: - variables
    var state = State()
    private(set) var detectedMedia: [VodMediaModel] = []
    // 스크립트가 실행된 프레임의 origin. 플레이어 iframe이 없으면 그 프레임에는 스크립트가 들어가지 않은 것이다.
    private(set) var readyFrameOrigins: [String] = []
    private(set) var requestCount = 0
}

// MARK: - 주소
extension VodWebViewModel {

    // 홈은 저장한 기본 URL 그대로다.
    var homeUrl: URL? {
        return resolveUrl(VodSettings.baseUrl)
    }

    // 주소창에 입력한 값을 주소로 바꾼다. "/경로"는 기본 URL의 호스트에 붙이고, 스킴이 없으면 https를 붙인다.
    func resolveUrl(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty == false else { return nil }
        var urlText = text
        if text.hasPrefix("/") {
            urlText = VodSettings.origin + text
        } else if text.contains("://") == false {
            urlText = "https://" + text
        }
        guard let url = URL(string: urlText),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false else { return nil }
        return url
    }
}

// MARK: - 영상 주소 감지
extension VodWebViewModel {

    // 스크립트가 보낸 메시지를 종류별로 나눠 기록한다.
    func handleScriptMessage(kind: String, url: String, frameUrl: String, isTopFrame: Bool) {
        let frameOrigin = LogMask.origin(frameUrl)
        switch kind {
        case "frame-ready":
            if readyFrameOrigins.contains(frameOrigin) == false {
                readyFrameOrigins.append(frameOrigin)
            }
            DLog("[VOD.SCRIPT] frame-ready top=\(isTopFrame) frame=\(LogMask.url(frameUrl))")
        case "media-info":
            DLog("[VOD.PIP] video-info \(url) frame=\(frameOrigin)")
        case "pip-mode":
            DLog("[VOD.PIP] mode=\(url) frame=\(frameOrigin)")
        case "hook-error":
            DLog("[VOD.SCRIPT] hook-error target=\(url) frame=\(frameOrigin)", level: .error)
        case _ where kind.hasPrefix("req-"):
            requestCount += 1
            DLog("[VOD.NET] \(kind) url=\(LogMask.url(url)) frame=\(frameOrigin)", level: .debug)
        default:
            addDetectedMedia(VodMediaModel(kind: kind, url: url, frameUrl: frameUrl, isTopFrame: isTopFrame))
        }
    }

    private func addDetectedMedia(_ media: VodMediaModel) {
        // 같은 주소가 반복해서 오면 한 번만 남긴다.
        guard detectedMedia.contains(where: { $0.url == media.url && $0.kind == media.kind }) == false else { return }
        detectedMedia.append(media)
        DLog("[VOD.MEDIA] detected kind=\(media.kind) url=\(media.maskedUrl) frame=\(media.frameOrigin) top=\(media.isTopFrame)")
        state.mediaDetected.send(media)
    }

    // 새 페이지로 이동할 때 이전 페이지의 감지 기록을 비운다.
    func clearDetectedMedia() {
        detectedMedia.removeAll()
        readyFrameOrigins.removeAll()
        requestCount = 0
    }
}
