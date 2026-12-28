//
//  SilentAudioKeepAlive.swift
//  WarDragon
//
//  Created by Luke on 7/13/25.
//

import AVFAudio
import os.log

final class SilentAudioKeepAlive: @unchecked Sendable {
    static let shared = SilentAudioKeepAlive()

    private var engine = AVAudioEngine()
    private var started = false
    private var retryScheduled = false
    private var watchdog: Timer?
    private var observers: [NSObjectProtocol] = []
    private let watchdogInterval: TimeInterval = 5
    private let retryDelay: TimeInterval = 1
    private let log = OSLog(subsystem: "com.wardragon", category: "AudioKeepAlive")

    var isRunning: Bool { engine.isRunning }

    func start() {
        onMain { self.startOnMain() }
    }

    func stop() {
        onMain { self.stopOnMain() }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private func startOnMain() {
        guard !started else {
            ensureRunning(reason: "start requested")
            return
        }
        started = true

        registerObservers()
        restart(rebuildEngine: true)

        let timer = Timer(timeInterval: watchdogInterval, repeats: true) { [weak self] _ in
            self?.ensureRunning(reason: "watchdog")
        }
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer
    }

    private func stopOnMain() {
        guard started else { return }
        started = false
        BackgroundDiagnostics.shared.log(.audio, "keepalive stopped", "explicit stop() - suspension now allowed")

        watchdog?.invalidate()
        watchdog = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()

        engine.stop()

        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            os_log("Failed to deactivate audio session: %{public}@", log: log, type: .error,
                   String(describing: error))
        }
    }

    private func ensureRunning(reason: String) {
        guard started, !engine.isRunning else { return }
        os_log("Audio engine not running, restarting", log: log, type: .error)
        BackgroundDiagnostics.shared.log(.audio, "engine stopped unexpectedly",
                                         "\(reason) restart; app was unprotected from suspension")
        restart(rebuildEngine: false)
    }

    private func restart(rebuildEngine: Bool) {
        guard started else { return }

        engine.stop()

        do {
            try activateSession()
            if rebuildEngine {
                engine = AVAudioEngine()
                guard attachSource() else { return }
            }
            try engine.start()
            os_log("Keep-alive engine running", log: log, type: .info)
            BackgroundDiagnostics.shared.log(.audio, "engine running", "suspension blocked")
        } catch {
            os_log("Keep-alive start failed: %{public}@", log: log, type: .error, String(describing: error))
            BackgroundDiagnostics.shared.log(.audio, "engine start failed", String(describing: error))
            scheduleRetry()
        }
    }

    private func scheduleRetry() {
        guard !retryScheduled else { return }
        retryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
            guard let self else { return }
            self.retryScheduled = false
            guard self.started, !self.engine.isRunning else { return }
            self.restart(rebuildEngine: true)
        }
    }

    private func activateSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setPreferredSampleRate(8000)
        try? session.setPreferredIOBufferDuration(0.5)
        try session.setActive(true)
        BackgroundDiagnostics.shared.log(.audio, "session active",
                                         "category=playback mixWithOthers sr=\(session.sampleRate)")
    }

    private func attachSource() -> Bool {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1) else {
            os_log("Failed to create audio format", log: log, type: .error)
            return false
        }

        let source = AVAudioSourceNode(format: format) { _, _, _, audioBufferList -> OSStatus in
            for buffer in UnsafeMutableAudioBufferListPointer(audioBufferList) {
                if let data = buffer.mData {
                    memset(data, 0, Int(buffer.mDataByteSize))
                }
            }
            return noErr
        }

        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        return true
    }

    private func registerObservers() {
        let center = NotificationCenter.default

        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: nil, queue: .main) { [weak self] notification in
            guard let self, notification.object as? AVAudioEngine === self.engine else { return }
            self.ensureRunning(reason: "configuration change")
        })

        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] notification in
            self?.handleInterruption(notification)
        })

        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            BackgroundDiagnostics.shared.log(.audio, "media services reset", "full audio reconfigure")
            self?.restart(rebuildEngine: true)
        })
    }

    private func handleInterruption(_ notification: Notification) {
        guard let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        switch type {
        case .began:
            BackgroundDiagnostics.shared.log(.audio, "interrupted",
                                             "another app took the session; retrying until it is released")
        case .ended:
            BackgroundDiagnostics.shared.log(.audio, "interruption ended", "reactivating session")
            restart(rebuildEngine: false)
        @unknown default:
            break
        }
    }
}
