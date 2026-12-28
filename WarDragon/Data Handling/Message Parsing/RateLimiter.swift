//
//  RateLimiter.swift
//  WarDragon
//
//  Rate limiting system for throttling message publishing
//

import Foundation

struct RateRule: Equatable {
    let count: Int
    let period: TimeInterval
}

struct OutputLimiter {
    private var globalRules: [RateRule] = []
    private var itemRules: [RateRule] = []
    private var globalStamps: [TimeInterval] = []
    private var itemStamps: [String: [TimeInterval]] = [:]
    private var lastPrune: TimeInterval = 0
    private let itemRetention: TimeInterval = 600

    var trackedItems: Int { itemStamps.count }

    mutating func configure(global: [RateRule], perItem: [RateRule]) {
        globalRules = global
        itemRules = perItem
    }

    mutating func allow(id: String?, alwaysAllowFirst: Bool, now: TimeInterval) -> Bool {
        pruneIfDue(now: now)
        let previous = id.flatMap { itemStamps[$0] }
        let isFirst = id != nil && previous == nil

        if !(isFirst && alwaysAllowFirst) {
            guard Self.earliest(after: now, stamps: globalStamps, rules: globalRules) <= now,
                  Self.earliest(after: now, stamps: previous ?? [], rules: itemRules) <= now else {
                return false
            }
        }

        record(now, id: id)
        return true
    }

    mutating func reserve(now: TimeInterval) -> TimeInterval {
        pruneIfDue(now: now)
        let slot = Self.earliest(after: now, stamps: globalStamps, rules: globalRules)
        globalStamps.append(slot)
        return slot - now
    }

    func rate(now: TimeInterval) -> Double {
        Double(globalStamps.filter { $0 <= now && now - $0 <= 1.0 }.count)
    }

    private mutating func record(_ now: TimeInterval, id: String?) {
        globalStamps.append(now)
        guard let id else { return }
        let horizon = itemRules.map(\.period).max() ?? 0
        var stamps = itemStamps[id] ?? []
        stamps.removeAll { now - $0 > horizon }
        stamps.append(now)
        itemStamps[id] = stamps
    }

    private mutating func pruneIfDue(now: TimeInterval) {
        guard now - lastPrune >= 1 else { return }
        lastPrune = now
        let horizon = max(1.0, globalRules.map(\.period).max() ?? 0)
        globalStamps.removeAll { now - $0 > horizon }
        itemStamps = itemStamps.filter { now - ($0.value.last ?? 0) < itemRetention }
    }

    private static func earliest(after now: TimeInterval, stamps: [TimeInterval], rules: [RateRule]) -> TimeInterval {
        var slot = now
        for rule in rules where rule.count > 0 && stamps.count >= rule.count {
            slot = max(slot, stamps[stamps.count - rule.count] + rule.period)
        }
        return slot
    }
}

// MARK: - Rate Limiter Configuration

/// Configuration for rate limiting across the app
struct RateLimitConfiguration: Codable, Equatable {
    var enabled: Bool

    // Per-drone rate limiting
    var dronePublishInterval: TimeInterval  // Minimum seconds between publishes for same drone
    var droneMaxPerMinute: Int              // Maximum publishes per drone per minute

    // MQTT rate limiting
    var mqttMaxPerSecond: Int               // Maximum MQTT messages per second (total)
    var mqttBurstCount: Int                 // Maximum burst size
    var mqttBurstPeriod: TimeInterval       // Burst period in seconds

    // TAK rate limiting
    var takMaxPerSecond: Int                // Maximum TAK messages per second (total)
    var takPublishInterval: TimeInterval    // Minimum interval between TAK publishes

    // Webhook rate limiting
    var webhookMaxPerMinute: Int            // Maximum webhook calls per minute
    var webhookPublishInterval: TimeInterval // Minimum interval between webhooks

    init(
        enabled: Bool = false,
        dronePublishInterval: TimeInterval = 1.0,
        droneMaxPerMinute: Int = 30,
        mqttMaxPerSecond: Int = 10,
        mqttBurstCount: Int = 20,
        mqttBurstPeriod: TimeInterval = 5.0,
        takMaxPerSecond: Int = 5,
        takPublishInterval: TimeInterval = 0.5,
        webhookMaxPerMinute: Int = 20,
        webhookPublishInterval: TimeInterval = 2.0
    ) {
        self.enabled = enabled
        self.dronePublishInterval = dronePublishInterval
        self.droneMaxPerMinute = droneMaxPerMinute
        self.mqttMaxPerSecond = mqttMaxPerSecond
        self.mqttBurstCount = mqttBurstCount
        self.mqttBurstPeriod = mqttBurstPeriod
        self.takMaxPerSecond = takMaxPerSecond
        self.takPublishInterval = takPublishInterval
        self.webhookMaxPerMinute = webhookMaxPerMinute
        self.webhookPublishInterval = webhookPublishInterval
    }

    /// Conservative preset (low bandwidth)
    static var conservative: RateLimitConfiguration {
        RateLimitConfiguration(
            dronePublishInterval: 2.0,
            droneMaxPerMinute: 20,
            mqttMaxPerSecond: 5,
            mqttBurstCount: 10,
            takMaxPerSecond: 3,
            webhookMaxPerMinute: 10
        )
    }

    /// Balanced preset (recommended)
    static var balanced: RateLimitConfiguration {
        RateLimitConfiguration()
    }

    /// Aggressive preset (high frequency)
    static var aggressive: RateLimitConfiguration {
        RateLimitConfiguration(
            dronePublishInterval: 0.5,
            droneMaxPerMinute: 60,
            mqttMaxPerSecond: 20,
            mqttBurstCount: 40,
            takMaxPerSecond: 10,
            webhookMaxPerMinute: 40
        )
    }

    func with(enabled: Bool) -> RateLimitConfiguration {
        var copy = self
        copy.enabled = enabled
        return copy
    }

    var droneRules: [RateRule] {
        [RateRule(count: 1, period: dronePublishInterval), RateRule(count: droneMaxPerMinute, period: 60)]
    }

    var mqttRules: [RateRule] {
        [RateRule(count: mqttMaxPerSecond, period: 1), RateRule(count: mqttBurstCount, period: mqttBurstPeriod)]
    }

    var takRules: [RateRule] {
        [RateRule(count: takMaxPerSecond, period: 1), RateRule(count: 1, period: takPublishInterval)]
    }

    var webhookRules: [RateRule] {
        [RateRule(count: webhookMaxPerMinute, period: 60), RateRule(count: 1, period: webhookPublishInterval)]
    }

    static func sustainedPerMinute(_ rules: [RateRule]) -> Int {
        let slowest = rules.filter { $0.count > 0 && $0.period > 0 }
            .map { Double($0.count) / $0.period * 60 }
            .min() ?? 0
        return Int(safe: (slowest + 1e-6).rounded(.down))
    }
}

// MARK: - Rate Limiter Manager

@MainActor
final class RateLimiterManager {
    static let shared = RateLimiterManager()

    private var enabled = false
    private var mqtt = OutputLimiter()
    private var tak = OutputLimiter()
    private var webhook = OutputLimiter()

    private init() {
        apply(Settings.shared.rateLimitConfiguration)
    }

    func apply(_ config: RateLimitConfiguration) {
        enabled = config.enabled
        mqtt.configure(global: config.mqttRules, perItem: config.droneRules)
        tak.configure(global: config.takRules, perItem: config.droneRules)
        webhook.configure(global: config.webhookRules, perItem: [])
    }

    func allowMQTT(id: String, alwaysAllowFirst: Bool) -> Bool {
        guard enabled else { return true }
        return mqtt.allow(id: id, alwaysAllowFirst: alwaysAllowFirst, now: Self.now)
    }

    func allowTAK(id: String?, alwaysAllowFirst: Bool) -> Bool {
        guard enabled else { return true }
        return tak.allow(id: id, alwaysAllowFirst: alwaysAllowFirst, now: Self.now)
    }

    func reserveWebhookDelay() -> TimeInterval {
        guard enabled else { return 0 }
        return webhook.reserve(now: Self.now)
    }

    func getStatistics() -> RateLimitStatistics {
        let now = Self.now
        return RateLimitStatistics(
            mqttRate: mqtt.rate(now: now),
            takRate: tak.rate(now: now),
            webhookRate: webhook.rate(now: now),
            trackedDrones: max(mqtt.trackedItems, tak.trackedItems)
        )
    }

    private static var now: TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
    }
}

// MARK: - Statistics

struct RateLimitStatistics {
    let mqttRate: Double      // Messages per second
    let takRate: Double       // Messages per second
    let webhookRate: Double   // Messages per second
    let trackedDrones: Int    // Number of drones being tracked
}
