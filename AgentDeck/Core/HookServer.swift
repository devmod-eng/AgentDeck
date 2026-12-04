import Foundation
import Network

struct HookRequest: Sendable {
    let headers: [String: String]   // lowercased keys
    let body: Data
}

/// Something that can answer a hook request (an HTTP connection, or a fake in tests).
protocol HookReplying: AnyObject, Sendable {
    func respond(_ body: Data?, status: String)
    func onClose(_ handler: @escaping @Sendable () -> Void)
}

extension HookReplying {
    func respond(_ body: Data?) { respond(body, status: "200 OK") }
}

/// One held HTTP connection. `respond` may be called once; later calls are ignored.
final class HookResponder: HookReplying, @unchecked Sendable {
    private let connection: NWConnection
    private let lock = NSLock()
    private var finished = false
    private var closeHandler: (@Sendable () -> Void)?

    init(connection: NWConnection) { self.connection = connection }

    var isFinished: Bool { lock.withLock { finished } }

    /// Called if the hook process goes away (e.g. user pressed Esc / Ctrl-C in Claude).
    func onClose(_ handler: @escaping @Sendable () -> Void) {
        lock.withLock { closeHandler = handler }
    }

    func respond(_ body: Data?, status: String) {
        let shouldSend: Bool = lock.withLock {
            if finished { return false }
            finished = true
            closeHandler = nil
            return true
        }
        guard shouldSend else { return }
        let payload = body ?? Data()
        var head = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\n"
        head += "Content-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + payload, completion: .contentProcessed { [connection] _ in
            connection.cancel()
        })
    }

    fileprivate func peerClosed() {
        let handler: (@Sendable () -> Void)? = lock.withLock {
            if finished { return nil }
            finished = true
            defer { closeHandler = nil }
            return closeHandler
        }
        connection.cancel()
        handler?()
    }
}

/// Minimal HTTP/1.1 server bound to 127.0.0.1, accepting `POST /hook` with a shared token.
final class HookServer: @unchecked Sendable {
    private let port: UInt16
    private let token: String
    private let queue = DispatchQueue(label: "agentdeck.hookserver")
    private var listener: NWListener?
    private let handler: @Sendable (HookRequest, HookResponder) -> Void

    init(port: UInt16, token: String, handler: @escaping @Sendable (HookRequest, HookResponder) -> Void) {
        self.port = port
        self.token = token
        self.handler = handler
    }

    func start() throws {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        listener.stateUpdateHandler = { state in
            if case .failed(let err) = state { NSLog("AgentDeck: listener failed: \(err)") }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() { listener?.cancel() }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        read(conn, buffer: Data())
    }

    private func read(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if buf.count > 8 << 20 { conn.cancel(); return }

            if let request = Self.parse(buf) {
                self.dispatch(request, on: conn)
            } else if isComplete || error != nil {
                conn.cancel()
            } else {
                self.read(conn, buffer: buf)
            }
        }
    }

    private func dispatch(_ parsed: (method: String, path: String, request: HookRequest), on conn: NWConnection) {
        let responder = HookResponder(connection: conn)
        guard parsed.method == "POST", parsed.path == "/hook" else {
            responder.respond(nil, status: "404 Not Found"); return
        }
        guard parsed.request.headers["x-agentdeck-token"] == token else {
            responder.respond(nil, status: "401 Unauthorized"); return
        }
        // Watch for the client hanging up while we hold the request.
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, isComplete, error in
            if isComplete || error != nil { responder.peerClosed() }
        }
        handler(parsed.request, responder)
    }

    /// Returns a request once headers and the full Content-Length body have arrived.
    static func parse(_ data: Data) -> (method: String, path: String, request: HookRequest)? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let head = String(data: data[data.startIndex..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            headers[key] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard data.count - bodyStart >= length else { return nil }
        let body = data.subdata(in: bodyStart..<(bodyStart + length))
        return (String(requestLine[0]), String(requestLine[1]), HookRequest(headers: headers, body: body))
    }
}
