//
//  VideoPlayerModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 10/24/24.
//

struct VideoPlayerModel {
    var videoUrl: String
    var titleName: String
    // 스트림 서버가 요구하는 요청 헤더(스포츠 채널의 Referer). 비어 있으면 일반 URL로 재생한다.
    var httpHeaders: [String: String] = [:]
    // 라이브 방송이면 true, 끝이 있는 영상(VOD)이면 false. Cast로 보낼 때 스트림 종류를 정한다.
    var isLive: Bool = true
}
