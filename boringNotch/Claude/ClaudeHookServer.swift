//
//  ClaudeHookServer.swift
//  boringNotch
//
//  A tiny HTTP endpoint on 127.0.0.1 that receives Claude Code hook events.
//  It only does work when an event arrives.
//

import Foundation
import Network

final class ClaudeHookServer: @unchecked Sendable {
    static let defaultPort: UInt16 = 48127
    /// Written by scripts/claude-hooks.py; holds the header line "X-Notch-Token: <secret>".
    static let tokenFile: URL = {
        // NSHomeDirectory() points into the sandbox container, so ask for the real home folder.
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent(".config/mauro-notch/header")
    }()

    private static let maxHeader = 16 * 1024
    private static let maxBody = 8 * 1024 * 1024

    // All mutable state is confined to this queue.
    private let queue = DispatchQueue(label: "ClaudeHookServer", qos: .utility)
    private var listener: NWListener?
    private var token = ""
    private var running = false
    private let port: UInt16
    private let onEvent: @Sendable (ClaudeHookEvent) -> Void
    private let onStatus: @Sendable (Bool) -> Void

    init(
        port: UInt16 = ClaudeHookServer.defaultPort,
        onEvent: @escaping @Sendable (ClaudeHookEvent) -> Void,
        onStatus: @escaping @Sendable (Bool) -> Void
    ) {
        self.port = port
        self.onEvent = onEvent
        self.onStatus = onStatus
    }

    static func readToken(from file: URL = tokenFile) -> String? {
        guard let line = try? String(contentsOf: file, encoding: .utf8),
              let colon = line.firstIndex(of: ":") else { return nil }
        let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.count >= 16 ? value : nil
    }

    func start() {
        queue.async {
            guard !self.running else { return }
            self.running = true
            self.listen()
        }
    }

    func stop() {
        queue.async {
            self.running = false
            self.listener?.cancel()
            self.listener = nil
            self.onStatus(false)
        }
    }

    private func listen() {
        guard running, let token = Self.readToken(), let nwPort = NWEndpoint.Port(rawValue: port) else {
            onStatus(false)
            return
        }
        self.token = token

        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: nwPort)
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else {
            retry()
            return
        }
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.onStatus(true)
            case .failed:
                self?.listener?.cancel()
                self?.retry()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener.start(queue: queue)
        self.listener = listener
    }

    private func retry() {
        listener = nil
        onStatus(false)
        queue.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.running, self.listener == nil else { return }
            self.listen()
        }
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        // Never keep a stalled client around.
        queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, ended, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }

            switch Self.parse(buffer, token: self.token) {
            case .incomplete:
                if ended || error != nil {
                    connection.cancel()
                } else {
                    self.receive(on: connection, buffer: buffer)
                }
            case .rejected(let status):
                self.respond(status, on: connection)
            case .accepted(let body, let context):
                // Answer first: a hook should never wait for the notch.
                self.respond("204 No Content", on: connection)
                if var event = try? JSONDecoder().decode(ClaudeHookEvent.self, from: body) {
                    event.project = context.project
                    event.projectDir = context.directory
                    event.hostApp = context.app
                    self.onEvent(event)
                }
            }
        }
    }

    private func respond(_ status: String, on connection: NWConnection) {
        let response = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(
            content: Data(response.utf8), contentContext: .finalMessage, isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() })
    }

    // MARK: - Parsing

    enum ParseResult: Equatable {
        case incomplete
        case rejected(String)
        case accepted(body: Data, context: Context)
    }

    /// Details the hook command adds as headers, because they are not in the payload.
    struct Context: Equatable {
        var project: String?
        var directory: String?
        /// Bundle id of the app the session runs in, e.g. com.microsoft.VSCode.
        var app: String?
    }

    static func parse(_ data: Data, token: String) -> ParseResult {
        guard let separator = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHeader ? .rejected("431 Request Header Fields Too Large") : .incomplete
        }
        let lines = String(decoding: data[data.startIndex..<separator.lowerBound], as: UTF8.self)
            .components(separatedBy: "\r\n")
        guard lines[0].hasPrefix("POST /hook ") else { return .rejected("404 Not Found") }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] =
                line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        // Browsers cannot send this header cross-origin without permission, so websites are kept out too.
        guard !token.isEmpty, headers["x-notch-token"] == token else { return .rejected("403 Forbidden") }
        guard let length = headers["content-length"].flatMap(Int.init), length >= 0 else {
            return .rejected("411 Length Required")
        }
        guard length <= maxBody else { return .rejected("413 Content Too Large") }

        let body = data[separator.upperBound...]
        guard body.count >= length else { return .incomplete }
        func value(_ name: String) -> String? { headers[name].flatMap { $0.isEmpty ? nil : $0 } }
        return .accepted(
            body: Data(body.prefix(length)),
            context: Context(project: value("x-notch-project"), directory: value("x-notch-dir"), app: value("x-notch-app")))
    }
}
