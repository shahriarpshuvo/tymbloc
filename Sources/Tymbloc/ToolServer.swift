import AppKit
import Foundation

enum ToolSocket {
    static func path(_ folder: URL) -> String { folder.appending(path: "tymbloc.sock").path }

    static func withAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    static func connect(_ path: String) -> Int32? {
        let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        if socket >= 0, withAddress(path, { Darwin.connect(socket, $0, $1) }) == 0 { return socket }
        close(socket)
        return nil
    }
}

final class ToolServer {
    private let handle: @MainActor (Data) -> Data?

    init(folder: URL, handle: @escaping @MainActor (Data) -> Data?) {
        self.handle = handle
        let path = ToolSocket.path(folder)
        signal(SIGPIPE, SIG_IGN)
        unlink(path)
        let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        let mask = umask(0o077)
        let bound = ToolSocket.withAddress(path) { bind(socket, $0, $1) }
        umask(mask)
        guard socket >= 0, bound == 0, listen(socket, 8) == 0 else { return }
        Thread.detachNewThread { [self] in
            while true {
                let client = accept(socket, nil, nil)
                if client < 0 { if errno == EINTR { continue } else { return } }
                Thread.detachNewThread { self.serve(client) }
            }
        }
    }

    private func serve(_ client: Int32) {
        let file = FileHandle(fileDescriptor: client, closeOnDealloc: true)
        var buffer = Data()
        while true {
            let chunk = file.availableData
            if chunk.isEmpty { return }
            buffer.append(chunk)
            while let end = buffer.firstIndex(of: 10) {
                let line = Data(buffer[buffer.startIndex..<end])
                buffer = Data(buffer[buffer.index(after: end)...])
                if line.isEmpty { continue }
                let reply = DispatchQueue.main.sync { MainActor.assumeIsolated { self.handle(line) } }
                if let reply, (try? file.write(contentsOf: reply + [10])) == nil { return }
            }
        }
    }
}

@MainActor
func answerMCP(_ line: Data, _ toolbox: Toolbox) -> Data? {
    func reply(_ id: Any, _ key: String, _ value: Any) -> Data? {
        try? JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, key: value], options: .withoutEscapingSlashes)
    }
    guard let request = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
        return reply(NSNull(), "error", ["code": -32700, "message": "That is not valid JSON."])
    }
    guard let id = request["id"], let method = request["method"] as? String else { return nil }
    let params = request["params"] as? [String: Any] ?? [:]
    switch method {
    case "initialize":
        return reply(id, "result", [
            "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
            "capabilities": ["tools": [String: Any]()],
            "serverInfo": ["name": "tymbloc", "version": "1.0.0"],
            "instructions": "Tymbloc is the user's personal time block planner. Call get_day before planning so tasks go into real blocks.",
        ] as [String: Any])
    case "ping":
        return reply(id, "result", [String: Any]())
    case "tools/list":
        return reply(id, "result", ["tools": Toolbox.tools.map {
            ["name": $0["name"]!, "description": $0["description"]!, "inputSchema": $0["input_schema"]!]
        }])
    case "tools/call":
        do {
            let text = try toolbox.call(params["name"] as? String ?? "", params["arguments"] as? [String: Any] ?? [:])
            return reply(id, "result", ["content": [["type": "text", "text": text]]])
        } catch {
            return reply(id, "result", ["content": [["type": "text", "text": error.localizedDescription]], "isError": true] as [String: Any])
        }
    default:
        return reply(id, "error", ["code": -32601, "message": "Unknown method \(method)."])
    }
}

enum ToolBridge {
    static func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        let folder = ProcessInfo.processInfo.environment["TYMBLOC_DATA"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Tymbloc")
        let path = ToolSocket.path(folder)
        var socket = ToolSocket.connect(path)
        if socket == nil {
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-g", Bundle.main.bundlePath]
            try? open.run()
            for _ in 0..<75 where socket == nil {
                usleep(200_000)
                socket = ToolSocket.connect(path)
            }
        }
        guard let socket else {
            FileHandle.standardError.write(Data("Tymbloc is not running and could not be opened.\n".utf8))
            exit(1)
        }
        Thread.detachNewThread {
            pump(from: STDIN_FILENO, to: socket)
            shutdown(socket, SHUT_WR)
        }
        pump(from: socket, to: STDOUT_FILENO)
        exit(0)
    }

    private static func pump(from source: Int32, to target: Int32) {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = read(source, &buffer, buffer.count)
            if count <= 0 { return }
            var sent = 0
            while sent < count {
                let written = buffer[sent..<count].withUnsafeBytes { write(target, $0.baseAddress, $0.count) }
                if written <= 0 { return }
                sent += written
            }
        }
    }
}
