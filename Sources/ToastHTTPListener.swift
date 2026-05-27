import Foundation
import Network

/// Minimal HTTP/1.1 listener for `POST /toast` on 127.0.0.1.
/// Uses Network.framework only — no third-party HTTP libs.
final class ToastHTTPListener {
    private let port: UInt16
    private let onToast: (ToastPayload) -> Void
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "dev.mastropaolo.ClaudeToast.listener")

    init(port: UInt16, onToast: @escaping (ToastPayload) -> Void) {
        self.port = port
        self.onToast = onToast
    }

    func start() throws {
        let params = NWParameters.tcp
        // Bind to loopback only — never the wildcard interface.
        params.requiredInterfaceType = .loopback
        params.allowLocalEndpointReuse = true

        let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!)
        listener.newConnectionHandler = { [weak self] conn in
            self?.handle(conn)
        }
        listener.stateUpdateHandler = { state in
            switch state {
            case .failed(let err): NSLog("ClaudeToast: listener failed: \(err)")
            case .ready: NSLog("ClaudeToast: listener ready on \(self.port)")
            default: break
            }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connection handling

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, accumulated: Data())
    }

    private func receive(_ conn: NWConnection, accumulated: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let error = error {
                NSLog("ClaudeToast: receive error: \(error)")
                conn.cancel()
                return
            }
            var buffer = accumulated
            if let data = data, !data.isEmpty {
                buffer.append(data)
            }

            // Parse headers/body if we have at least the header terminator.
            if let parsed = self.tryParseRequest(buffer) {
                self.respond(to: parsed, on: conn)
                return
            }

            if isComplete {
                self.sendResponse(conn, status: 400, body: "bad request")
                return
            }
            // Need more data.
            self.receive(conn, accumulated: buffer)
        }
    }

    private struct ParsedRequest {
        let method: String
        let path: String
        let host: String?
        let body: Data
    }

    private func tryParseRequest(_ buffer: Data) -> ParsedRequest? {
        // Look for \r\n\r\n
        let terminator: [UInt8] = [0x0D, 0x0A, 0x0D, 0x0A]
        guard let headerEnd = buffer.range(of: Data(terminator)) else { return nil }

        let headerData = buffer.subdata(in: 0..<headerEnd.lowerBound)
        guard let headerString = String(data: headerData, encoding: .utf8) else { return nil }

        let lines = headerString.split(separator: "\r\n", omittingEmptySubsequences: false).map(String.init)
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ").map(String.init)
        guard parts.count >= 2 else { return nil }
        let method = parts[0]
        let path = parts[1]

        var host: String?
        var contentLength: Int = 0
        for line in lines.dropFirst() {
            let lower = line.lowercased()
            if lower.hasPrefix("host:") {
                host = line.dropFirst("host:".count).trimmingCharacters(in: .whitespaces)
            } else if lower.hasPrefix("content-length:") {
                let v = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                contentLength = Int(v) ?? 0
            }
        }

        let bodyStart = headerEnd.upperBound
        let availableBody = buffer.count - bodyStart
        if availableBody < contentLength { return nil } // wait for more bytes

        let body = buffer.subdata(in: bodyStart..<(bodyStart + contentLength))
        return ParsedRequest(method: method, path: path, host: host, body: body)
    }

    private func respond(to req: ParsedRequest, on conn: NWConnection) {
        // Reject foreign Host headers.
        if let host = req.host {
            // Host header may include :port — split it off.
            let hostName = host.split(separator: ":").first.map(String.init) ?? host
            let allowed: Set<String> = ["127.0.0.1", "localhost", "::1"]
            if !allowed.contains(hostName) {
                sendResponse(conn, status: 400, body: "bad host")
                return
            }
        }

        guard req.method == "POST", req.path == "/toast" else {
            sendResponse(conn, status: 404, body: "not found")
            return
        }

        do {
            let payload = try JSONDecoder().decode(ToastPayload.self, from: req.body)
            onToast(payload)
            sendResponse(conn, status: 204, body: nil)
        } catch {
            NSLog("ClaudeToast: decode error: \(error)")
            sendResponse(conn, status: 400, body: "bad json")
        }
    }

    private func sendResponse(_ conn: NWConnection, status: Int, body: String?) {
        let reason: String
        switch status {
        case 204: reason = "No Content"
        case 400: reason = "Bad Request"
        case 404: reason = "Not Found"
        default: reason = "OK"
        }
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        let bodyData = body?.data(using: .utf8) ?? Data()
        head += "Content-Length: \(bodyData.count)\r\n"
        head += "Connection: close\r\n"
        head += "Content-Type: text/plain; charset=utf-8\r\n"
        head += "\r\n"

        var packet = head.data(using: .utf8) ?? Data()
        packet.append(bodyData)

        conn.send(content: packet, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}
