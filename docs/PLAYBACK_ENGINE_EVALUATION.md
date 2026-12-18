# Playback engine evaluation

## Decision status

No playback engine is locked yet. The app must support direct AIOStreams links, not assume that the endpoint transcodes media.

## Candidates

### AVPlayer
Strengths:
- Native Apple framework and best platform integration.
- Strong support for HLS and common Apple-compatible containers/codecs.
- Natural integration with AirPlay, Picture in Picture and system media controls.

Risks:
- Does not cover every container/codec combination commonly encountered in personal media libraries.
- External subtitle format support and injection behavior must be validated.
- Direct URLs may require custom HTTP headers; verify the exact request path and redirects.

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
