import Foundation
import SwiftyZeroMQ5

final class ZMQSession: @unchecked Sendable {
    struct Endpoint: Equatable {
        let host: String
        let telemetryPort: UInt16
        let statusPort: UInt16
    }

    enum Event {
        case connected
        case setupFailed(String)
        case interrupted(String)
    }

    let endpoint: Endpoint

    private let onTelemetry: (String) -> Void
    private let onStatus: (String) -> Void
    private let onEvent: (Event) -> Void

    private let lock = NSLock()
    private var cancelled = false

    private let pollTimeoutMs: TimeInterval = 1000
    private let silenceLimit: TimeInterval = 120
    private let maxBackoff: TimeInterval = 30

    init(endpoint: Endpoint,
         onTelemetry: @escaping (String) -> Void,
         onStatus: @escaping (String) -> Void,
         onEvent: @escaping (Event) -> Void) {
        self.endpoint = endpoint
        self.onTelemetry = onTelemetry
        self.onStatus = onStatus
        self.onEvent = onEvent
    }

    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    func start() {
        let thread = Thread { [self] in run() }
        thread.name = "com.wardragon.zmq"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    func cancel() {
        lock.withLock { cancelled = true }
    }

    private func run() {
        var hasConnected = false
        var backoff: TimeInterval = 0.5

        while !isCancelled {
            do {
                try serve {
                    hasConnected = true
                    backoff = 0.5
                }
            } catch {
                let reason = Self.describe(error)
                guard hasConnected else {
                    onEvent(.setupFailed(reason))
                    return
                }
                onEvent(.interrupted(reason))
                pause(backoff)
                backoff = min(backoff * 2, maxBackoff)
            }
        }
    }

    private func serve(onReady: () -> Void) throws {
        let context = try SwiftyZeroMQ.Context()
        defer { try? context.terminate() }

        let telemetry = try openSocket(context, port: endpoint.telemetryPort)
        defer { try? telemetry.close() }

        let status = try openSocket(context, port: endpoint.statusPort)
        defer { try? status.close() }

        let poller = SwiftyZeroMQ.Poller()
        try poller.register(socket: telemetry, flags: .pollIn)
        try poller.register(socket: status, flags: .pollIn)

        onReady()
        onEvent(.connected)

        var lastTraffic = Date()

        while !isCancelled {
            let received = try autoreleasepool {
                try drain(poller, telemetry: telemetry)
            }
            if received {
                lastTraffic = Date()
            } else if Date().timeIntervalSince(lastTraffic) > silenceLimit {
                return
            }
        }
    }

    private func drain(_ poller: SwiftyZeroMQ.Poller, telemetry: SwiftyZeroMQ.Socket) throws -> Bool {
        guard let ready = try poll(poller, timeout: pollTimeoutMs) else { return false }
        var received = false

        for (socket, flags) in ready where flags.contains(.pollIn) {
            for part in try receive(from: socket) {
                received = true
                guard !isCancelled, let text = String(data: part, encoding: .utf8), !text.isEmpty else { continue }
                if socket == telemetry {
                    onTelemetry(text)
                } else {
                    onStatus(text)
                }
            }
        }
        return received
    }

    private func poll(_ poller: SwiftyZeroMQ.Poller, timeout: TimeInterval) throws -> [SwiftyZeroMQ.Socket: SwiftyZeroMQ.PollFlags]? {
        do {
            return try poller.poll(timeout: timeout)
        } catch let error as SwiftyZeroMQ.ZeroMQError where Self.isTransient(error) {
            return nil
        }
    }

    private func receive(from socket: SwiftyZeroMQ.Socket) throws -> [Data] {
        do {
            return try socket.recvMultipart()
        } catch let error as SwiftyZeroMQ.ZeroMQError where Self.isTransient(error) {
            return []
        }
    }

    private static func isTransient(_ error: SwiftyZeroMQ.ZeroMQError) -> Bool {
        [EINTR, EAGAIN].contains { error.description == String(cString: strerror($0)) }
    }

    private func openSocket(_ context: SwiftyZeroMQ.Context, port: UInt16) throws -> SwiftyZeroMQ.Socket {
        let socket = try context.socket(.subscribe)
        try socket.setSubscribe("")
        try socket.setRecvHighWaterMark(500)
        try socket.setLinger(0)
        try socket.setRecvTimeout(500)
        try socket.setImmediate(true)
        try socket.setIntegerSocketOption(ZMQ_TCP_KEEPALIVE, 1)
        try socket.setIntegerSocketOption(ZMQ_TCP_KEEPALIVE_IDLE, 120)
        try socket.setIntegerSocketOption(ZMQ_TCP_KEEPALIVE_INTVL, 60)
        try socket.connect("tcp://\(endpoint.host):\(port)")
        return socket
    }

    private func pause(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while !isCancelled && Date() < end {
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private static func describe(_ error: Error) -> String {
        (error as? SwiftyZeroMQ.ZeroMQError)?.description ?? error.localizedDescription
    }
}
