# WATCHLIST PLAYER — Technical architecture

## System boundary
The app connects to one Jellyfin-compatible server URL. AIOStreams and AIOMetadata are already composed behind that endpoint. Do not recreate addon configuration or require separate logins.

```text
WATCHLIST PLAYER
  ├─ Authentication/session
  ├─ Catalog and metadata client
  ├─ Version/stream resolver
  ├─ Playback coordinator
  ├─ Subtitle search and track coordinator
  └─ STUDIO presentation layer
          |
          v
Jellyfin-compatible API
  ├─ Standard Jellyfin API
  └─ Optional AIOStreams extensions
          |
          v
Configured metadata and stream providers
```

## API strategy
Use standard Jellyfin endpoints and response models as the baseline. Detect server capabilities and optional extensions rather than assuming every field exists.

AIOStreams documents additional Jellyfin fields/endpoints. Server capability information can be exposed through `/System/Info/Public`; source/version data can be included in media-source responses; multi-file releases may require AIOStreams-specific file selection; subtitle enrichment can be requested separately so slow subtitle providers do not delay initial playback.

Implementation must use current API documentation and sanitized responses from the actual target server. Treat extension fields as optional and fall back gracefully to standard Jellyfin behavior.

## Suggested app layers
**Presentation:** SwiftUI screens, navigation, focus handling and STUDIO design system. Keep iOS/iPadOS and tvOS navigation platform-specific while reusing domain components.

**Domain:** ServerConnection, UserSession, LibrarySection, MediaItem, Series/Season/Episode, MediaSource/Version, PlaybackSession, AudioTrack, SubtitleTrack, SubtitleSearchResult and PlaybackProgress.

**Data:** JellyfinAPIClient, AuthenticationRepository, CatalogRepository, PlaybackRepository, SubtitleProviderRepository, secure Keychain credential store and image cache.

**Playback:** protocol-based PlaybackEngine. Evaluate AVPlayer against official VideoLAN VLCKit (MobileVLCKit for iOS and TVVLCKit for tvOS) in a focused proof of concept. VLCKit offers broader container and subtitle coverage than AVFoundation, but its binary size, integration and LGPL obligations must be reviewed. Do not select an engine until both are tested against the actual streams. See [Playback engine evaluation](PLAYBACK_ENGINE_EVALUATION.md).

Playback must validate direct stream URLs, redirects and request headers; source selection; track discovery; external subtitle injection; progress reporting; seeking; interruption recovery and next-episode transitions.

Jellyfin playback lifecycle reporting is implemented as client primitives:
- `POST /Sessions/Playing` when playback starts.
- `POST /Sessions/Playing/Progress` for periodic and state-change progress updates.
- `POST /Sessions/Playing/Stopped` when playback ends or fails.

Progress positions are converted from seconds to Jellyfin 100-nanosecond ticks. Reporting failures must not interrupt media playback. The playback coordinator is responsible for sending updates on a cadence (every 15 seconds) and on pause, resume, seek and track changes. Audio- and subtitle-track selection now pass through the coordinator with the same session-identity checks as seeking; a late result from a replaced player cannot update the new session. The selected stream indexes are included in the subsequent Jellyfin progress report. These APIs are ready to be called by an engine, but no concrete player currently drives them. Do not assume the server transcodes: AIOStreams documentation says streams are delivered directly, so the client must decode the returned format.

The current source-resolution layer is engine-neutral. It binds the chosen Jellyfin `MediaSourceId` and `PlaySessionId` to a validated HTTP(S) URL, carries `RequiredHttpHeaders` without logging them, and prefers the server-provided `TranscodingUrl` only when direct play is unavailable. It preserves the AIOStreams formatter text as a separate presentation concern. This resolver prepares a source for an engine; it does not itself start playback. An iOS XCTest target covers the canonical origin boundary and source resolver validation: default-port normalization, host and port changes, HTTPS downgrade, case-insensitive host matching, unsupported schemes, invalid ports, whitespace trimming, required-header origin scoping, transport-managed header rejection, line-break rejection, duplicate case-insensitive header names, invalid server URLs and missing stream addresses. DirectPlay-versus-TranscodingUrl source selection is also covered. The macOS GitHub Actions workflow generates the Xcode project with XcodeGen and runs the iOS XCTest scheme on an iPhone simulator. The first successful hosted run executed 17 tests with zero failures; three additional resolver edge-case tests have since been added and await the next CI result. The tvOS target still needs its own build/test validation. Server and resolved stream URLs reject explicit ports outside 1–65,535, and surrounding whitespace is trimmed from the returned source address before URL parsing. Required headers are bound to the canonical origin (scheme, hostname and effective port); default HTTP/HTTPS ports normalize consistently. A request to a different origin—including a redirect that changes host, port or HTTPS to HTTP—must not inherit those headers. Engines must apply this policy to every initial, redirected and HLS/DASH child-resource request; this conservative rule may reject some cross-origin CDN flows until an explicit, trusted origin allowlist is designed.

## Authentication and security
Use the Jellyfin authentication protocol and client identification headers as required. Store credentials/tokens in Keychain, never UserDefaults or source control. Redact authorization headers from logs, analytics and crash reports. Prefer HTTPS and warn clearly for insecure HTTP. Handle re-authentication according to server responses. Never send server credentials to subtitle providers.

## Subtitle architecture
Keep server-provided tracks separate from online search.

Server tracks: read Jellyfin subtitle stream metadata. AIOStreams metadata may include language, label, forced and hearing-impaired flags; all are optional.

Online search: define a provider interface such as:
- searchMovie(title, year, language, optionalHash)
- searchEpisode(series, season, episode, language, optionalHash)
- downloadSubtitle(result)

OpenSubtitles is a candidate subject to API registration, terms and rate limits. Keep the provider replaceable.

Rank matches using available evidence: exact media hash; exact title/episode and year; release-name match; language and format compatibility. Show match confidence and source details; never silently select a weak match. Support SRT and WebVTT first, then evaluate ASS/SSA conversion. PGS/VobSub image subtitles need separate handling.

Use temporary/cache storage with bounded retention. Avoid persistent storage of provider credentials or unnecessary media data.

## Platform strategy
iOS/iPadOS: SwiftUI shell and native playback integration, validated on physical devices.
tvOS: dedicated SwiftUI layout, focus engine and remote interaction. Test codec and subtitle behavior separately; do not assume parity with iOS.

## Testing and observability
Use redacted structured logs with request IDs and endpoint timing. Add unit tests for decoding, capability detection, URL normalization and subtitle matching; mock-server tests for auth/catalog; integration tests against a real Jellyfin-compatible AIOStreams endpoint; playback matrix for container, video/audio codec, HDR, subtitle format and network; UI tests for sign-in, navigation, focus and subtitle selection. Never commit secrets or personal server URLs.

## Risks to retire early
1. Direct stream compatibility across Apple devices.
2. AIOStreams version/source selection requirements.
3. Required headers and redirects versus engine support.
4. Subtitle search quality, especially hash-dependent matching.
5. External subtitle injection during playback.
6. tvOS codec, focus and subtitle limitations.

Resolve these with small spikes and real-server tests before broad UI implementation.


### Playback position reporting safeguards

Jellyfin playback progress and stop endpoints expect positions in 100-nanosecond ticks. AppState now converts finite positive seconds through a shared bounded conversion helper. Negative, NaN and infinite positions become zero, and extremely large finite values are clamped before conversion so malformed engine snapshots cannot trap an integer conversion. This is defensive boundary validation; the playback engine must still provide monotonic, meaningful positions and the coordinator must avoid reporting stale snapshots after a source switch.


### Engine-neutral playback coordinator

A new `PlaybackCoordinator` owns one active playback session without importing a concrete media framework. It prepares the selected `ResolvedPlaybackSource`, starts the engine, reports the start to Jellyfin, and sends periodic progress snapshots every 15 seconds. Pause/resume and seek trigger prompt progress reports; stop sends a final progress report followed by the stopped event. Ended and failed engine states are observed by the reporting loop and close the Jellyfin session.

The coordinator binds every report to the item and media source captured for that session, cancels the previous reporting task when a session ends, and checks a session UUID after suspension points to prevent stale prepare/report completions from clearing a newer session. The play method is derived from the source's DirectPlay/DirectStream/Transcode capabilities, and the engine's actual seeking capability is passed to the start report.

This is an isolated lifecycle component, not yet wired to a concrete player or UI. Its callbacks must be connected to the existing AppState/JellyfinClient reporting methods when the engine integration begins. It has not been compiled or runtime-tested in Xcode; lifecycle races and background behavior still require device testing.


#### AppState integration and immutable Jellyfin session identity

AppState now exposes coordinator-backed `startPlayback(for:source:using:)` and `stopPlayback(failed:)` entry points. The platform layer supplies a concrete engine; AppState resolves the exact source and wires coordinator callbacks to Jellyfin reporting.

The Jellyfin `PlaySessionId` is captured from the resolved source at session start and passed explicitly with every start/progress/stop report. Reporting no longer reads the mutable global play-session ID after an asynchronous suspension, preventing a source-selection change from attaching an old session's progress to a newer playback session. Teardown invalidates the active coordinator UUID before awaiting network/engine shutdown so a late prepare completion cannot revive a stopped session.

Progress reports are serialized per session so pause/resume/seek and periodic snapshots cannot overtake one another. Teardown waits for an in-flight progress request before sending the final progress and stopped events. Concurrent stop requests share one teardown task, and superseded start requests are discarded. Engine startup now requires a ready/playing snapshot after prepare; failed or invalid startup states trigger engine cleanup before the failed stop report. Progress-report failures remain non-fatal to playback but are surfaced as a recoverable sync warning in AppState; no automatic retry is attempted because duplicate lifecycle POSTs must not be assumed idempotent. Playback lifecycle POST requests use a bounded 15-second request timeout so an unreachable server cannot hold stop/teardown for the general API timeout; failed reports remain visible as warnings and are not blindly replayed. Playback-report errors now distinguish common connectivity failures from HTTP 401 authentication rejection. A 401 warning advises reconnecting after playback rather than silently discarding credentials or restarting a media session. Network recovery does not yet replay missed reports: reconnect and resume semantics require a concrete engine and server-side validation.

This wiring is still engine-injected and is not connected to a concrete UI player. It remains uncompiled and untested in Xcode; overlapping start/stop calls, app backgrounding, and actual Jellyfin server behavior require device verification.

### Foreground reconciliation

The SwiftUI root observes the scene phase and notifies the playback coordinator when the app becomes active. On return, the coordinator reads a fresh engine snapshot and reports progress only for ready, playing or paused states. Idle, preparing, ended and failed snapshots are not sent as progress, avoiding a stale position being attached to a live Jellyfin session.

Background transitions intentionally do not pause or stop playback. Background audio entitlement, audio-session configuration, interruptions and actual continued playback belong to the concrete platform engine and must be validated on physical iOS/tvOS hardware. Foreground reconciliation is defensive state synchronization, not proof that background playback or automatic reconnection works.
