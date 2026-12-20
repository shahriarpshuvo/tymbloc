import AppKit
import SwiftUI
import TymblocCore

@MainActor @Observable
final class Music: NSObject {
    enum Problem { case missing, blocked, silent }

    private(set) var isPlaying = false
    private(set) var isStarting = false
    private(set) var track: String?
    private(set) var problem: Problem?

    @ObservationIgnored private let store: Store
    @ObservationIgnored private var loaded: String?
    @ObservationIgnored private var wasFocused: Bool
    @ObservationIgnored private var startedHere = false
    @ObservationIgnored private var job: Task<Void, Never>?

    private static let app = "com.spotify.client"

    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) != nil }
    private static var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: app).isEmpty }

    init(store: Store) {
        self.store = store
        wasFocused = Self.isFocused(store.plan.timer)
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(changed), name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil,
            suspensionBehavior: .deliverImmediately)
        if store.plan.preferences.music != nil, Self.isRunning { queue { await self.catchUp() } }
    }

    private func catchUp() async {
        let state = await Self.tell("player state as string")
        guard !Task.isCancelled, state.ok else { return }
        isPlaying = state.text == "playing"
        guard isPlaying else { return }
        let name = await Self.tell("name of current track")
        if !Task.isCancelled, name.ok { track = name.text }
    }

    private static func isFocused(_ timer: FocusTimer?) -> Bool { timer.map { !$0.isBreak && !$0.isPaused } ?? false }

    @objc private func changed(_ note: Notification) {
        let info = note.userInfo
        isPlaying = info?["Player State"] as? String == "Playing"
        track = info?["Name"] as? String
        if isPlaying { problem = nil }
    }

    func follow() {
        let timer = store.plan.timer, focused = Self.isFocused(timer)
        guard focused != wasFocused else { return }
        wasFocused = focused
        guard store.plan.preferences.playsWithFocus, store.plan.preferences.music != nil else { return }
        if focused {
            if timer != store.syncedTimer { play() }
        } else if startedHere {
            pause()
        }
    }

    func toggle() { isPlaying || isStarting ? pause() : play() }

    func choose(_ id: String) {
        store.change { $0.preferences.playlist = id }
        if isPlaying || isStarting { play() }
    }

    func play() {
        guard let id = store.plan.preferences.music.flatMap({ Playlist(link: $0.id)?.id }) else { return }
        guard Self.isInstalled else { return problem = .missing }
        problem = nil
        isStarting = true
        startedHere = true
        queue {
            let fresh = !Self.isRunning
            if fresh { await self.launch() }
            let start = self.loaded == id && !fresh ? "play" : "set repeating to true\nplay track \"\(id)\""
            var result = await Self.tell(start)
            for _ in 0..<20 {
                if Task.isCancelled || result.ok || result.isBlocked { break }
                try? await Task.sleep(for: .seconds(1))
                result = await Self.tell(start)
            }
            var playing = false
            if result.ok {
                for _ in 0..<12 where !playing && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    playing = await Self.tell("player state as string").text == "playing"
                }
            }
            guard !Task.isCancelled else { return }
            self.isStarting = false
            self.isPlaying = playing
            self.loaded = playing ? id : nil
            self.problem = playing ? nil : result.isBlocked ? .blocked : .silent
        }
    }

    func pause() {
        startedHere = false
        isStarting = false
        queue {
            guard Self.isRunning else { return self.isPlaying = false }
            if await Self.tell("pause").ok { self.isPlaying = false }
        }
    }

    func skip() {
        queue { _ = await Self.tell("next track") }
    }

    private func queue(_ work: @escaping @MainActor () async -> Void) {
        let last = job
        last?.cancel()
        job = Task {
            await last?.value
            await work()
        }
    }

    private func launch() async {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.app) else { return }
        let setup = NSWorkspace.OpenConfiguration()
        setup.activates = false
        setup.hides = true
        setup.addsToRecentItems = false
        _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: setup)
        try? await Task.sleep(for: .seconds(2))
    }

    private struct Reply: Sendable {
        var ok: Bool
        var text: String
        var isBlocked: Bool { text.contains("-1743") }
    }

    private nonisolated static func tell(_ command: String) async -> Reply {
        await withCheckedContinuation { next in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", "tell application id \"com.spotify.client\"\n\(command)\nend tell"]
                process.standardOutput = pipe
                process.standardError = pipe
                do { try process.run() } catch { return next.resume(returning: Reply(ok: false, text: error.localizedDescription)) }
                let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                next.resume(returning: Reply(ok: process.terminationStatus == 0, text: text.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        }
    }

    func add(_ link: String) -> Bool {
        guard let new = Playlist(link: link) else { return false }
        guard !store.plan.preferences.playlists.contains(where: { $0.id == new.id }) else { return true }
        store.change { $0.preferences.playlists.append(new) }
        Task {
            var name = await Self.title(of: new)
            for wait in [3, 10, 30] where name == nil {
                try? await Task.sleep(for: .seconds(wait))
                name = await Self.title(of: new)
            }
            guard let name else { return }
            store.change {
                guard let i = $0.preferences.playlists.firstIndex(where: { $0.id == new.id && $0.name == new.name }) else { return }
                $0.preferences.playlists[i].name = name
            }
        }
        return true
    }

    private nonisolated static func title(of playlist: Playlist) async -> String? {
        var parts = URLComponents(string: "https://open.spotify.com/oembed")!
        parts.queryItems = [URLQueryItem(name: "url", value: playlist.page)]
        guard let (data, _) = try? await URLSession.shared.data(from: parts.url!) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["title"] as? String
    }
}

struct MusicProblem: View {
    let problem: Music.Problem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action.0) { NSWorkspace.shared.open(URL(string: action.1)!) }.buttonStyle(SoftButtonStyle())
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var text: String {
        switch problem {
        case .missing: "Spotify is not on this Mac. To play music, install Spotify and sign in to it."
        case .blocked: "Tymbloc is not allowed to control Spotify. Turn on Spotify under Tymbloc in Automation."
        case .silent: "Spotify did not start playing. Open it and check that you are signed in."
        }
    }

    private var action: (String, String) {
        switch problem {
        case .missing: ("Get Spotify", "https://www.spotify.com/download/mac/")
        case .blocked: ("Open System Settings", "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
        case .silent: ("Open Spotify", "spotify:")
        }
    }
}

struct SpotifyLogo: View {
    private static let image = NSImage(data: Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path fill="#1ED760" d="M12 0C5.4 0 0 5.4 0 12s5.4 12 12 12 12-5.4 12-12S18.66 0 12 0zm5.521 17.34c-.24.359-.66.48-1.021.24-2.82-1.74-6.36-2.101-10.561-1.141-.418.122-.779-.179-.899-.539-.12-.421.18-.78.54-.9 4.56-1.021 8.52-.6 11.64 1.32.42.18.479.659.301 1.02zm1.44-3.3c-.301.42-.841.6-1.262.3-3.239-1.98-8.159-2.58-11.939-1.38-.479.12-1.02-.12-1.14-.6-.12-.48.12-1.021.6-1.141C9.6 9.9 15 10.561 18.72 12.84c.361.181.54.78.241 1.2zm.12-3.36C15.24 8.4 8.82 8.16 5.16 9.301c-.6.179-1.2-.181-1.38-.721-.18-.601.18-1.2.72-1.381 4.26-1.26 11.28-1.02 15.721 1.621.539.3.719 1.02.419 1.56-.299.421-1.02.599-1.559.3z"/></svg>
        """.utf8)) ?? NSImage()

    var body: some View { Image(nsImage: Self.image).resizable().frame(width: 18, height: 18).accessibilityHidden(true) }
}

struct MusicRow: View {
    @Environment(Store.self) private var store
    @Environment(Music.self) private var music
    @Environment(\.actions) private var actions
    @AppStorage("settingsPage") private var page = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SpotifyLogo()
                if let chosen = store.plan.preferences.music {
                    Menu {
                        Picker("Playlist", selection: Binding(get: { chosen.id }, set: music.choose)) {
                            ForEach(store.plan.preferences.playlists) { Text($0.name).tag($0.id) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        Divider()
                        Button("Edit Playlists…", action: edit)
                    } label: {
                        Text(chosen.name).lineLimit(1)
                    }
                    .menuStyle(.borderlessButton)
                    .help(music.isPlaying ? music.track ?? chosen.name : chosen.name)
                    .accessibilityLabel("Playlist, \(chosen.name)")
                    Spacer(minLength: 0)
                    if music.isStarting {
                        ProgressView().controlSize(.small).frame(width: 26, height: 26)
                    } else {
                        small(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause the music" : "Play the music", music.toggle)
                    }
                    small("forward.end.fill", "Next song", music.skip).disabled(!music.isPlaying)
                } else {
                    Button("Add a Spotify playlist", action: edit).buttonStyle(.plain).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 26)
            if let problem = music.problem { MusicProblem(problem: problem) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 9))
    }

    private func small(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }.buttonStyle(IconButtonStyle(size: 26)).help(name).accessibilityLabel(name)
    }

    private func edit() {
        page = SettingsView.Page.music.rawValue
        actions.openSettings()
    }
}

struct MusicSettings: View {
    @Environment(Store.self) private var store
    @Environment(Music.self) private var music
    @State private var link = ""
    @State private var isWrong = false

    var body: some View {
        Form {
            if !Music.isInstalled { Section { MusicProblem(problem: .missing) } }
            Section("Spotify playlists") {
                ForEach(store.plan.preferences.playlists) { item in
                    HStack(spacing: 10) {
                        Image(systemName: "music.note.list").foregroundStyle(.secondary)
                        TextField("Name", text: Binding(
                            get: { store.plan.preferences.playlists.first { $0.id == item.id }?.name ?? item.name },
                            set: { name in
                                store.change {
                                    guard let i = $0.preferences.playlists.firstIndex(where: { $0.id == item.id }) else { return }
                                    $0.preferences.playlists[i].name = name
                                }
                            }
                        ))
                        .labelsHidden()
                        Button { store.change { $0.preferences.playlists.removeAll { $0.id == item.id } } } label: {
                            Image(systemName: "minus.circle").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(item.name)")
                    }
                }
                HStack {
                    TextField("Playlist link", text: $link, prompt: Text("https://open.spotify.com/playlist/...")).labelsHidden().onSubmit(add)
                    Button("Add", action: add).disabled(link.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if isWrong {
                    Text("That is not a Spotify playlist link.").foregroundStyle(.red)
                }
                Text("In Spotify, open the playlist, then choose Share and Copy link to playlist. Album links work too.").foregroundStyle(.secondary)
            }
            Section {
                Toggle("Play music while I focus", isOn: Binding(
                    get: { store.plan.preferences.playsWithFocus }, set: { on in store.change { $0.preferences.playsWithFocus = on } }))
                Text("It starts with the focus timer and pauses on breaks. Spotify must be installed and signed in on this Mac. The first time, macOS asks if Tymbloc can control it.")
                    .foregroundStyle(.secondary)
            }
            if let problem = music.problem, problem != .missing { Section { MusicProblem(problem: problem) } }
        }
        .formStyle(.grouped)
    }

    private func add() {
        isWrong = !music.add(link)
        if !isWrong { link = "" }
    }
}
