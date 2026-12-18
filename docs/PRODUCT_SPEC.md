# WATCHLIST PLAYER — Product specification

## Product definition
WATCHLIST PLAYER is a standalone media player for iPhone, iPad and Apple TV. It is separate from WATCHLIST:
- WATCHLIST remains responsible for discovery, watchlists, release tracking and personal tracking.
- WATCHLIST PLAYER connects to a Jellyfin-compatible endpoint and provides browsing and playback.

The product should feel like a polished, editorial streaming service rather than an administration interface or generic server client.

## Connection
The user enters only:
1. Server URL
2. Username
3. Password

AIOStreams and AIOMetadata are already configured behind that endpoint. Never ask users to configure those services separately.

Connection flow: normalize and validate URL; authenticate using the supported Jellyfin flow; retrieve server/user capabilities; store credentials securely in Keychain; show useful errors for invalid credentials, unavailable server and expired sessions. Never log passwords, tokens or authorization headers.

## STUDIO visual identity
Editorial, restrained, premium and content-first. Strong typography, clear hierarchy, poster art and cinematic backdrops. Avoid excessive gradients, neon, glass effects and decorative animation.

Dark mode: near-black/charcoal canvas, layered graphite surfaces, warm-white typography, muted secondary labels and restrained warm accent.

Light mode: warm off-white canvas, light stone panels, subtle separators, charcoal typography and the same component hierarchy.

Shared components: poster cards, landscape artwork cards, progress indicators, accessible typography, clear selected/focused states and subtle transitions. Performance takes priority over spectacle.

## iPhone
Primary navigation: Hem, Sök, Bibliotek, Profil/Inställningar.
Home: Continue watching, featured title, movie and series rows, recently added/popular catalogs when exposed.
Library: Movies and series, filters, sort and layout controls.
Detail: artwork, title, year, runtime, genres, synopsis, credits when available, seasons/episodes, version picker, play/resume.
Playback: full-screen video, timeline, seek, play/pause, skip, audio selection, subtitle selection/search and playback progress.

## iPad
Use available width with sidebar/split navigation, multi-column poster grids and balanced two-column detail pages. Design playback and track panels for touch and larger screens. Support portrait and landscape.

## Apple TV
Dedicated television-first navigation, strong focus states, Siri Remote behavior, large artwork and readable typography. Do not reuse the iPhone tab bar as tvOS navigation. Test playback and track menus separately on tvOS.

## Version picker — first-class feature

AIOStreams may return several independently playable versions for the same movie or TV episode. The app must never collapse these into one generic Play action when multiple versions are available.

- Show a version picker for movies and for every individual TV episode.
- Preserve the server's ordering and release identity; do not silently sort away the server's preferred first result.
- Each version is its own selectable row/card, with a clear selected state.
- Render AIOStreams formatter output as the primary and authoritative version presentation: show its `name` and complete `description` exactly as returned, preserving line breaks, wording, symbols, labels and order. Never truncate the description or rebuild it from parsed metadata.
- Do not append an app-generated summary of resolution, quality, encode, HDR, audio, language, release group, service, addon or indexer to the formatter card. Those values may support search/filtering later, but must not alter or duplicate the configured formatter presentation.
- Keep technical Jellyfin `MediaStreams` information separate from the formatter text, in a clearly secondary technical-details area when needed.
- Never infer a codec, language, resolution or HDR format from the title or filename if the server did not provide it.
- Never infer a codec, language, resolution or HDR format from the title or filename if the server did not provide it.
- A title with one available version may start directly, but the version details must still be inspectable.
- For season packs or multi-file releases, resolve the correct episode file before playback; do not treat a season pack as a normal episode file.
- AIOStreams-only playback capabilities (torrent, Usenet, YouTube and special required headers) must be advertised in the playback request only when the corresponding client handler is implemented and tested.

## Subtitles — first-class feature
- List tracks advertised by the server for the selected version.
- Show language, release label, forced and SDH/hearing-impaired metadata when provided.
- Allow selecting an available track during playback.
- Offer an in-context **Search subtitles** action when no suitable track is available.
- Search an approved provider such as OpenSubtitles using title/year/episode and, where possible, media hash.
- Show language, release match, format and SDH/forced attributes before selection.
- Download or stream the selected subtitle through a secure temporary workflow.
- Attach it to active playback without restarting when the engine supports it.
- Handle unsupported formats and sync offsets transparently.
- Never claim a subtitle was found or synchronized until verified.

Provider authentication, API terms and rate limits must be handled explicitly. Do not hard-code provider credentials.

## Playback requirements
Resolve available versions/media sources; present a version picker when multiple usable sources exist; show only server-provided source details; play direct streams without assuming transcoding; support seeking, resume, progress and next episode where supported; recover from network interruptions and expired URLs; test backgrounding and route changes. Validate AirPlay and external display support against the selected engine.

## Quality bar
No IPA merely because the app launches. A test build must pass smoke tests for sign-in, catalog loading, details, stream resolution, playback, audio/subtitle selection, external subtitle search and progress on every platform included in that build.
