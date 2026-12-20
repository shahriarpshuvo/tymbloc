import AVFoundation
import CryptoKit
import Observation
import TymblocCore

@MainActor @Observable
final class Voice {
    enum Status: Equatable {
        case preparing, ready, failed(String)
    }

    static let choices: [(id: String, name: String)] = [
        ("af_heart", "Heart, warm American"),
        ("bm_george", "George, steady British"),
    ]
    static let sample = "In 5 minutes, it's time for deep work."

    static let breakDone = "Break is over. Ready for the next one?"
    static func focusDone(_ minutes: Int) -> String {
        minutes > 0 ? "Focus done. Take a \(minutes) minute break." : "Focus done."
    }

    private(set) var status = Status.ready
    private(set) var isLoadingPreview = false

    @ObservationIgnored private let store: Store
    @ObservationIgnored private let folder = URL.cachesDirectory.appending(path: "dev.shuvo.tymbloc/clips")
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var rendering: Task<Void, Never>?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private let fallback = AVSpeechSynthesizer()
    @ObservationIgnored private var lastFailure: Date?

    init(store: Store) {
        self.store = store
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        removeOldClips()
    }

    var selected: String {
        let saved = store.plan.preferences.voice
        return Self.choices.first { $0.id == saved }?.id ?? Self.choices[0].id
    }

    func say(_ text: String) {
        let clip = clip(text)
        let previous = queue
        queue = Task {
            await previous?.value
            if !exists(clip) { await waitForRender(clip) }
            if Task.isCancelled { return }
            await play(clip)
        }
    }

    func preview(_ text: String) {
        stop()
        isLoadingPreview = !exists(clip(text))
        say(text)
        Task {
            await queue?.value
            isLoadingPreview = false
        }
    }

    func stop() {
        queue?.cancel()
        queue = nil
        player?.stop()
        fallback.stopSpeaking(at: .immediate)
    }

    func prepare(retry: Bool = false) {
        guard store.plan.preferences.speaks else { return }
        if retry { lastFailure = nil }
        let plan = store.plan
        let texts = [store.today, store.today.adding(1)]
            .flatMap(plan.slots)
            .flatMap { slot in plan.preferences.alerts.map { plan.speech(slot, minutes: $0) } }
            + plan.nudges(after: Date(), through: Date().addingTimeInterval(86_400)).map(\.speech)
            + [Self.breakDone, Self.focusDone(plan.preferences.breakMinutes)]
        let samples = Self.choices.map { clip(Self.sample, voice: $0.id) }
        render((texts.map { clip($0) } + samples).filter { !exists($0) })
    }

    private func clip(_ text: String, voice: String? = nil) -> VoiceClip {
        let voice = voice ?? selected
        let hash = SHA256.hash(data: Data("\(voice)|\(text)".utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return VoiceClip(voice: voice, text: text, file: folder.appending(path: "\(hash).wav"))
    }

    private func exists(_ clip: VoiceClip) -> Bool {
        FileManager.default.fileExists(atPath: clip.file.path)
    }

    private func waitForRender(_ clip: VoiceClip) async {
        if rendering == nil {
            lastFailure = nil
            render([clip])
        }
        let deadline = Date().addingTimeInterval(8)
        while !exists(clip), Date() < deadline, !Task.isCancelled {
            if rendering == nil {
                if lastFailure != nil { return }
                render([clip])
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func render(_ clips: [VoiceClip]) {
        let coolingDown = lastFailure.map { Date().timeIntervalSince($0) < 600 } ?? false
        guard !clips.isEmpty, rendering == nil, !coolingDown else { return }
        status = .preparing
        var seen = Set<VoiceClip>()
        let unique = clips.filter { seen.insert($0).inserted }
        rendering = Task {
            let problem = await Self.launch(unique)
            rendering = nil
            lastFailure = problem == nil ? nil : Date()
            status = problem.map(Status.failed) ?? .ready
        }
    }

    private nonisolated static func launch(_ clips: [VoiceClip]) async -> String? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async {
                do {
                    let process = Process(), input = Pipe(), errors = Pipe()
                    process.executableURL = Bundle.main.executableURL
                    process.arguments = ["--render-voice"]
                    process.standardInput = input
                    process.standardOutput = FileHandle.nullDevice
                    process.standardError = errors
                    try process.run()
                    try input.fileHandleForWriting.write(contentsOf: JSONEncoder().encode(clips))
                    try input.fileHandleForWriting.close()
                    let output = errors.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    if process.terminationReason == .exit && process.terminationStatus == 0 {
                        done.resume(returning: nil)
                    } else {
                        let text = String(decoding: output, as: UTF8.self).split(separator: "\n").last.map(String.init)
                        done.resume(returning: text ?? "The voice stopped unexpectedly.")
                    }
                } catch {
                    done.resume(returning: error.localizedDescription)
                }
            }
        }
    }

    private func play(_ clip: VoiceClip) async {
        let volume = Float(store.plan.preferences.volume)
        if exists(clip), let player = try? AVAudioPlayer(contentsOf: clip.file) {
            self.player = player
            player.volume = volume
            player.play()
            while player.isPlaying, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)) }
            return
        }
        let utterance = AVSpeechUtterance(string: clip.text)
        utterance.volume = volume
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        fallback.speak(utterance)
        while fallback.isSpeaking, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)) }
    }

    private func removeOldClips() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let date, Date().timeIntervalSince(date) > 30 * 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }
}
