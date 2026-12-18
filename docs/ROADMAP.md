# WATCHLIST PLAYER — Development roadmap

## Phase 0 — Product foundation
- [x] Establish separate WATCHLIST PLAYER scope.
- [x] Lock STUDIO visual direction and dark/light appearance.
- [x] Define single Jellyfin URL + username + password connection.
- [x] Define iPhone, iPad and Apple TV scope.
- [x] Document playback and subtitle requirements.
- [x] Add an XcodeGen project definition for shared iOS and tvOS targets.
- [x] Add initial STUDIO SwiftUI shell and Keychain token storage.

## Phase 1 — Integration spike
- [ ] Capture sanitized responses from the target Jellyfin-compatible server.
- [x] Implement Jellyfin public-server discovery and username/password authentication.
- [x] Detect the optional AIOStreams capability object.
- [x] Implement initial movie/series catalog and Continue Watching requests.
- [x] Implement AIOStreams-aware PlaybackInfo version discovery and source metadata models.
- [ ] Validate sign-in and session behavior against the user's actual server.
- [ ] Inspect real server responses and confirm AIOMetadata/AIOStreams endpoint variations.
- [x] Load ordered episodes for a series and open each episode as an independent playable item.
- [ ] Add season grouping, pagination and verify large series catalog behavior.
- [x] Decode AIOStreams release metadata: resolution, quality, encode, HDR/visual tags, audio tags, channels, languages, edition, release group, service and addon.
- [x] Decode actual Jellyfin video/audio MediaStreams, including codec, profile, dimensions, HDR properties, language, channels and bitrate.
- [x] Show the available versions separately for movies and individual TV episodes.
- [ ] Add season-pack file selection and confirm source metadata against live AIOStreams responses.
- [ ] Enable and support special torrent, Usenet and YouTube source types only after their playback handlers exist.

Exit: sign-in, catalog browsing and source resolution work against the real target server without separate addon credentials.

## Phase 2 — Playback engine decision
- [ ] Build a minimal playback proof of concept (AVPlayer vs alternative engine).
- [ ] Test representative direct stream URLs and redirects.
- [ ] Compare AVPlayer with a viable alternative engine.
- [ ] Verify request headers, seeking, audio and subtitle tracks.
- [ ] Test progress reporting and resume.
- [ ] Record supported/unsupported formats separately for iOS and tvOS.

Exit: selected engine reliably plays the user's real streams on the first target platform.

## Phase 3 — STUDIO app shell
- [ ] Implement design tokens and reusable dark/light components.
- [ ] Implement iPhone home, navigation and library.
- [ ] Implement search and detail pages.
- [ ] Implement adaptive iPad layouts.
- [ ] Implement dedicated tvOS navigation and focus states.

## Phase 4 — Subtitles
- [x] Display server-provided subtitle track metadata in the detail prototype.
- [ ] Implement in-player language and track selection.
- [x] Add an OpenSubtitles REST search/download client and build-time API-key injection.
- [ ] Validate search against real title metadata and a registered app API key.
- [ ] Integrate external subtitle download into the active playback session.
- [ ] Search by movie/episode metadata and hash when available.
- [ ] Download or stream subtitle files safely.
- [ ] Inject and activate external subtitles without losing playback position where supported.
- [ ] Test SRT, WebVTT and ASS/SSA on each platform.

Exit: user can find and activate a suitable external subtitle from the playback interface, with clear feedback when no compatible match exists.

## Phase 5 — Playback experience and polish
- [ ] Version/source picker.
- [ ] Continue watching and next episode.
- [ ] Error recovery and retry.
- [ ] Settings, appearance and preferred languages.
- [ ] Accessibility, performance and caching.
- [ ] Regression test all critical flows.

## Phase 6 — Test distribution
- [ ] Produce an iPhone IPA only after agreed smoke tests pass.
- [ ] Provide build notes and known limitations.
- [ ] Collect test feedback and fix regressions before expanding platform scope.
- [ ] Prepare iPad and tvOS builds when their acceptance criteria pass.

## Release rule
A feature is complete only after its real API or playback behavior has been exercised and tested. A screen existing is not proof that the feature works.
