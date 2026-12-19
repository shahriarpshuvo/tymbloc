import FluidAudio
import Foundation

struct VoiceClip: Codable, Hashable {
    let voice: String
    let text: String
    let file: URL
}

enum VoiceHelper {
    static let models = URL.applicationSupportDirectory.appending(path: "Tymbloc/Voice")

    static let pronunciations = [
        "Fajr": "fˈʌʤəɹ",
        "Dhuhr": "zˈuhəɹ",
        "Asr": "ˈʌsəɹ",
        "Maghrib": "mˈɑɡɹɪb",
        "Esha": "ˈiʃə",
        "Isha": "ˈiʃə",
        "SaaS": "sˈæs",
    ]

    static func run() async {
        do {
            let clips = try JSONDecoder().decode([VoiceClip].self, from: FileHandle.standardInput.readToEnd() ?? Data())
            try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
            let manager = KokoroAneManager(directory: models)
            await manager.setEnglishCustomLexicon(pronunciations)
            try await manager.initialize()
            for clip in clips {
                try await manager.synthesize(text: clip.text, voice: clip.voice, speed: 0.95)
                    .write(to: clip.file, options: .atomic)
            }
            exit(0)
        } catch {
            FileHandle.standardError.write(Data(error.localizedDescription.utf8))
            exit(1)
        }
    }
}
