//
//  BackgroundManager.swift
//  WarDragon
//
//  Created by Luke on 4/16/25.
//

import Foundation
import Network
import UIKit

final class BackgroundManager: @unchecked Sendable {

    static let shared = BackgroundManager()

    private var supervisor: Timer?
    private let supervisionInterval: TimeInterval = 5
    private var bgTaskID: UIBackgroundTaskIdentifier = .invalid
    private let monitor = NWPathMonitor()
    private let pathLock = NSLock()
    private var hasConnection = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.pathLock.withLock { self.hasConnection = (path.status == .satisfied) }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    private weak var cotViewModel: CoTViewModel?
    func configure(with viewModel: CoTViewModel) { cotViewModel = viewModel }

    @MainActor
    var isBackgroundModeActive: Bool { supervisor != nil }

    func isNetworkAvailable() -> Bool { pathLock.withLock { hasConnection } }

    @MainActor
    func startBackgroundProcessing() {
        guard supervisor == nil else { return }

        let isListening = Settings.shared.isListening
        let enableBg = Settings.shared.enableBackgroundDetection

        guard isListening && enableBg else {
            print("BackgroundManager: NOT starting - user not listening or background detection disabled")
            BackgroundDiagnostics.shared.log(.bgtask, "bg processing refused",
                                             "isListening=\(isListening) enableBg=\(enableBg)")
            return
        }

        guard UIApplication.shared.applicationState != .active else {
            BackgroundDiagnostics.shared.log(.bgtask, "bg processing refused", "app is foreground")
            return
        }

        BackgroundDiagnostics.shared.log(.bgtask, "bg processing started", "")
        beginTransitionTask()
        SilentAudioKeepAlive.shared.start()

        let timer = Timer(timeInterval: supervisionInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.supervise() }
        }
        RunLoop.main.add(timer, forMode: .common)
        supervisor = timer
        supervise()
    }

    @MainActor
    private func supervise() {
        guard Settings.shared.isListening, Settings.shared.enableBackgroundDetection else {
            stopBackgroundProcessing()
            return
        }

        if !SilentAudioKeepAlive.shared.isRunning {
            beginTransitionTask()
        }
        SilentAudioKeepAlive.shared.start()

        switch Settings.shared.connectionMode {
        case .multicast:
            cotViewModel?.ensureMulticastHealthy()
        case .zmq:
            cotViewModel?.verifyZMQSubscription()
        }
    }

    @MainActor
    func stopBackgroundProcessing(stopKeepAlive: Bool = true) {
        endTransitionTask()
        guard let timer = supervisor else { return }
        timer.invalidate()
        supervisor = nil

        BackgroundDiagnostics.shared.log(.bgtask, "bg processing stopped",
                                         "stopKeepAlive=\(stopKeepAlive)")
        if stopKeepAlive {
            SilentAudioKeepAlive.shared.stop()
        }
        BackgroundDiagnostics.shared.flush()
    }

    @MainActor
    private func beginTransitionTask() {
        guard bgTaskID == .invalid else { return }

        bgTaskID = UIApplication.shared.beginBackgroundTask(withName: "Detection") { [weak self] in
            MainActor.assumeIsolated {
                BackgroundDiagnostics.shared.log(.bgtask, "bg task expiring", "iOS reclaimed the assertion")
                BackgroundDiagnostics.shared.flush()
                SwiftDataStorageManager.shared.forceSave()
                self?.endTransitionTask()
            }
        }

        if bgTaskID == .invalid {
            BackgroundDiagnostics.shared.log(.bgtask, "bg task denied", "beginBackgroundTask returned .invalid")
        }
    }

    @MainActor
    private func endTransitionTask() {
        guard bgTaskID != .invalid else { return }
        let task = bgTaskID
        bgTaskID = .invalid
        UIApplication.shared.endBackgroundTask(task)
    }

    @MainActor
    func checkMemoryUsage() {
        let headroomMB = Double(os_proc_available_memory()) / 1024.0 / 1024.0
        BackgroundDiagnostics.shared.log(.memory, "releasing caches",
                                         String(format: "headroom=%.1fMB", headroomMB))

        ZMQHandler.shared.clearCaches()
        URLCache.shared.removeAllCachedResponses()
        SwiftDataStorageManager.shared.releaseBackgroundMemory()
        cotViewModel?.trimDetectionBuffersForBackground()
    }
}
