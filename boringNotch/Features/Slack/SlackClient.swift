//
//  SlackClient.swift
//  boringNotch
//
//  Listens to Slack over one WebSocket (Socket Mode), so it only works when a message arrives.
//  Nothing is written to disk and only Slack's own servers are contacted.
//

import AppKit
import Network

struct SlackMessage: Identifiable {
    let id: String
    let sender: String
    let picture: NSImage
    /// The channel it was posted in, or nil for a direct message.
    let channel: String?
    let text: String
    let date: Date
    let link: URL?
}

enum SlackStatus: Equatable {
    case off, connecting
    case connected(team: String)
    case failed(String)
}

@MainActor
final class SlackClient {
    nonisolated static let api = URL(string: "https://slack.com/api/")!

    private let tokens: SlackTokens
    private let api: URL
    private let heartbeat: Duration
    private let onStatus: (SlackStatus) -> Void
    private let onMessage: (SlackMessage) -> Void

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }()
    private var connection: Task<Void, Never>?
    private var helpers: [Task<Void, Never>] = []
    private let (incoming, queue) = AsyncStream.makeStream(of: Payload.self)

    private var me: Identity?
    private var hasPong = false
    private var recentEvents: [String] = []
    private var people: [String: Person] = [:]
    private var channels: [String: String] = [:]
    private var pictures: [String: NSImage] = [:]

    init(
        tokens: SlackTokens,
        api: URL = SlackClient.api,
        heartbeat: Duration = .seconds(240),
        onStatus: @escaping (SlackStatus) -> Void,
        onMessage: @escaping (SlackMessage) -> Void
    ) {
        self.tokens = tokens
        self.api = api
        self.heartbeat = heartbeat
        self.onStatus = onStatus
        self.onMessage = onMessage
    }

    // MARK: - Connection

    func start() {
        helpers = [
            Task {
                let wakes = NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification)
                for await _ in wakes { reconnect() }
            },
            Task {
                var wasOffline = false
                for await path in NWPathMonitor() {
                    if path.status == .satisfied, wasOffline { reconnect() }
                    wasOffline = path.status != .satisfied
                }
            },
            // One at a time, so messages keep their order while names are looked up.
            Task {
                for await payload in incoming { await deliver(payload) }
            },
        ]
        reconnect()
    }

    /// Ends everything; a stopped client cannot be started again.
    func stop() {
        connection?.cancel()
        helpers.forEach { $0.cancel() }
        session.invalidateAndCancel()
    }

    /// Replaces the connection, so there is never a second one.
    private func reconnect() {
        connection?.cancel()
        connection = Task { await stayConnected() }
    }

    private func stayConnected() async {
        var failures = 0
        while !Task.isCancelled {
            onStatus(.connecting)
            let start = ContinuousClock.now
            do {
                try await listen()
            } catch let refusal as Refusal where !Task.isCancelled {
                // Trying again would not help until the user changes something.
                stop()
                onStatus(.failed(refusal.message))
                return
            } catch {}

            // Slack renews a connection every few hours; that and a first drop deserve no delay.
            if start.duration(to: .now) > .seconds(60) { failures = 0 }
            if failures > 0 { try? await Task.sleep(for: .seconds(min(pow(2, Double(failures)), 300))) }
            failures += 1
        }
    }

    /// Returns when Slack asks for a new connection and throws when this one breaks.
    private func listen() async throws {
        if me == nil { me = try await call("auth.test", token: tokens.user) }
        let link: Link = try await call("apps.connections.open", token: tokens.app)
        guard isSlack(link.url) else { throw URLError(.badURL) }
        try Task.checkCancellation()

        let socket = session.webSocketTask(with: link.url)
        socket.resume()
        let pulse = Task { await checkPulse(of: socket) }
        defer {
            pulse.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }
        try await withTaskCancellationHandler {
            while try await handle(socket.receive(), from: socket) {}
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    /// A line that died without saying so stays silent forever, so ask for a sign of life now and then.
    private func checkPulse(of socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            hasPong = false
            socket.sendPing { [weak self] error in
                guard error == nil else { return }
                Task { @MainActor in self?.hasPong = true }
            }
            try? await Task.sleep(for: heartbeat, tolerance: heartbeat / 4)
            if !hasPong { return socket.cancel(with: .goingAway, reason: nil) }
        }
    }

    /// Returns false when the connection should be replaced.
    private func handle(_ message: URLSessionWebSocketTask.Message, from socket: URLSessionWebSocketTask) async throws -> Bool {
        try Task.checkCancellation()
        guard case .string(let text) = message,
              let envelope = try? Self.decoder.decode(Envelope.self, from: Data(text.utf8)) else { return true }
        if let id = envelope.envelopeId {
            // Slack sends an event again when this takes longer than three seconds.
            let answer = try JSONEncoder().encode(["envelope_id": id])
            try await socket.send(.string(String(decoding: answer, as: UTF8.self)))
        }
        switch envelope.type {
        case "hello":
            onStatus(.connected(team: me?.team ?? "Slack"))
        case "disconnect" where envelope.reason == "link_disabled":
            throw Refusal(message: "Socket Mode staat uit in je Slack-app. Zet het daar aan en verbind opnieuw.")
        case "disconnect":
            return false
        default:
            if let payload = envelope.payload, isForMe(payload) { queue.yield(payload) }
        }
        return true
    }

    // MARK: - Messages

    private func isForMe(_ payload: Payload) -> Bool {
        guard let event = payload.event, event.type == "message", event.hidden != true, event.user != me?.userId,
              [nil, "file_share", "thread_broadcast", "me_message", "bot_message"].contains(event.subtype),
              ["im", "mpim"].contains(event.channelType)
                || SlackText.addresses(me?.userId ?? "", in: event.text ?? ""),
              let id = payload.eventId, !recentEvents.contains(id) else { return false }
        recentEvents = recentEvents.suffix(99) + [id]
        return true
    }

    private func deliver(_ payload: Payload) async {
        guard let id = payload.eventId, let event = payload.event, let conversation = event.channel else { return }
        let person = await person(event.user)
        let sender = event.username ?? person?.name ?? "Slack"
        let picture = await picture(person?.image)
        let isDirect = ["im", "mpim"].contains(event.channelType)
        let channel = isDirect ? nil : await channel(conversation)

        let raw = event.text ?? ""
        var names: [String: String] = [:]
        for id in SlackText.unnamedIDs(in: raw).prefix(5) {
            names[id] = "CG".contains(id.prefix(1)) ? await self.channel(id) : await self.person(id)?.name
        }
        let text = SlackText.plain(raw, names: names)

        guard !Task.isCancelled else { return }
        onMessage(SlackMessage(
            id: id, sender: sender, picture: picture ?? .initial(of: sender), channel: channel,
            text: !text.isEmpty ? text : event.subtype == "file_share" ? "Stuurde een bestand" : "Nieuw bericht",
            date: event.ts.flatMap(Double.init).map(Date.init(timeIntervalSince1970:)) ?? .now,
            link: URL(string: "slack://channel?team=\(me?.teamId ?? "")&id=\(conversation)")))
    }

    private func person(_ id: String?) async -> Person? {
        guard let id else { return nil }
        if let known = people[id] { return known }
        guard let answer: UserAnswer = try? await call("users.info", "user=\(id)", token: tokens.user) else { return nil }
        let profile = answer.user.profile
        let name = [profile.displayName, profile.realName].compactMap { $0 }.first { !$0.isEmpty }
        let person = Person(name: name ?? "Slack", image: profile.image72.flatMap(URL.init(string:)))
        people[id] = person
        return person
    }

    private func channel(_ id: String) async -> String? {
        if let known = channels[id] { return known }
        let answer: ChannelAnswer? = try? await call("conversations.info", "channel=\(id)", token: tokens.user)
        channels[id] = answer?.channel.name
        return answer?.channel.name
    }

    private func picture(_ url: URL?) async -> NSImage? {
        guard let url, isSlack(url) else { return nil }
        if let known = pictures[url.absoluteString] { return known }
        // A plain request: the tokens only ever go to the API.
        let image = try? await NSImage(data: session.data(for: URLRequest(url: url, timeoutInterval: 10)).0)
        pictures[url.absoluteString] = image
        return image
    }

    // MARK: - Web API

    private func call<Answer: Decodable>(_ method: String, _ body: String = "", token: String) async throws -> Answer {
        var request = URLRequest(url: api.appending(path: method), timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: request)

        let outcome = try Self.decoder.decode(Outcome.self, from: data)
        if let error = outcome.error {
            let temporary = ["internal_error", "fatal_error", "ratelimited", "request_timeout", "service_unavailable"]
            guard !temporary.contains(error) else { throw URLError(.badServerResponse) }
            let name = token == tokens.app ? "app-token (xapp)" : "gebruikerstoken (xoxp)"
            throw Refusal(message: "Slack weigert je \(name): \(error).")
        }
        return try Self.decoder.decode(Answer.self, from: data)
    }

    /// Profiles contain links, and some lead elsewhere, for example to Gravatar.
    private func isSlack(_ url: URL) -> Bool {
        guard let host = url.host() else { return false }
        return host == api.host()
            || ["https", "wss"].contains(url.scheme) && (host.hasSuffix(".slack.com") || host.hasSuffix(".slack-edge.com"))
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()
}

/// Keeps every request, and the token in it, on the server it was meant for.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}

/// Slack said no, for a reason that does not pass by itself.
private struct Refusal: Error {
    let message: String
}

private struct Person {
    let name: String
    let image: URL?
}

// MARK: - What Slack sends

private struct Envelope: Decodable {
    let type: String
    let reason: String?
    let envelopeId: String?
    let payload: Payload?

    enum CodingKeys: CodingKey { case type, reason, envelopeId, payload }

    /// Every envelope must be acknowledged, so an unknown payload is no reason to fail.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        type = try values.decode(String.self, forKey: .type)
        reason = try? values.decode(String.self, forKey: .reason)
        envelopeId = try? values.decode(String.self, forKey: .envelopeId)
        payload = try? values.decode(Payload.self, forKey: .payload)
    }
}

private struct Payload: Decodable, Sendable {
    let eventId: String?
    let event: Event?

    struct Event: Decodable, Sendable {
        let type: String
        let subtype, channel, channelType, user, username, text, ts: String?
        let hidden: Bool?
    }
}

private struct Outcome: Decodable { let error: String? }
private struct Link: Decodable { let url: URL }
private struct Identity: Decodable { let userId, teamId, team: String }
private struct ChannelAnswer: Decodable {
    struct Channel: Decodable { let name: String? }
    let channel: Channel
}
private struct UserAnswer: Decodable {
    struct User: Decodable { let profile: Profile }
    struct Profile: Decodable { let displayName, realName, image72: String? }
    let user: User
}
