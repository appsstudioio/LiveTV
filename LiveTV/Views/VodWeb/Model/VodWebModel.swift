//
//  VodWebModel.swift
//  LiveTV
//
//  Created by 10-N3344 on 11/27/26.
//

import Foundation

// 웹 플레이어에서 감지한 영상 관련 주소
struct VodMediaModel {
    var kind: String // 감지한 경로 (xhr, fetch, *-manifest, video-src, hls-loadSource, currentSrc, blob, *-api 등)
    var url: String
    var frameUrl: String // 요청을 낸 프레임의 주소. 영상 서버가 보는 Referer를 짐작하는 데 쓴다.
    var isTopFrame: Bool

    // 토큰이 로그에 남지 않도록 쿼리 값은 길이만 보여 준다.
    var maskedUrl: String {
        return LogMask.url(url)
    }

    var frameOrigin: String {
        return LogMask.origin(frameUrl)
    }
}

// 웹뷰의 모든 프레임(플레이어 iframe 포함)에 넣는 영상 주소 감지 스크립트.
// 개발용 빌드(DEVELOP)에서만 쓴다.
// 보내는 kind: frame-ready(스크립트가 프레임에서 실행됨), hook-error, req-xhr/req-fetch(요청 일부), 그 외는 영상 주소 후보.
enum VodWebScript {
    static let handlerName = "vodMediaHandler"
    static let videoHandlerName = "vodVideoHandler"

    // 영상이 들어 있는 프레임(플레이어 iframe)을 앱이 알 수 있게 알려 주는 작은 스크립트. PiP 버튼이 이 프레임에서 실행한다.
    // 감지 스크립트와 달리 모든 빌드에서 쓴다.
    static let trackVideoFrame = #"""
    (function () {
        if (window.__vodVideoTrack) { return; }
        window.__vodVideoTrack = true;
        function post(body) {
            try { window.webkit.messageHandlers.vodVideoHandler.postMessage(body); } catch (e) {}
        }
        function notify(event) {
            var target = event.target;
            if (target && target.tagName === 'VIDEO') {
                post({ kind: 'video', frame: location.href });
            }
        }
        document.addEventListener('loadedmetadata', notify, true);
        document.addEventListener('playing', notify, true);
        // 사이트가 Cast용으로 만드는 재생 목록 주소(?cast=...)를 찾아 알려 준다. 영상·source 요소의 src에 들어간다.
        function checkCast(value) {
            try {
                var text = String(value || '');
                if (/[?&]cast=/.test(text)) {
                    post({ kind: 'cast', url: new URL(text, location.href).href, frame: location.href });
                }
            } catch (e) {}
        }
        function hookCastSrc(proto) {
            var descriptor = Object.getOwnPropertyDescriptor(proto, 'src');
            if (!descriptor || !descriptor.set) { return; }
            Object.defineProperty(proto, 'src', {
                get: descriptor.get,
                set: function (value) { checkCast(value); descriptor.set.call(this, value); },
                configurable: true,
                enumerable: descriptor.enumerable
            });
        }
        try {
            hookCastSrc(HTMLMediaElement.prototype);
            if (window.HTMLSourceElement) { hookCastSrc(HTMLSourceElement.prototype); }
            var originalSetAttribute = Element.prototype.setAttribute;
            Element.prototype.setAttribute = function (name, value) {
                if (String(name).toLowerCase() === 'src') { checkCast(value); }
                return originalSetAttribute.apply(this, arguments);
            };
        } catch (e) {}

        // 사이트 플레이어는 MediaSource(iPad, iOS 17.1 이상의 ManagedMediaSource)로 재생한다.
        // 둘 다 없는 기기(iOS 17.0 이하 iPhone)에서는 재생할 수 없으므로 알려 준다.
        if (window === window.top) {
            post({ kind: 'capability', mse: !!window.MediaSource, mms: !!window.ManagedMediaSource, frame: location.href });
        }
    })();
    """#

    // 영상 프레임에서 실행해 PiP를 켜거나 끈다. 결과(enter, exit, no-video, unsupported)를 돌려준다.
    static let togglePictureInPicture = """
    (function () {
        var video = document.querySelector('video');
        if (!video) { return 'no-video'; }
        if (typeof video.webkitSetPresentationMode !== 'function') { return 'unsupported'; }
        if (video.webkitPresentationMode === 'picture-in-picture') {
            video.webkitSetPresentationMode('inline');
            return 'exit';
        }
        video.webkitSetPresentationMode('picture-in-picture');
        return 'enter';
    })();
    """

    static let detectMedia = #"""
    (function () {
        if (window.__vodMediaHook) { return; }
        window.__vodMediaHook = true;
        var seen = {};
        var requestCount = 0;
        var REQUEST_LIMIT = 80;

        function send(kind, url) {
            try {
                window.webkit.messageHandlers.vodMediaHandler.postMessage({
                    kind: kind,
                    url: url ? String(url) : '',
                    frame: location.href,
                    top: window === window.top
                });
            } catch (e) {}
        }

        function absolute(raw) {
            try { return new URL(String(raw), location.href).href; } catch (e) { return String(raw); }
        }

        function report(kind, raw) {
            if (!raw) { return; }
            var url = absolute(raw);
            var key = kind + '|' + url;
            if (seen[key]) { return; }
            seen[key] = true;
            send(kind, url);
        }

        function isMedia(url) {
            return /\.(m3u8|mpd|mp4|webm)(\?|#|$)/i.test(url);
        }

        function isApi(url) {
            return /create_session|get_episode|\/(source|session|player)[^?#]*\.php/i.test(url);
        }

        // 확장자로 알 수 있는 영상 주소와 플레이어 API 주소만 골라 낸다.
        function check(kind, raw) {
            if (!raw) { return; }
            var text = String(raw);
            if (text.indexOf('blob:') === 0) {
                report('blob', text);
            } else if (isMedia(text)) {
                report(kind, text);
            } else if (isApi(text)) {
                report(kind + '-api', text);
            }
        }

        // 프레임마다 앞의 일부 요청을 그대로 알려 준다. 확장자로 안 보이는 주소를 찾는 데 쓴다.
        function trace(kind, raw) {
            if (!raw || requestCount >= REQUEST_LIMIT) { return; }
            requestCount++;
            send('req-' + kind, absolute(raw));
        }

        // 주소가 .html 같은 이름이어도 내용이 #EXTM3U로 시작하면 HLS 재생 목록이다.
        function sniffManifest(kind, url, head) {
            if (typeof head === 'string' && head.replace(/^\s+/, '').indexOf('#EXTM3U') === 0) {
                report(kind + '-manifest', url);
            }
        }

        var xhrOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function (method, url) {
            try {
                check('xhr', url);
                trace('xhr', url);
                this.addEventListener('load', function () {
                    try {
                        if (this.responseType === '' || this.responseType === 'text') {
                            sniffManifest('xhr', absolute(url), this.responseText.slice(0, 16));
                        }
                    } catch (e) {}
                });
            } catch (e) {}
            return xhrOpen.apply(this, arguments);
        };

        if (window.fetch) {
            var originalFetch = window.fetch;
            window.fetch = function (input) {
                var target = null;
                try {
                    target = (typeof input === 'string') ? input : (input && input.url);
                    check('fetch', target);
                    trace('fetch', target);
                } catch (e) {}
                var promise = originalFetch.apply(this, arguments);
                try {
                    promise.then(function (response) {
                        try {
                            if (!response || !response.body || !target) { return; }
                            var type = (response.headers.get('content-type') || '').toLowerCase();
                            if (/^(video|audio|image)\//.test(type)) { return; }
                            var reader = response.clone().body.getReader();
                            reader.read().then(function (result) {
                                try {
                                    if (result && result.value) {
                                        sniffManifest('fetch', absolute(target), new TextDecoder().decode(result.value.slice(0, 16)));
                                    }
                                    reader.cancel();
                                } catch (e) {}
                            }).catch(function () {});
                        } catch (e) {}
                    }).catch(function () {});
                } catch (e) {}
                return promise;
            };
        }

        // video/source 요소에 넣는 주소는 확장자와 관계없이 모두 알려 준다.
        function hookSrc(proto, kind) {
            var descriptor = Object.getOwnPropertyDescriptor(proto, 'src');
            if (!descriptor || !descriptor.set) { return; }
            Object.defineProperty(proto, 'src', {
                get: descriptor.get,
                set: function (value) {
                    try { report(kind, value); } catch (e) {}
                    descriptor.set.call(this, value);
                },
                configurable: true,
                enumerable: descriptor.enumerable
            });
        }
        try {
            hookSrc(HTMLMediaElement.prototype, 'video-src');
            if (window.HTMLSourceElement) { hookSrc(HTMLSourceElement.prototype, 'source-src'); }
        } catch (e) { send('hook-error', 'src'); }

        try {
            var setAttribute = Element.prototype.setAttribute;
            Element.prototype.setAttribute = function (name, value) {
                try {
                    if (String(name).toLowerCase() === 'src' &&
                        (this instanceof HTMLMediaElement || (window.HTMLSourceElement && this instanceof HTMLSourceElement))) {
                        report('attr-src', value);
                    }
                } catch (e) {}
                return setAttribute.apply(this, arguments);
            };
        } catch (e) { send('hook-error', 'setAttribute'); }

        // hls.js가 window.Hls로 올라오면 loadSource 호출을 가로챈다.
        function patchHls(hls) {
            try {
                if (hls && hls.prototype && hls.prototype.loadSource && !hls.prototype.__vodPatched) {
                    var original = hls.prototype.loadSource;
                    hls.prototype.loadSource = function (source) {
                        try { report('hls-loadSource', source); } catch (e) {}
                        return original.apply(this, arguments);
                    };
                    hls.prototype.__vodPatched = true;
                }
            } catch (e) {}
        }
        try {
            var hlsValue = window.Hls;
            Object.defineProperty(window, 'Hls', {
                configurable: true,
                enumerable: true,
                get: function () { return hlsValue; },
                set: function (value) { hlsValue = value; patchHls(value); }
            });
            patchHls(hlsValue);
        } catch (e) { send('hook-error', 'Hls'); }

        function checkMediaElement(event) {
            var target = event.target;
            if (target && target.currentSrc) { report('currentSrc', target.currentSrc); }
        }
        document.addEventListener('loadstart', checkMediaElement, true);
        document.addEventListener('play', checkMediaElement, true);

        // PiP 가능 여부를 가리는 정보. 영상이 준비되면 프레임마다 한 번씩 알려 준다.
        var infoSent = {};
        function reportMediaInfo(event) {
            try {
                var video = event.target;
                if (!video || video.tagName !== 'VIDEO') { return; }
                var source = String(video.currentSrc || video.src || '');
                var info = {
                    pipEnabled: !!document.pictureInPictureEnabled,
                    disablePiP: !!video.disablePictureInPicture,
                    webkitPiP: (typeof video.webkitSupportsPresentationMode === 'function') ? video.webkitSupportsPresentationMode('picture-in-picture') : null,
                    mode: video.webkitPresentationMode || null,
                    mse: !!window.MediaSource,
                    managedMse: !!window.ManagedMediaSource,
                    blob: source.indexOf('blob:') === 0,
                    nativeHls: !!video.canPlayType('application/vnd.apple.mpegurl'),
                    size: video.videoWidth + 'x' + video.videoHeight
                };
                var key = JSON.stringify(info);
                if (infoSent[key]) { return; }
                infoSent[key] = true;
                send('media-info', key);
            } catch (e) {}
        }
        document.addEventListener('loadedmetadata', reportMediaInfo, true);
        document.addEventListener('playing', reportMediaInfo, true);
        document.addEventListener('webkitpresentationmodechanged', function (event) {
            send('pip-mode', String(event.target && event.target.webkitPresentationMode));
        }, true);
        document.addEventListener('enterpictureinpicture', function () { send('pip-mode', 'enter'); }, true);
        document.addEventListener('leavepictureinpicture', function () { send('pip-mode', 'leave'); }, true);

        // 이 프레임에서 스크립트가 실행되었음을 알린다.
        send('frame-ready', location.href);
    })();
    """#
}
