import Foundation
import Observation
import Security
import TymblocCore

enum KeyStore {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "dev.shuvo.tymbloc", kSecAttrAccount: "claude-api-key",
    ]

    static func read() -> String? {
        var item: CFTypeRef?
        let all = query.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(all as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func write(_ key: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let key else { return true }
        return SecItemAdd(query.merging([kSecValueData: Data(key.utf8)]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}

@MainActor @Observable
final class Assistant {
    struct Entry: Identifiable {
        enum Role { case user, assistant, action, problem }
        let id = UUID()
        let role: Role
        let text: String
    }

    private(set) var entries: [Entry] = []
    private(set) var isWorking = false
    private(set) var hasKey: Bool

    @ObservationIgnored private let store: Store
    @ObservationIgnored private let toolbox: Toolbox
    @ObservationIgnored private var history: [[String: Any]] = []
    @ObservationIgnored private var key: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    private static let instructions = """
    You are the assistant inside Tymbloc, a personal time block planner for one person. You turn what they type into tasks in their real time blocks.

    When they pour out a list of thoughts, split it into separate tasks. Give each a short title that starts with a verb, the project it fits, and an estimate in minutes when you can judge one. Add subtasks only when a task clearly has several steps. Plan for today unless they say otherwise, use blocks that are not over yet, and match each task to a block with the same project. Do not fill a block past its length. Put the rest in the brain dump.

    Act straight away with the tools instead of asking for permission. Every change can be undone. Ask a question only when you cannot tell what they mean. Only delete things they asked you to delete.

    Reply in one to three short plain sentences saying what you did and where it went. No markdown, no headings, no dashes used as punctuation.
    """

    init(store: Store, toolbox: Toolbox) {
        self.store = store
        self.toolbox = toolbox
        hasKey = UserDefaults.standard.bool(forKey: "hasClaudeKey")
    }

    func setKey(_ text: String?) -> Bool {
        let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = KeyStore.write(clean?.isEmpty == false ? clean : nil)
        key = saved ? clean : nil
        hasKey = saved && clean?.isEmpty == false
        UserDefaults.standard.set(hasKey, forKey: "hasClaudeKey")
        return saved
    }

    func importKey() async -> String? {
        let name = "ANTHROPIC_API_KEY"
        var found = ProcessInfo.processInfo.environment[name]
        if found?.isEmpty != false {
            found = await withCheckedContinuation { done in
                DispatchQueue.global().async {
                    let shell = Process(), output = Pipe()
                    shell.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh")
                    shell.arguments = ["-ilc", "printf '\\n%s' \"$\(name)\""]
                    shell.standardInput = FileHandle.nullDevice
                    shell.standardOutput = output
                    shell.standardError = FileHandle.nullDevice
                    guard (try? shell.run()) != nil else { return done.resume(returning: nil) }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if shell.isRunning { shell.terminate() } }
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    done.resume(returning: String(decoding: data, as: UTF8.self).split(separator: "\n").last.map(String.init))
                }
            }
        }
        guard let found, found.hasPrefix("sk-") else { return "\(name) was not found in your shell." }
        return setKey(found) ? nil : "The key could not be saved in your Keychain."
    }

    func clear() {
        stop()
        entries = []
        history = []
    }

    func stop() {
        work?.cancel()
        work = nil
        isWorking = false
    }

    func send(_ text: String) {
        guard !isWorking else { return }
        entries.append(Entry(role: .user, text: text))
        guard hasKey else {
            let lines = text.split(separator: "\n").map(String.init)
            store.edit("Add Tasks") { plan in for line in lines { _ = plan.quickAdd(line) } }
            let count = lines.count == 1 ? "1 task" : "\(lines.count) tasks"
            entries.append(Entry(role: .assistant, text: "Added \(count) to Brain Dump. Add a Claude API key in Settings to have them planned for you."))
            return
        }
        isWorking = true
        work = Task {
            let start = history
            do {
                try await run(text)
            } catch {
                history = start
                if !Task.isCancelled { entries.append(Entry(role: .problem, text: error.localizedDescription)) }
            }
            if !Task.isCancelled { isWorking = false }
        }
    }

    private func run(_ text: String) async throws {
        let day = try toolbox.call("get_day", [:])
        history.append(["role": "user", "content": [
            ["type": "text", "text": "<current_day>\(day)</current_day>"],
            ["type": "text", "text": text],
        ]])
        for _ in 0..<12 {
            let reply = try await request()
            try Task.checkCancellation()
            let content = reply["content"] as? [[String: Any]] ?? []
            let reason = reply["stop_reason"] as? String
            if reason == "refusal" { throw ToolProblem("Claude declined this request. Try wording it differently.") }
            if reason == "max_tokens" { throw ToolProblem("That was too much for one go. Try a shorter list.") }
            history.append(["role": "assistant", "content": content])
            let said = content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
                .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !said.isEmpty { entries.append(Entry(role: .assistant, text: said)) }
            let calls = content.filter { $0["type"] as? String == "tool_use" }
            if calls.isEmpty { return }
            history.append(["role": "user", "content": calls.map { call -> [String: Any] in
                let name = call["name"] as? String ?? ""
                var result: [String: Any] = ["type": "tool_result", "tool_use_id": call["id"] ?? ""]
                do {
                    result["content"] = try toolbox.call(name, call["input"] as? [String: Any] ?? [:])
                    if let label = Self.labels[name] { entries.append(Entry(role: .action, text: label)) }
                } catch {
                    result["content"] = error.localizedDescription
                    result["is_error"] = true
                }
                return result
            }])
        }
        throw ToolProblem("This took too many steps, so I stopped. What was done so far is saved.")
    }

    private static let server = ProcessInfo.processInfo.environment["ANTHROPIC_BASE_URL"].flatMap(URL.init(string:))
        ?? URL(string: "https://api.anthropic.com")!

    private static let labels = [
        "add_tasks": "Added tasks", "update_tasks": "Changed tasks", "delete_tasks": "Deleted tasks",
        "update_block": "Changed a block", "focus": "Changed the focus timer",
    ]

    private func request() async throws -> [String: Any] {
        if key == nil { key = KeyStore.read() }
        guard let key else { throw ToolProblem("The API key could not be read. Add it again in Settings.") }
        var request = URLRequest(url: Self.server.appending(path: "v1/messages"), timeoutInterval: 180)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": "claude-opus-5-5",
            "max_tokens": 16_000,
            "system": Self.instructions,
            "output_config": ["effort": "low"],
            "cache_control": ["type": "ephemeral"],
            "fallbacks": "default",
            "tools": Toolbox.tools,
            "messages": history,
        ] as [String: Any], options: [.sortedKeys, .withoutEscapingSlashes])
        for attempt in 0... {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if status == 200, let body { return body }
            if [429, 500, 502, 503, 504, 529].contains(status), attempt < 2 {
                try await Task.sleep(for: .seconds(2 * (attempt + 1)))
                continue
            }
            let detail = (body?["error"] as? [String: Any])?["message"] as? String
            switch status {
            case 401: throw ToolProblem("Claude did not accept the API key. Check it in Settings.")
            case 429: throw ToolProblem("Claude is limiting requests right now. Try again in a minute.")
            default: throw ToolProblem(detail ?? "Claude could not answer (error \(status)).")
            }
        }
        fatalError()
    }
}
