# Playback engine evaluation

## Decision status

No playback engine is locked yet. The app must support direct AIOStreams links, not assume that the endpoint transcodes media.

## Current technical findings (18 December 2026)

- VideoLAN's upstream repository now contains an official Swift Package manifest for a unified `VLCKit` binary target. The manifest declares iOS 15 and tvOS 15 minimums, so it is compatible with this project's iOS/tvOS 17 deployment targets at the platform-declaration level: https://github.com/videolan/vlckit/blob/master/Package.swift
- The upstream manifest currently points to a VideoLAN-hosted binary archive dated 17 December 2026 and includes a SHA-256 checksum. The latest upstream commit labels this distribution `4.0.0-b1`: https://github.com/videolan/vlckit/commit/56354b86dcb3a2d0900f9d70fb9a5f725211260d
- This removes the earlier need to depend on third-party Swift Package wrappers for basic SPM integration. It does **not** prove that the package resolves in XcodeGen, that the binary contains every simulator/device slice we need, or that playback behavior is correct. The package is a beta and must be treated as a proof-of-concept dependency until compiled and tested on a Mac.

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


### SwiftVLC (evaluated 18 December 2026)

SwiftVLC is a newer Swift 6 wrapper around libVLC 4.0, with a SwiftUI `VideoView`, observable player state, typed errors, async events and a dedicated tvOS showcase: https://github.com/harflabs/SwiftVLC

It is **not currently compatible with this project without a deployment/toolchain upgrade**:

- Its current 1.1.0 package manifest requires Swift tools 6.3 and declares iOS 18 / tvOS 18 minimums.
- Its README specifies Xcode 26.4 or newer.
- This app currently targets iOS 17 / tvOS 17 and Swift 5.9 (`project.yml`).
- The published binary archive is approximately 380 MB compressed and about 1 GB expanded, according to the project README.

The Swift API is attractive, especially the SwiftUI rendering surface and modern concurrency model. However, changing the app's minimum OS versions and Swift toolchain solely to adopt this dependency would be a product compatibility decision, not a harmless implementation detail. Do not raise deployment targets or migrate the project to Swift 6.3 without explicit approval and a successful build check.

**Current conclusion:** keep official VideoLAN VLCKit 4.0.0-b1 as the practical first POC candidate because its package manifest declares iOS 15 / tvOS 15 and Swift tools 5.9. Keep SwiftVLC on the watch list as a technically interesting alternative if the app later adopts iOS 18 / tvOS 18 and Swift 6.3. Neither engine is approved for production until the same stream/header/subtitle test matrix passes on both Apple platforms.


### Critical gate: arbitrary AIOStreams HTTP headers (18 December 2026)

The source resolver already preserves `RequiredHttpHeaders` as a dictionary. That is necessary, but it does not mean the selected playback engine can apply them.

The resolved source now also carries a canonical `PlaybackHTTPOrigin` (lowercased scheme/host and normalized default port) for those headers. The raw header dictionary is private inside `ResolvedPlaybackSource`; the engine can obtain headers only through `headers(for:)`, which returns an empty dictionary for a different origin. The engine must call this method for each request and attach only the returned headers. A redirect to a different origin must not inherit the headers automatically; any cross-origin forwarding needs an explicit, separately verified policy. `permitsRequiredHeaders(for:)` exposes the same decision without exposing secret values, so redirect-policy tests can assert allow/deny behavior without copying credentials into test output. This is a security boundary in the source model, not proof that the eventual engine enforces it correctly.

The official VLCKit API exposes per-media options (`addOption:` / `addOptions:`) and a cookie jar (`storeCookie:forHost:path:`). Its documentation explicitly says option availability and semantics vary by VLC version/build. The public API documentation and current source inspected so far do **not** establish a supported, general-purpose API for attaching an arbitrary dictionary of HTTP request headers to every request made by a media input.

Useful official references:
- VLCMedia per-media options and cookie APIs: https://videolan.videolan.me/VLCKit/interface_v_l_c_media.html
- LibVLC media options caveat: https://videolan.videolan.me/vlc/master/group__libvlc__media.html
- Current VLCKit 4.0 media header: https://github.com/videolan/vlckit/blob/56354b86dcb3a2d0900f9d70fb9a5f725211260d/Headers/Public/Media/VLCMedia.h

Do not treat examples using `:http-header` from unofficial wrappers or forum posts as proof of a supported upstream API. This is now a **release-blocking proof-of-concept gate** for any AIOStreams source that supplies `RequiredHttpHeaders`.


#### New finding: libVLC 4 has an origin-scoped Bearer-token API

Inspection of the exact VLCKit 4.0.0-b1 headers found a useful API that was not captured in the earlier assessment:

- `VLCLibrary.addHTTPAuthToken(forOrigin:realm:scopes:)` is declared in the public `VLCLibrary.h` header.
- It registers a Bearer token for one HTTPS origin for the lifetime of that library instance.
- A nil realm and nil scopes match broadly for that origin; the token is not a generic arbitrary-header dictionary.
- The API documentation says Basic credentials take precedence if both are present.
- The underlying libVLC 4 API is `libvlc_add_http_auth_token`, introduced in LibVLC 4.0.0.

Official references:
- Exact VLCKit 4.0.0-b1 public header: https://github.com/videolan/vlckit/blob/56354b86dcb3a2d0900f9d70fb9a5f725211260d/Headers/Public/VLCLibrary.h
- LibVLC core API: https://videolan.videolan.me/vlc/master/group__libvlc__core.html

This is promising for sources whose required authentication is specifically an `Authorization: Bearer <token>` header and whose requests remain within the registered origin. It does **not** solve arbitrary AIOStreams headers such as Referer, Origin, custom CDN keys, vendor-specific headers, or per-path header policies. It also creates a lifecycle/security question: tokens are held at library-instance scope, so source switching and multiple server origins must not leak credentials across playback sessions.

Before using it, test redirect behavior across same-origin and cross-origin destinations and prove that the correct token is attached only to the intended origin. Never place tokens in VLC option strings or diagnostic logs.

#### Custom media callbacks are not yet a proven HLS/DASH solution

LibVLC 4 also exposes `libvlc_media_new_callbacks` with open/read/seek/close callbacks. The callback contract is asynchronous and its open callback must be reentrant when a media object is shared by multiple players. This may allow a custom transport for a single media resource, but it does not by itself prove that HLS/DASH demuxers will route every child playlist, segment, key and subtitle request through the same callback transport.

Treat callbacks as a separate research path, not as a substitute for end-to-end child-request testing. Official API: https://videolan.videolan.me/vlc/master/group__libvlc__media.html

**Updated conclusion:** libVLC 4 has a first-class Bearer-token mechanism, which improves the outlook for common token-authenticated sources. General arbitrary-header propagation remains unproven and remains a release-blocking gate.

#### Required header test

Use a disposable test endpoint and non-production credentials. Verify, with server-side request logs, that every required header reaches:
1. The initial media request.
2. Every redirect destination where policy permits forwarding.
3. HLS master and child playlists.
4. HLS media segments, encryption keys where applicable, and subtitle resources.
5. DASH manifests and segment requests.

Test header names case-insensitively, duplicate/invalid header rejection, redirect origin changes, cookie scope, and ensure secret values never appear in app logs, crash reports, analytics or UI diagnostics. Also assert that the original HTTPS origin accepts headers, the same origin with an explicit default port is treated equivalently, a different port is rejected, a hostname change is rejected, and an HTTPS-to-HTTP downgrade is rejected. A missing required header must produce a clear playback error; silently retrying without it is forbidden.

#### Fallback architecture if libVLC cannot satisfy the gate

Investigate a loopback HTTP relay only as a separate prototype. It would need to fetch with URLSession using the source's required headers and correctly preserve or rewrite relative HLS/DASH resource references, redirects, byte ranges, MIME types, cache semantics and cancellation. It must not expose the upstream token in a local URL or log it. This is not a trivial header shim and must be tested against real AIOStreams output before adoption.

Do not implement an ad-hoc playlist text replacement or assume a single header on the manifest automatically reaches child resources. If neither libVLC nor a verified relay can preserve the required request semantics, that source must be marked unsupported rather than played unreliably.

#### Engine decision consequence

VLCKit remains the first candidate for format and subtitle coverage, but its candidacy is conditional on this header gate. The engine is not approved merely because the package resolves or a public MP4 plays.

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

1. Pin the official VideoLAN SPM distribution (currently 4.0.0-b1) to an immutable upstream revision or release. Verify its downloaded XCFramework contains iOS device + simulator and tvOS device + simulator slices for the project's deployment targets.
2. Build the smallest iOS and tvOS proof-of-concept screens with one VLC player each; do not integrate the library into the production target until both compile.
3. Play a controlled HTTPS test stream that requires a custom header. Confirm the header reaches the initial request, redirects and every HLS/DASH child request where applicable. Use a disposable test token and never log header values.
4. Test external SRT and ASS files, audio/subtitle track selection, seeking, pause/resume, background interruption and tvOS remote focus.
5. Record exact package version, binary size, device/OS versions and results. Then decide whether VLCKit alone is sufficient or whether AVPlayer adds a measurable benefit.

Do not add the beta package to `project.yml` until a Mac/Xcode resolution-and-build check is available. If the project is moved to Apple/Xcode before that, first add the official package in a dedicated dependency-only commit, resolve it for both targets, and verify all four required binary slices. This avoids silently making both app targets unbuildable.

#### Follow-up: library-instance isolation is not yet a safe session boundary

A closer look at the current VLCKit class documentation reveals an important caveat that changes the earlier session-isolation assumption:

- VLCMediaPlayer exposes initWithLibrary: and initWithLibVLCInstance:andLibrary:, so a player can be associated with an explicit library object.
- VLCLibrary also exposes initWithOptions: for an individual instance.
- However, the same VLCLibrary class reference says the framework currently does not support multiple instances of VLCLibrary, and says the shared instance is automatically created and destroyed with the framework.
- The current VideoLAN iOS application calls addHTTPAuthToken on mediaPlayer.libraryInstance, demonstrating that its playback service uses the library associated with that player. This is useful implementation evidence, but it does not remove the documented multiple-instance caveat or prove independent per-session isolation for an embedded third-party app.

References:
- VLCMediaPlayer initializers: https://videolan.videolan.me/VLCKit/interface_v_l_c_media_player.html
- VLCLibrary lifecycle and multiple-instance note: https://videolan.videolan.me/VLCKit/interface_v_l_c_library.html
- VideoLAN iOS playback service example: https://github.com/videolan/vlc-ios/blob/master/Sources/Playback/Control/VLCPlaybackService.m

**Implementation decision:** do not create one VLCLibrary per source/session yet. Do not rely on initWithOptions: as a supported isolation mechanism until the exact 4.0.0-b1 implementation and lifecycle are verified. The current public docs are internally cautionary: they list an individual-instance initializer but also state that multiple VLCLibrary instances are not supported. This must be resolved with a minimal Xcode test on the pinned binary.

Until then, keep the production architecture engine-neutral and treat origin-scoped Bearer tokens as a capability that may only be used when the engine can guarantee correct ownership, replacement and teardown. A global shared library with credentials switched between sources is not acceptable as a secure multi-source design.

#### Revised authentication proof-of-concept

The next Mac/Xcode spike must answer these questions before any auth integration:

1. Does the exact distributed VLCKit 4.0.0-b1 binary support constructing and using a non-shared VLCLibrary through VLCMediaPlayer.initWithLibrary:?
2. Can two player/library instances coexist, and do their Bearer token stores remain isolated?
3. What is the actual teardown behavior when a player stops and its library is released?
4. If only the shared library is viable, can the app guarantee one active authenticated source at a time and remove/replace credentials safely before any new request begins?
5. Does token handling survive redirects and child playlist/segment requests without leaking to another origin?

No production token wiring until these are answered. A serialized single-session policy is a possible fallback, but only if token removal/replacement is reliable and verified; it is not assumed safe by design alone.

#### Clarification: per-player libVLC instances may be possible, but are not yet proven safe

The current public VLCKit references contain a more nuanced picture than the earlier blanket warning:

- VLCLibrary.initWithOptions: documents returning an individual library instance, while the VLCLibrary class overview still says the framework does not support multiple VLCLibrary instances and describes a framework-managed shared instance.
- VLCMediaPlayer.initWithOptions: explicitly documents allocating a new libVLC and VLCLibrary instance, with a memory impact.
- VLCMediaPlayer.initWithLibrary: and initWithLibVLCInstance:andLibrary: allow a player to use an explicit library/instance.
- VideoLAN's own iOS playback service has a code path for players created with custom options and obtains the associated library through mediaPlayer.libraryInstance. It also creates a matching dialog provider for that library.

References:
- VLCLibrary initializer and lifecycle note: https://videolan.videolan.me/VLCKit/interface_v_l_c_library.html
- VLCMediaPlayer initializers and memory note: https://videolan.videolan.me/VLCKit/interface_v_l_c_media_player.html
- VideoLAN iOS playback service: https://github.com/videolan/vlc-ios/blob/master/Sources/Playback/Control/VLCPlaybackService.m

**Updated assessment:** a dedicated player/library instance per playback session is a plausible design, and the official iOS app demonstrates custom-option player instances in practice. The generic VLCLibrary overview's multiple-instance warning remains a concern, so this is not yet a production guarantee. A focused test on the exact packaged binary must establish simultaneous-instance behavior, token-store isolation, memory cost, teardown and HLS/DASH child-request behavior. Do not use the shared singleton for source-specific credentials.

#### Playback-source request validation hardening

The resolver now also rejects credentials or fragments embedded in the configured server URL. In addition to syntactic validation, it rejects transport-managed/hop-by-hop headers supplied as source metadata: Connection, Content-Length, Host, Keep-Alive, Proxy-Authenticate, Proxy-Authorization, TE, Trailer, Transfer-Encoding and Upgrade. These fields must be owned by the HTTP transport, not injected by an upstream source descriptor. The resolver continues to reject duplicate names case-insensitively and CR/LF/control characters in values. This is input validation only; it does not prove that the selected engine forwards allowed headers to every media request.

## OpenSubtitles authentication correction (18 December 2026)

The app's subtitle search uses the application API key. The download operation has an additional account-authentication requirement in the current API documentation: include both `Api-Key` and `Authorization: Bearer <token>` on `POST /download`. The token is obtained through `POST /login` using the user's OpenSubtitles account credentials. The API's temporary download link is then fetched separately; do not forward the API key or Bearer token to that file host.

Implementation now includes the login request, stores only the returned access token in the iOS Keychain, and adds an explicit sign-in step in the subtitle section before downloads. Search remains available without an OpenSubtitles account. The password is sent only to the OpenSubtitles login endpoint and is not persisted by the app. A successful login is required before requesting a download link.

References:
- OpenSubtitles API getting-started and authentication guidance: https://opensubtitles.stoplight.io/docs/opensubtitles-api/e3750fd63a100-getting-started
- OpenSubtitles API download endpoint notes: https://ai.opensubtitles.com/pt-br/api-docs
- OpenSubtitles download-link and rate-limit clarification: https://forum.opensubtitles.com/t/download-rate-limit/6415

Remaining validation: verify login response shape, expired-token behavior, 401 re-authentication, download quotas, temporary-link expiry and actual subtitle payload encoding against a registered API key. Do not claim end-to-end subtitle activation until a concrete playback engine is integrated.

#### OpenSubtitles download authentication clarification

Further review of the current official OpenSubtitles API reference and the OpenSubtitles developer blog shows that account login is optional for ordinary subtitle downloads: an application API key can use the anonymous download allowance, while a logged-in user supplies `Authorization: Bearer <token>` so downloads count against that account's quota. The earlier implementation incorrectly made account login mandatory. It has been corrected: download requests always send `Api-Key`, and add the Bearer header only when a user session exists. The UI now labels account sign-in as optional.

The login response can include `base_url`. The client now accepts only the documented API hosts (`api.opensubtitles.com` and `vip-api.opensubtitles.com`), persists the returned host alongside the account token in Keychain, and uses that host for subsequent searches/download-link requests. This avoids silently reverting VIP sessions to the default host. The temporary file URL is still fetched separately without forwarding API credentials.

References:
- Official API reference / quickstart: https://ai.opensubtitles.com/api-docs
- Official OpenSubtitles developer blog, including anonymous download allowance and optional account login: https://blog.opensubtitles.com/opensubtitles/how-to-build-a-movie-subtitle-finder-cli-with-the-opensubtitles-api

Remaining validation: verify anonymous and account download quotas, login host routing, expired-token behavior, temporary-link expiry and actual subtitle payload encoding against a registered API key.

#### Subtitle payload validation and expired VIP search recovery

The OpenSubtitles download client now downloads the temporary file to a URLSession-managed temporary location before loading it into memory. It rejects empty files, files above 10 MiB, and payloads that are not valid UTF-8 text. The official API documents temporary subtitle files as UTF-8; the size cap is a client-side defensive limit, not a provider limit.

If an authenticated VIP subtitle search returns HTTP 401, the app clears the expired token and VIP host and retries once against the public API host using the application key. This preserves the documented anonymous search path and avoids leaving the user with a broken search session. Download 401 continues to clear the account session and allows a later anonymous attempt.

OpenSubtitles' current API reference contains mixed wording around `/download` authentication: the warning says both `Api-Key` and `Authorization` must be sent, while the endpoint auth declaration says `Bearer` or `Api-Key`. The client currently always sends `Api-Key` and adds Bearer when a user session exists. This must be confirmed against a real registered API key for both anonymous and logged-in users before release.

References:
- OpenSubtitles API login and host-routing rules: https://ai.opensubtitles.com/api-docs
- OpenSubtitles `/download` payload, temporary URL and authentication notes: https://ai.opensubtitles.com/api-docs
