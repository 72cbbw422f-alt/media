# Playback engine evaluation

## Decision status

No playback engine is locked yet. The app must support direct AIOStreams links, not assume that the endpoint transcodes media.

## Current technical findings (18 December 2026)

- Apple's AVFoundation documentation describes AVPlayer as supporting local/remote file assets and HLS. It does not promise broad container coverage: https://developer.apple.com/documentation/avfoundation/avplayer/
- Apple staff explicitly stated that `AVURLAssetHTTPHeaderFieldsKey` is not a supported API. Do not ship an AVPlayer implementation that depends on it: https://developer.apple.com/forums/thread/671139
- VideoLAN's official VLCKit project targets iOS and tvOS and documents broader format/subtitle use cases. Its published license is LGPL-2.1-or-later: https://github.com/videolan/vlckit
- VLCKit exposes per-media options, but VideoLAN warns that option availability and behavior vary by version/build and that some options must be configured at instance level: https://videolan.videolan.me/VLCKit/interface_v_l_c_media.html

### Consequence

VLCKit is now the leading candidate for the first real playback proof of concept because this app depends on direct streams, varied containers/subtitles and source-specific request requirements. This is **not yet a final engine decision**. In particular, custom AIOStreams headers, redirects, cookies and header propagation to every media segment must be demonstrated on the exact selected VLCKit binary. Do not assume that generic VLC media options automatically satisfy this requirement.

A hybrid AVPlayer/VLCKit design remains possible, but adds routing and duplicated playback-state/track behavior. It should only be introduced if the test matrix proves a real benefit.

## Candidates

### AVPlayer
Strengths:
- Native Apple framework and best platform integration.
- Strong support for HLS and common Apple-compatible containers/codecs.
- Natural integration with AirPlay, Picture in Picture and system media controls.

Risks:
- Does not cover every container/codec combination commonly encountered in personal media libraries.
- External subtitle format support and injection behavior must be validated.
- Apple's developer forum states that `AVURLAssetHTTPHeaderFieldsKey` is unsupported. Do not rely on this undocumented option for AIOStreams-required headers; prove a supported header strategy before using AVPlayer for those sources.

### VideoLAN VLCKit
Strengths:
- Official VideoLAN bindings target iOS and tvOS.
- Handles formats outside AVFoundation's native coverage, including common MKV and advanced subtitle cases.
- Supports custom playback and track selection.

Risks:
- Larger binary and more integration complexity.
- Separate MobileVLCKit / TVVLCKit platform integration must be validated with current package distribution.
- LGPL obligations, notices and relinking/source-distribution requirements must be reviewed before App Store release.

## Required proof-of-concept matrix

Test the same representative stream set with both engines:

| Test | Required observation |
|---|---|
| MP4 / H.264 / AAC | Start, seek, resume, track selection |
| HLS | Startup latency, seeking and interruptions |
| MKV / H.264 / AAC | Container support and seeking |
| MKV / HEVC / E-AC-3 | Hardware decode, audio output and stability |
| HDR10 / HLG | Correct dynamic range and tone mapping |
| SRT / WebVTT | External subtitle activation and sync |
| ASS / SSA | Styling and positioning |
| Required HTTP headers | Authorization and redirects |
| tvOS remote | Focus, pause, seek and track menus |

## Architecture rule

Keep playback behind a small `PlaybackEngine` protocol. The app's catalog, source picker, playback progress and subtitle provider must not depend directly on AVPlayer or VLCKit types.

Select the engine only after tests against the user's actual AIOStreams endpoint and representative media. A hybrid strategy is acceptable if native playback handles compatible sources and VLCKit is used for formats AVPlayer cannot play.


## First implementation spike (not yet run)

1. Pin one official VideoLAN VLCKit release/package and verify that it supplies compatible iOS and tvOS binary slices for the project's deployment targets.
2. Build the smallest iOS and tvOS proof-of-concept screens with one VLC player each; do not integrate the library into the production target until both compile.
3. Play a controlled HTTPS test stream that requires a custom header. Confirm the header reaches the initial request, redirects and every HLS/DASH child request where applicable. Use a disposable test token and never log header values.
4. Test external SRT and ASS files, audio/subtitle track selection, seeking, pause/resume, background interruption and tvOS remote focus.
5. Record exact package version, binary size, device/OS versions and results. Then decide whether VLCKit alone is sufficient or whether AVPlayer adds a measurable benefit.

No package dependency is added to `project.yml` until this spike is completed. This avoids committing an unverified binary dependency to both targets.
