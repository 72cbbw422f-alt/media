# WATCHLIST PLAYER — Development roadmap

## Phase 0 — Product foundation
- [x] Establish separate WATCHLIST PLAYER scope.
- [x] Lock STUDIO visual direction and dark/light appearance.
- [x] Define single Jellyfin URL + username + password connection.
- [x] Define iPhone, iPad and Apple TV scope.
- [x] Document playback and subtitle requirements.
- [ ] Inspect available toolchain and choose app project structure.

## Phase 1 — Integration spike
- [ ] Capture sanitized responses from the target Jellyfin-compatible server.
- [ ] Validate sign-in and session behavior.
- [ ] Read server capabilities and identify AIOStreams extensions.
- [ ] Load catalogs, movie details, series, seasons and episodes.
- [ ] Resolve a title to one or more playable media sources.
- [ ] Determine whether AIOStreams file selection is needed for multi-file releases.

Exit: sign-in, catalog browsing and source resolution work against the real target server without separate addon credentials.

## Phase 2 — Playback engine decision
- [ ] Build a minimal playback proof of concept.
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
- [ ] Display server-provided subtitle tracks and metadata.
- [ ] Implement in-player language and track selection.
- [ ] Integrate an approved online subtitle provider.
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
