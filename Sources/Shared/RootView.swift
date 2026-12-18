import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if appState.isAuthenticated {
                StudioHomeView()
            } else {
                ConnectionView()
            }
        }
        .background(StudioTheme.canvas(for: colorScheme).ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: appState.isAuthenticated)
    }
}

struct ConnectionView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var password = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "play.rectangle")
                            .font(.system(size: 28, weight: .light))
                        Text("WATCHLIST")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .tracking(3)
                    }
                    Text("PLAYER")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(7)
                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    Rectangle()
                        .fill(StudioTheme.accent)
                        .frame(width: 42, height: 2)
                        .padding(.top, 14)
                    Text("Din personliga mediaspelare.")
                        .font(.system(size: 30, weight: .regular, design: .serif))
                        .padding(.top, 8)
                    Text("Anslut till ditt Jellyfin-bibliotek för att börja.")
                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                }

                StudioCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("ANSLUT SERVER")
                            .font(.caption.weight(.semibold))
                            .tracking(1.5)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        field("Serveradress", text: $appState.serverURL, prompt: "https://din-server.se")
                        field("Användarnamn", text: $appState.username, prompt: "Ditt användarnamn")
                        SecureField("Lösenord", text: $password)
                            .textFieldStyle(.plain)
                            .padding(13)
                            .background(StudioTheme.elevated(for: colorScheme), in: RoundedRectangle(cornerRadius: 10))
                        if let error = appState.errorMessage {
                            Text(error).font(.footnote).foregroundStyle(.red)
                        }
                        Button {
                            Task { await appState.connect(password: password) }
                        } label: {
                            HStack {
                                Spacer()
                                if appState.isConnecting {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("Anslut")
                                    Image(systemName: "arrow.right")
                                }
                                Spacer()
                            }
                            .font(.system(size: 15, weight: .semibold))
                            .padding(.vertical, 14)
                            .foregroundStyle(.white)
                            .background(Color(red: 0.18, green: 0.18, blue: 0.18), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(appState.isConnecting || appState.serverURL.isEmpty || appState.username.isEmpty || password.isEmpty)
                        Text("En enda Jellyfin-inloggning. AIOStreams och AIOMetadata hanteras av servern.")
                            .font(.caption)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                    Text("Dina uppgifter lagras säkert på enheten.")
                }
                .font(.caption)
                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .padding(13)
                .background(StudioTheme.elevated(for: colorScheme), in: RoundedRectangle(cornerRadius: 10))
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
        }
    }
}

struct StudioHomeView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if os(tvOS)
        tvHome
        #else
        phoneHome
        #endif
    }

    private var phoneHome: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DIN FILMVÄRLD")
                            .font(.caption.weight(.semibold))
                            .tracking(2)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        Text("Välkommen tillbaka.")
                            .font(.system(size: 32, weight: .regular, design: .serif))
                        Text(appState.serverName ?? "Jellyfin")
                            .font(.subheadline)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    }

                    if appState.isLoadingLibrary && appState.mediaItems.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Hämtar ditt bibliotek…")
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                        .padding(.vertical, 18)
                    }

                    if let error = appState.libraryError {
                        StudioCard {
                            Label("Biblioteket kunde inte hämtas", systemImage: "exclamationmark.triangle")
                                .font(.headline)
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                            Button("Försök igen") { Task { await appState.loadLibrary() } }
                                .padding(.top, 4)
                        }
                    }

                    if !appState.continueWatching.isEmpty {
                        mediaSection("Fortsätt titta", items: appState.continueWatching)
                    }
                    if !appState.movies.isEmpty {
                        mediaSection("Filmer", items: appState.movies)
                    }
                    if !appState.series.isEmpty {
                        mediaSection("Serier", items: appState.series)
                    }
                    if !appState.isLoadingLibrary && appState.mediaItems.isEmpty && appState.libraryError == nil {
                        StudioCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Biblioteket är tomt")
                                    .font(.headline)
                                Text("Servern svarade, men inga film- eller serieposter returnerades för den här användaren.")
                                    .font(.subheadline)
                                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                            }
                        }
                    }

                    StudioCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Undertexter", systemImage: "captions.bubble")
                                .font(.headline)
                            Text("Undertextssökning byggs som en del av spelarens uppspelningsmeny.")
                                .font(.subheadline)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                    }
                    Button("Koppla från server", role: .destructive) {
                        appState.signOut()
                    }
                }
                .padding(20)
            }
            .background(StudioTheme.canvas(for: colorScheme))
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await appState.loadLibrary() }
        }
    }

    private var tvHome: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Välkommen tillbaka.")
                            .font(.system(size: 48, weight: .regular, design: .serif))
                        Text(appState.serverName ?? "Jellyfin")
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    }
                    if !appState.continueWatching.isEmpty {
                        mediaSection("Fortsätt titta", items: appState.continueWatching)
                    }
                    if !appState.movies.isEmpty {
                        mediaSection("Filmer", items: appState.movies)
                    }
                    if !appState.series.isEmpty {
                        mediaSection("Serier", items: appState.series)
                    }
                    if appState.isLoadingLibrary { ProgressView("Hämtar bibliotek…") }
                    if let error = appState.libraryError { Text(error).foregroundStyle(.red) }
                    Button("Koppla från server", role: .destructive) { appState.signOut() }
                }
                .padding(60)
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("WATCHLIST")
                    .font(.system(size: 16, weight: .semibold))
                    .tracking(3)
                Text("P L A Y E R")
                    .font(.system(size: 9, weight: .medium))
                    .tracking(3)
                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
            }
            Spacer()
            Text("STUDIO")
                .font(.caption.weight(.medium))
                .tracking(2)
                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
        }
    }

    private func mediaSection(_ title: String, items: [JellyfinMediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.system(size: 21, weight: .regular, design: .serif))
                Spacer()
                Text("\(items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items) { item in
                        NavigationLink {
                            MediaDetailView(item: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(StudioTheme.elevated(for: colorScheme))
                                    .aspectRatio(2 / 3, contentMode: .fit)
                                    .overlay {
                                        Image(systemName: item.type == "Series" ? "tv" : "film")
                                            .font(.title2)
                                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                    }
                                Text(item.name)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(2)
                                if let year = item.productionYear {
                                    Text(String(year))
                                        .font(.caption2)
                                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                }
                            }
                            .frame(width: 112, alignment: .leading)
                            .foregroundStyle(StudioTheme.primaryText(for: colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}


struct MediaDetailView: View {
    let item: JellyfinMediaItem
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedSourceID: String?
    @State private var subtitleLanguage = "sv"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.type == "Series" ? "SERIE" : "FILM")
                        .font(.caption.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    Text(item.name)
                        .font(.system(size: 34, weight: .regular, design: .serif))
                    HStack(spacing: 10) {
                        if let year = item.productionYear { Text(String(year)) }
                        if let runtime = item.runtimeText { Text(runtime) }
                    }
                    .font(.subheadline)
                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    if let overview = item.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.body)
                            .lineSpacing(4)
                            .padding(.top, 8)
                    }
                }

                StudioCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("TILLGÄNGLIGA VERSIONER")
                                .font(.caption.weight(.semibold))
                                .tracking(1.3)
                            Spacer()
                            if appState.isLoadingVersions { ProgressView() }
                        }
                        if appState.selectedSources.isEmpty && !appState.isLoadingVersions {
                            Text("Versioner hämtas från servern när titeln öppnas.")
                                .font(.subheadline)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                        ForEach(appState.selectedSources) { source in
                            Button {
                                selectedSourceID = source.id
                                Task { await appState.loadSubtitleTracks(for: item, source: source) }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(source.aiostreams?.name ?? source.name ?? "Version")
                                        .font(.headline)
                                    Text([
                                        source.aiostreams?.resolution,
                                        source.aiostreams?.quality,
                                        source.aiostreams?.encode,
                                        source.aiostreams?.service
                                    ].compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                    if let release = source.aiostreams?.release {
                                        Text(release)
                                            .font(.caption2)
                                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                            .lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(StudioTheme.elevated(for: colorScheme), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                        if let error = appState.playbackError {
                            Text(error).font(.footnote).foregroundStyle(.red)
                        }
                    }
                }

                StudioCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Undertexter", systemImage: "captions.bubble")
                                .font(.headline)
                            Spacer()
                            if appState.isLoadingSubtitles { ProgressView() }
                        }
                        if appState.selectedSubtitleTracks.isEmpty {
                            Text(selectedSourceID == nil
                                 ? "Välj en version för att kontrollera tillgängliga undertexter."
                                 : "Inga undertexter har laddats för vald version ännu.")
                                .font(.subheadline)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        } else {
                            ForEach(appState.selectedSubtitleTracks) { track in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(track.displayTitle ?? track.language ?? "Undertext")
                                        Text([track.language, track.codec].compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption)
                                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                    }
                                    Spacer()
                                    if track.isForced == true { Text("FORCED").font(.caption2) }
                                    if track.isHearingImpaired == true { Text("SDH").font(.caption2) }
                                }
                            }
                        }
                        if item.type == "Movie" {
                            HStack {
                                Text("Språk")
                                    .font(.caption)
                                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                Picker("Språk", selection: $subtitleLanguage) {
                                    Text("Svenska").tag("sv")
                                    Text("Engelska").tag("en")
                                    Text("Norska").tag("no")
                                    Text("Danska").tag("da")
                                    Text("Finska").tag("fi")
                                    Text("Tyska").tag("de")
                                    Text("Franska").tag("fr")
                                }
                                .pickerStyle(.menu)
                            }
                            Button {
                                Task { await appState.searchExternalSubtitles(for: item, language: subtitleLanguage) }
                            } label: {
                                HStack {
                                    Image(systemName: "magnifyingglass")
                                    Text("Sök externa undertexter")
                                    Spacer()
                                    if appState.isSearchingExternalSubtitles { ProgressView() }
                                }
                                .font(.subheadline.weight(.medium))
                            }
                            .disabled(appState.isSearchingExternalSubtitles)
                        } else {
                            Text("Undertextssökning för serier kopplas till respektive avsnitt när säsongs- och avsnittsvyn är färdig.")
                                .font(.caption)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                        if let searchError = appState.subtitleSearchError {
                            Text(searchError)
                                .font(.caption)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                        ForEach(appState.externalSubtitleResults) { result in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(result.attributes.language?.uppercased() ?? "SUB")
                                        .font(.caption.weight(.semibold))
                                    if result.attributes.hearingImpaired == true {
                                        Text("SDH").font(.caption2)
                                    }
                                    if result.attributes.trusted == true {
                                        Text("BETRODD").font(.caption2)
                                    }
                                    Spacer()
                                    Text("\(result.attributes.downloadCount ?? 0) nedladdningar")
                                        .font(.caption2)
                                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                }
                                Text(result.attributes.release ?? result.attributes.featureDetails?.title ?? "Undertext")
                                    .font(.subheadline)
                                    .lineLimit(2)
                                if result.attributes.aiTranslated == true {
                                    Text("AI-översatt")
                                        .font(.caption2)
                                        .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                                }
                            }
                            .padding(.vertical, 7)
                        }
                        Text("Sökningen använder OpenSubtitles. Nedladdning och aktivering i spelaren kommer i nästa uppspelningssteg.")
                            .font(.caption)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(StudioTheme.canvas(for: colorScheme))
        .navigationTitle(item.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await appState.loadVersions(for: item) }
    }
}
