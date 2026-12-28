import Foundation
import CoreLocation
import OSLog
import SwiftData

struct FlightTrace: Sendable {
    static let displayLimit = 2000

    private(set) var pointCount = 0
    private(set) var distance: CLLocationDistance = 0
    private(set) var latitudeRange: ClosedRange<Double>?
    private(set) var longitudeRange: ClosedRange<Double>?
    private var kept: [CLLocationCoordinate2D] = []
    private var tail: CLLocationCoordinate2D?
    private var stride = 1
    private var skip = 0

    init(_ coordinates: [CLLocationCoordinate2D] = []) {
        coordinates.forEach { append($0) }
    }

    var coordinates: [CLLocationCoordinate2D] {
        guard let tail else { return kept }
        return kept + [tail]
    }

    mutating func append(_ coordinate: CLLocationCoordinate2D) {
        pointCount += 1
        latitudeRange = Self.extend(latitudeRange, with: coordinate.latitude)
        longitudeRange = Self.extend(longitudeRange, with: coordinate.longitude)

        if let last = tail ?? kept.last {
            guard last.latitude != coordinate.latitude || last.longitude != coordinate.longitude else { return }
            distance += last.distance(to: coordinate)
        }

        if skip > 0 {
            skip -= 1
            tail = coordinate
            return
        }

        kept.append(coordinate)
        tail = nil
        if kept.count > Self.displayLimit {
            kept = Swift.stride(from: 0, to: kept.count, by: 2).map { kept[$0] }
            stride *= 2
        }
        skip = stride - 1
    }

    private static func extend(_ range: ClosedRange<Double>?, with value: Double) -> ClosedRange<Double> {
        guard let range else { return value...value }
        return min(range.lowerBound, value)...max(range.upperBound, value)
    }
}

@MainActor
final class DetectionViewCache {
    static let shared = DetectionViewCache()
    static let pathLoaded = Notification.Name("DetectionViewCachePathLoaded")

    private struct PathEntry {
        let token = UUID()
        let stamp = Date()
        let owner: StoredDroneEncounter?
        var isOwnerGone: Bool { owner.map { $0.isDeleted || $0.modelContext == nil } ?? false }
        var trace: FlightTrace
        var smoothed: [CLLocationCoordinate2D]?
        var isLoading = false
        var arrivedWhileLoading: [CLLocationCoordinate2D] = []
    }

    private let logger = Logger(subsystem: "com.wardragon", category: "ViewCache")
    private var paths: [String: PathEntry] = [:]
    private var encounters: [String: (stamp: Date, value: StoredDroneEncounter?)] = [:]
    private var countValue = 0
    private var countStamp = Date.distantPast

    private let emptyPathTTL: TimeInterval = 2.0
    private let countTTL: TimeInterval = 10.0
    private let missTTL: TimeInterval = 2.0
    private let maxCachedEncounters = 200
    private let maxCachedPaths = 200
    private let maxSmoothedInput = 600

    private init() {}

    func encounter(for uid: String) -> StoredDroneEncounter? {
        if let cached = encounters[uid] {
            if let value = cached.value {
                if value.modelContext != nil { return value }
            } else if Date().timeIntervalSince(cached.stamp) < missTTL {
                return nil
            }
        }
        let fresh = SwiftDataStorageManager.shared.fetchEncounter(id: uid)
        if encounters.count > maxCachedEncounters { encounters.removeAll() }
        encounters[uid] = (Date(), fresh)
        return fresh
    }

    func trace(for uid: String) -> FlightTrace {
        entry(for: uid).trace
    }

    func flightPath(for uid: String) -> [CLLocationCoordinate2D] {
        trace(for: uid).coordinates
    }

    func smoothedFlightPath(for uid: String) -> [CLLocationCoordinate2D] {
        let current = entry(for: uid)
        if let smoothed = current.smoothed { return smoothed }
        let smoothed = smooth(current.trace.coordinates)
        paths[uid]?.smoothed = smoothed
        return smoothed
    }

    func smooth(_ coordinates: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        guard coordinates.count > 2, coordinates.count <= maxSmoothedInput else { return coordinates }
        return FlightPathSmoother.smoothPath(coordinates, smoothness: 4)
    }

    func append(_ coordinate: CLLocationCoordinate2D, to encounter: StoredDroneEncounter) {
        let uid = encounter.id
        guard let current = paths[uid] else { return }
        guard current.owner === encounter else {
            invalidate(uid)
            return
        }
        paths[uid]?.trace.append(coordinate)
        paths[uid]?.smoothed = nil
        if paths[uid]?.isLoading == true {
            paths[uid]?.arrivedWhileLoading.append(coordinate)
        }
    }

    func encounterCount() -> Int {
        if Date().timeIntervalSince(countStamp) < countTTL { return countValue }
        countValue = SwiftDataStorageManager.shared.fetchAllEncountersLightweight()
            .filter { !$0.id.hasPrefix("aircraft-") }
            .count
        countStamp = Date()
        return countValue
    }

    func invalidate(_ uid: String) {
        paths.removeValue(forKey: uid)
    }

    func sizes() -> String {
        "pathCache=\(paths.count) encCache=\(encounters.count)"
    }

    func invalidateEncounter(_ uid: String) {
        encounters.removeValue(forKey: uid)
        invalidate(uid)
    }

    func invalidateAll() {
        paths.removeAll()
        encounters.removeAll()
        countStamp = .distantPast
    }

    private func entry(for uid: String) -> PathEntry {
        if let cached = paths[uid], !cached.isOwnerGone,
           cached.trace.pointCount > 0 || Date().timeIntervalSince(cached.stamp) < emptyPathTTL {
            return cached
        }

        let recent = SwiftDataStorageManager.shared.recentPath(for: uid, limit: FlightTrace.displayLimit)
        let owner = SwiftDataStorageManager.shared.fetchEncounter(id: uid)
        var fresh = PathEntry(owner: owner, trace: FlightTrace(recent))
        fresh.isLoading = recent.count == FlightTrace.displayLimit
        if paths.count >= maxCachedPaths { paths.removeAll(keepingCapacity: true) }
        paths[uid] = fresh
        if fresh.isLoading { loadFullPath(uid, token: fresh.token) }
        return fresh
    }

    private func loadFullPath(_ uid: String, token: UUID) {
        Task {
            guard paths[uid]?.token == token else { return }
            guard let source = SwiftDataStorageManager.shared.savedPathSource(for: uid) else {
                paths[uid]?.isLoading = false
                return
            }
            paths[uid]?.arrivedWhileLoading = []

            let loaded = await Task.detached(priority: .userInitiated) {
                Result { try Self.readTrace(uid, upTo: source.newest, in: source.container) }
            }.value

            guard var entry = paths[uid], entry.token == token else { return }
            switch loaded {
            case .success(var trace):
                entry.arrivedWhileLoading.forEach { trace.append($0) }
                entry.trace = trace
                entry.smoothed = nil
            case .failure(let error):
                logger.error("Failed to load full path for \(uid): \(error.localizedDescription)")
            }
            entry.isLoading = false
            entry.arrivedWhileLoading = []
            paths[uid] = entry
            NotificationCenter.default.post(name: Self.pathLoaded, object: nil, userInfo: ["droneId": uid])
        }
    }

    nonisolated private static func readTrace(_ uid: String, upTo newest: TimeInterval, in container: ModelContainer) throws -> FlightTrace {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        var descriptor = FetchDescriptor<StoredFlightPoint>(
            predicate: #Predicate {
                $0.encounter?.id == uid && !$0.isProximityPoint && $0.timestamp <= newest
            },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        descriptor.propertiesToFetch = [\.latitude, \.longitude, \.timestamp]

        var trace = FlightTrace()
        try context.enumerate(descriptor, batchSize: 2000) { point in
            guard point.latitude != 0 || point.longitude != 0 else { return }
            trace.append(point.coordinate)
        }
        return trace
    }
}
