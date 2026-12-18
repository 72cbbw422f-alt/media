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
                    }
                }
            }
        }
    }
}
