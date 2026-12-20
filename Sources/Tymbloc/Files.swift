import AppKit
import AVFoundation
import Observation
import TymblocCore
import UniformTypeIdentifiers

@MainActor @Observable
final class Recorder: NSObject, AVAudioPlayerDelegate {
    private(set) var isRecording = false
    private(set) var began = Date()
    private(set) var playing: String?
    private(set) var problem: String?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var day: Day?

    init(store: Store) { self.store = store }

    func start(on day: Day) {
        problem = nil
        self.day = day
        Task {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                problem = "Allow the microphone for Tymbloc in System Settings, Privacy and Security."
                return
            }
            let name = UUID().uuidString + ".m4a"
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
                                           AVEncoderBitRateKey: 64_000]
            do {
                let recorder = try AVAudioRecorder(url: store.attachment(name), settings: settings)
                guard recorder.record() else { throw ToolProblem("The microphone could not start.") }
                self.recorder = recorder
                began = Date()
                isRecording = true
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    func stop() {
        guard let recorder else { return }
        let seconds = Int(recorder.currentTime.rounded())
        recorder.stop()
        self.recorder = nil
        isRecording = false
        var entry = Entry(.note, "Voice note", at: began)
        entry.file = recorder.url.lastPathComponent
        entry.seconds = max(1, seconds)
        store.addToJournal(entry, on: day)
    }

    func play(_ name: String) {
        if playing == name {
            player?.stop()
            playing = nil
            return
        }
        player?.stop()
        problem = nil
        do {
            let player = try AVAudioPlayer(contentsOf: store.attachment(name))
            player.delegate = self
            player.play()
            self.player = player
            playing = name
        } catch {
            playing = nil
            problem = "This recording is not on this Mac yet. It appears after the next sync."
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playing = nil }
    }
}

extension Entry {
    var fileKind: UTType? { file.flatMap { UTType(filenameExtension: ($0 as NSString).pathExtension) } }
    var isAudio: Bool { fileKind?.conforms(to: .audio) ?? false }
    var isImage: Bool { fileKind?.conforms(to: .image) ?? false }
}

extension Store {
    var attachments: URL { folder.appending(path: "Attachments") }

    func attachment(_ name: String) -> URL {
        try? FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        return attachments.appending(path: (name as NSString).lastPathComponent)
    }

    func addToJournal(_ entry: Entry, on day: Day? = nil) {
        let day = day ?? today
        change { $0.setLog($0.journal(on: day) + [entry], on: day, Plan.journal) }
    }

    func attach(_ files: [URL], on day: Day? = nil) -> String? {
        var failed: [String] = []
        for source in files {
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            let name = UUID().uuidString + (source.pathExtension.isEmpty ? "" : "." + source.pathExtension.lowercased())
            let size = (try? source.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]))
            guard size?.isDirectory != true, (size?.fileSize ?? 0) <= 100_000_000 else {
                failed.append("\(source.lastPathComponent) is a folder or larger than 100 MB")
                continue
            }
            do {
                try FileManager.default.copyItem(at: source, to: attachment(name))
                var entry = Entry(.note, source.lastPathComponent)
                entry.file = name
                addToJournal(entry, on: day)
            } catch {
                failed.append("\(source.lastPathComponent) could not be added")
            }
        }
        return failed.isEmpty ? nil : failed.joined(separator: ". ") + "."
    }
}
