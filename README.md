# WATCHLIST PLAYER

A dedicated premium Jellyfin-compatible media player for iPhone, iPad and Apple TV.

WATCHLIST PLAYER is a separate product from WATCHLIST. WATCHLIST remains the discovery and tracking app; PLAYER is responsible for connecting to a Jellyfin-compatible endpoint, browsing its catalog, resolving available versions and playing media.

## Product direction

- **Design:** STUDIO
- **Appearance:** Dark and light modes
- **Platforms:** iPhone, iPad and Apple TV
- **Connection:** One Jellyfin server URL, username and password
- **Core capabilities:** Movies, series, metadata, playback, playback progress, audio/subtitle tracks and online subtitle search

## Important integration principle

AIOStreams and AIOMetadata are already connected behind the user's Jellyfin-compatible server URL. The app must treat that endpoint as the single server connection and must not ask users to configure those services separately.

The app will use the standard Jellyfin API wherever possible and add targeted support for documented AIOStreams extensions when required, such as version/source metadata and subtitle information.

## Project status

The repository is being established. See:

- [Product specification](docs/PRODUCT_SPEC.md)
- [Technical architecture](docs/TECHNICAL_ARCHITECTURE.md)
- [Development roadmap](docs/ROADMAP.md)

The initial SwiftUI shell and Jellyfin connection/catalog clients are being implemented. No test build is claimed yet. Playback-engine compatibility, authentication, stream selection and subtitle workflows must be validated against a real test server before an IPA is distributed.

## Subtitle provider configuration

OpenSubtitles search is implemented as a provider client. Its application API key is injected at build time through the `OPENSUBTITLES_API_KEY` environment/build setting and Info.plist key `OpenSubtitlesAPIKey`. Never commit the key to this repository. OpenSubtitles search requires an application API key; downloads have provider quotas and terms that must be respected.
