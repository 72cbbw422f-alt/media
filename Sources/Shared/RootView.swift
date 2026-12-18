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
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                        field("Användarnamn", text: $appState.username, prompt: "Ditt användarnamn")
                            .textInputAutocapitalization(.never)
                        SecureField("Lösenord", text: $password)
                            .textFieldStyle(.plain)
                            .padding(13)
                            .background(StudioTheme.elevated(for: colorScheme), in: RoundedRectangle(cornerRadius: 10))
                        if let error = appState.errorMessage {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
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
                VStack(alignment: .leading, spacing: 24) {
                    header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DIN FILMVÄRLD")
                            .font(.caption.weight(.semibold))
                            .tracking(2)
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        Text("Allt börjar här.")
                            .font(.system(size: 34, weight: .regular, design: .serif))
                        Text("Ditt bibliotek är anslutet. Nästa steg är att hämta kataloger och tillgängliga titlar från servern.")
                            .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                    }
                    StudioCard {
                        Label("Serveranslutning aktiv", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(appState.serverName ?? "Jellyfin")
                            .font(.title3.weight(.medium))
                        if let version = appState.aiostreamsVersion {
                            Text("AIOStreams \(version)")
                                .font(.caption)
                                .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                        }
                    }
                    HStack(spacing: 12) {
                        featureCard("Filmer", symbol: "film")
                        featureCard("Serier", symbol: "tv")
                    }
                    StudioCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Undertexter", systemImage: "captions.bubble")
                                .font(.headline)
                            Text("Sök efter externa undertexter direkt från spelaren när vi har kopplat in katalogen och uppspelningsmotorn.")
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
        }
    }

    private var tvHome: some View {
        HStack(spacing: 40) {
            VStack(alignment: .leading, spacing: 24) {
                header
                Text("Allt börjar här.")
                    .font(.system(size: 48, weight: .regular, design: .serif))
                Text("Din server är ansluten. Bibliotek och uppspelning byggs nu.")
                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
                StudioCard {
                    Label("Serveranslutning aktiv", systemImage: "checkmark.circle.fill")
                    Text(appState.serverName ?? "Jellyfin")
                }
                Button("Koppla från server", role: .destructive) { appState.signOut() }
            }
            Spacer()
        }
        .padding(60)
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
            Image(systemName: "magnifyingglass")
                .font(.title3)
        }
    }

    private func featureCard(_ title: String, symbol: String) -> some View {
        StudioCard {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.headline)
                Text("Kommer snart")
                    .font(.caption)
                    .foregroundStyle(StudioTheme.secondaryText(for: colorScheme))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
