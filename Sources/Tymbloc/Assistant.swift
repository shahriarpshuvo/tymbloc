import Foundation
import Observation
import Security
import TymblocCore

enum Provider: String, CaseIterable, Codable {
    case claude, openai, other

    var title: String {
        switch self {
        case .claude: "Claude"
        case .openai: "OpenAI"
        case .other: "Other"
        }
    }

    var address: String {
        switch self {
        case .claude: "https://api.anthropic.com/v1"
        case .openai: "https://api.openai.com/v1"
        case .other: UserDefaults.standard.string(forKey: "otherAddress") ?? ""
        }
    }

    var usualModel: String { self == .claude ? "claude-opus-5-5" : "" }
    var account: String { self == .claude ? "claude-api-key" : "\(rawValue)-api-key" }
}

enum KeyStore {
    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "dev.shuvo.tymbloc", kSecAttrAccount: account]
    }

    static func read(_ account: String) -> String? {
        var item: CFTypeRef?
        let all = query(account).merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(all as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func write(_ key: String?, _ account: String) -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        guard let key else { return true }
        return SecItemAdd(query(account).merging([kSecValueData: Data(key.utf8)]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}

@MainActor @Observable
final class Assistant {
    typealias Object = [String: Any]

    private struct Applied {
        let keys: Set<String>
        let before: Plan
    }

    private(set) var draft: Store?
    private(set) var brief: String?
    private(set) var problem: String?
    private(set) var asked = ""
    private var applied: Applied?
    private(set) var isWorking = false
    private(set) var provider: Provider
    private(set) var model: String
    private(set) var models: [String] = []
    private(set) var isLoadingModels = false
    private(set) var modelProblem: String?
    private(set) var hasKey = false
    var address: String {
        didSet {
            UserDefaults.standard.set(address, forKey: "otherAddress")
            clear()
        }
    }

    @ObservationIgnored private let store: Store
    @ObservationIgnored private(set) var base = Plan()
    @ObservationIgnored private var history: [Object] = []
    @ObservationIgnored private var key: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    var isReady: Bool { !model.isEmpty && (hasKey || provider == .other) && !provider.address.isEmpty }

    private static let instructions = """
    You are the assistant inside Tymbloc, a personal time block planner for one person. You turn what they type into tasks in their real time blocks.

    When they pour out a list of thoughts, split it into separate tasks. Give each a short title that starts with a verb, the project it fits, and an estimate in minutes when you can judge one. Add steps only when a task clearly has several. Plan for today unless they say otherwise, use blocks that are not over yet, and match each task to a block with the same project. Do not fill a block past its length. Put the rest in the brain dump.

    A day has blocks, blocks hold tasks, and tasks hold notes. Each day also has one Bullet Journal. Write there with add_log and block 'journal': notes, events, reminders and tasks. A reminder with a time in its text, such as 'Call home at 7 PM', is spoken aloud at that time, so use it whenever they ask to be reminded. When something should happen again, set its repeat. "Every day", "every Friday" and "monthly" mean a repeating block or task, not many copies. Add a block when they name a time, and a task when they name work to do. If adding a block shortens others, say which.

    This is not a chat. Your tools change a draft. The person sees every change as a short plan, edits it, and adds it to their day. Make the changes with the tools straight away, without asking for permission. Ask a question only when you cannot tell what they mean. Only delete things they asked you to delete. When they write again, change the draft you made.

    When the draft is ready, reply in one or two short plain sentences about the plan, such as what fits today and what does not. Do not list the changes, because they see them. If they only asked a question, answer it briefly. No markdown, no headings, no dashes used as punctuation.
    """

    init(store: Store) {
        self.store = store
        let saved = Provider(rawValue: UserDefaults.standard.string(forKey: "provider") ?? "") ?? .claude
        provider = saved
        address = UserDefaults.standard.string(forKey: "otherAddress") ?? ""
        model = UserDefaults.standard.string(forKey: "model-\(saved.rawValue)") ?? saved.usualModel
        hasKey = UserDefaults.standard.bool(forKey: "hasKey-\(saved.rawValue)")
            || (saved == .claude && UserDefaults.standard.bool(forKey: "hasClaudeKey"))
    }

    func choose(_ provider: Provider) {
        guard provider != self.provider else { return }
        clear()
        self.provider = provider
        UserDefaults.standard.set(provider.rawValue, forKey: "provider")
        model = UserDefaults.standard.string(forKey: "model-\(provider.rawValue)") ?? provider.usualModel
        hasKey = UserDefaults.standard.bool(forKey: "hasKey-\(provider.rawValue)")
        key = nil
        models = []
        modelProblem = nil
    }

    func choose(model: String) {
        clear()
        self.model = model
        UserDefaults.standard.set(model, forKey: "model-\(provider.rawValue)")
    }

    func setKey(_ text: String?) -> Bool {
        let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = clean?.isEmpty == false ? clean : nil
        guard KeyStore.write(new, provider.account) else { return false }
        key = new
        hasKey = new != nil
        UserDefaults.standard.set(hasKey, forKey: "hasKey-\(provider.rawValue)")
        models = []
        if hasKey { Task { await loadModels() } }
        return true
    }

    func loadModels() async {
        guard !isLoadingModels else { return }
        isLoadingModels = true
        modelProblem = nil
        defer { isLoadingModels = false }
        do {
            let path = provider == .claude ? "models?limit=100" : "models"
            let body = try await fetch(path, nil)
            let ids = (body["data"] as? [Object] ?? []).compactMap { $0["id"] as? String }
            models = provider == .claude ? ids : ids.sorted()
            if ids.isEmpty { modelProblem = "The service sent no models. Type the model name yourself." }
        } catch {
            modelProblem = error.localizedDescription
        }
    }

    func clear() {
        stop()
        draft = nil
        brief = nil
        problem = nil
        applied = nil
        history = []
    }

    var changes: [Change] { draft.map { base.changes(to: $0.plan) } ?? [] }
    var canUndo: Bool { applied != nil }

    func drop(_ change: Change) {
        guard let draft else { return }
        draft.take(change.keys, from: base)
        if changes.isEmpty { clear() }
    }

    func apply() {
        guard let draft, !isWorking else { return }
        let keys = changes.reduce(into: Set<String>()) { $0.formUnion($1.keys) }, count = changes.count, before = store.plan
        store.take(keys, from: draft.plan)
        clear()
        applied = Applied(keys: keys, before: before)
        brief = count == 1 ? "Added to your day." : "All \(count) changes are in your day."
    }

    func undo() {
        guard let applied else { return }
        store.take(applied.keys, from: applied.before)
        clear()
        brief = "Undone."
    }

    func stop() {
        work?.cancel()
        work = nil
        isWorking = false
    }

    func send(_ text: String) {
        guard !isWorking else { return }
        if applied != nil || !isReady { clear() }
        guard isReady else {
            let before = store.plan, lines = text.split(separator: "\n").map(String.init)
            store.change { plan in for line in lines { _ = plan.quickAdd(line) } }
            applied = Applied(keys: before.changes(to: store.plan).reduce(into: []) { $0.formUnion($1.keys) }, before: before)
            brief = "Added \(lines.count == 1 ? "1 task" : "\(lines.count) tasks") to Brain Dump."
            return
        }
        asked = text
        problem = nil
        brief = nil
        if changes.isEmpty {
            base = store.plan
            draft = Store(draftOf: store.plan)
        }
        isWorking = true
        work = Task {
            let start = history
            do {
                try await run(text)
            } catch {
                if Task.isCancelled { return }
                problem = error.localizedDescription
                history = start
            }
            if Task.isCancelled { return }
            isWorking = false
        }
    }

    private struct Call {
        let id: String
        let name: String
        let input: Object
    }

    private func run(_ text: String) async throws {
        guard let draft else { return }
        let toolbox = Toolbox(store: draft)
        let day = "<current_day>\(try toolbox.call("get_day", [:]))</current_day>"
        history.append(provider == .claude
            ? ["role": "user", "content": [["type": "text", "text": day], ["type": "text", "text": text]]]
            : ["role": "user", "content": day + "\n\n" + text])
        for _ in 0..<12 {
            let (said, calls) = try await (provider == .claude ? askClaude() : askOpenAI())
            try Task.checkCancellation()
            let clean = said.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { brief = clean }
            if calls.isEmpty { return }
            let results = calls.map { call -> (id: String, text: String, failed: Bool) in
                do {
                    return (call.id, try toolbox.call(call.name, call.input), false)
                } catch {
                    return (call.id, error.localizedDescription, true)
                }
            }
            if provider == .claude {
                history.append(["role": "user", "content": results.map { result -> Object in
                    var block: Object = ["type": "tool_result", "tool_use_id": result.id, "content": result.text]
                    if result.failed { block["is_error"] = true }
                    return block
                }])
            } else {
                history += results.map { ["role": "tool", "tool_call_id": $0.id, "content": $0.failed ? "Error: \($0.text)" : $0.text] }
            }
        }
        throw ToolProblem("This took too many steps, so I stopped. Check the plan so far.")
    }

    private static let tools = Toolbox.tools.filter { $0["name"] as? String != "focus" }

    private func askClaude() async throws -> (String, [Call]) {
        let reply = try await fetch("messages", [
            "model": model, "max_tokens": 16_000, "system": Self.instructions,
            "cache_control": ["type": "ephemeral"], "tools": Self.tools, "messages": history,
        ].merging(model == Provider.claude.usualModel ? ["output_config": ["effort": "low"], "fallbacks": "default"] : [:]) { $1 })
        let content = reply["content"] as? [Object] ?? []
        switch reply["stop_reason"] as? String {
        case "refusal": throw ToolProblem("Claude declined this request. Try wording it differently.")
        case "max_tokens": throw ToolProblem("That was too much for one go. Try a shorter list.")
        default: break
        }
        history.append(["role": "assistant", "content": content])
        let text = content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
        let calls = content.filter { $0["type"] as? String == "tool_use" }.map {
            Call(id: $0["id"] as? String ?? "", name: $0["name"] as? String ?? "", input: $0["input"] as? Object ?? [:])
        }
        return (text, calls)
    }

    private func askOpenAI() async throws -> (String, [Call]) {
        let tools = Self.tools.map { tool -> Object in
            ["type": "function", "function": ["name": tool["name"]!, "description": tool["description"]!, "parameters": tool["input_schema"]!]]
        }
        let reply = try await fetch("chat/completions", [
            "model": model, "tools": tools, "messages": [["role": "system", "content": Self.instructions]] + history,
        ])
        guard let choice = (reply["choices"] as? [Object])?.first, var message = choice["message"] as? Object else {
            throw ToolProblem("The service sent a reply Tymbloc could not read.")
        }
        if choice["finish_reason"] as? String == "length" { throw ToolProblem("That was too much for one go. Try a shorter list.") }
        if let refusal = message["refusal"] as? String, !refusal.isEmpty { throw ToolProblem(refusal) }
        message = message.filter { ["role", "content", "tool_calls"].contains($0.key) }
        message["role"] = "assistant"
        if message["content"] == nil { message["content"] = NSNull() }
        if (message["tool_calls"] as? [Any])?.isEmpty != false { message["tool_calls"] = nil }
        history.append(message)
        let calls = (message["tool_calls"] as? [Object] ?? []).map { call -> Call in
            let function = call["function"] as? Object ?? [:]
            let input = (function["arguments"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? Object }
            return Call(id: call["id"] as? String ?? "", name: function["name"] as? String ?? "", input: input ?? [:])
        }
        return (message["content"] as? String ?? "", calls)
    }

    private func fetch(_ path: String, _ body: Object?) async throws -> Object {
        if key == nil, hasKey { key = KeyStore.read(provider.account) }
        guard key != nil || provider == .other else { throw ToolProblem("The API key could not be read. Add it again in Settings.") }
        var base = provider.address.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: "\(base)/\(path)"), let host = url.host(), !host.isEmpty else { throw ToolProblem("The service address is not valid.") }
        let isLocal = ["localhost", "127.0.0.1", "::1"].contains(host) || host.hasSuffix(".local")
        guard url.scheme == "https" || isLocal else { throw ToolProblem("The service address must start with https.") }
        var request = URLRequest(url: url, timeoutInterval: 180)
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        if provider == .claude {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        } else if let key {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")
        }
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        }
        let name = provider == .other ? "The service" : provider.title
        for attempt in 0... {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let reply = try? JSONSerialization.jsonObject(with: data) as? Object
            if status == 200, let reply { return reply }
            if [429, 500, 502, 503, 504, 529].contains(status), attempt < 2 {
                try await Task.sleep(for: .seconds(2 * (attempt + 1)))
                continue
            }
            let detail = (reply?["error"] as? Object)?["message"] as? String
            switch status {
            case 401: throw ToolProblem("\(name) did not accept the API key. Check it in Settings.")
            case 429: throw ToolProblem(detail ?? "\(name) is limiting requests right now. Try again in a minute.")
            default: throw ToolProblem(detail ?? "\(name) could not answer (error \(status)).")
            }
        }
        fatalError()
    }
}
