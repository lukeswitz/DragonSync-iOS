import Foundation

@MainActor
final class DetectionActivity {
    static let shared = DetectionActivity()

    enum Kind: Hashable {
        case drone
        case aircraft
    }

    struct Reading: Equatable {
        let id: String
        let rssi: Double?
        let date: Date
    }

    struct Tally {
        private var levels: [String: Double?] = [:]

        var count: Int { levels.count }

        var averageRSSI: Double? {
            let known = levels.values.compactMap { $0 }
            return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
        }

        mutating func add(_ reading: Reading) {
            levels.updateValue(reading.rssi ?? levels[reading.id] ?? nil, forKey: reading.id)
        }

        mutating func merge(_ later: Tally) {
            levels.merge(later.levels) { $1 ?? $0 }
        }
    }

    private struct Track {
        let slot: TimeInterval
        let retention: TimeInterval
        var tallies: [Int: [Kind: Tally]] = [:]

        mutating func add(_ reading: Reading, as kind: Kind) {
            let index = Int((reading.date.timeIntervalSince1970 / slot).rounded(.down))
            if tallies[index] == nil {
                let oldest = index - Int(retention / slot)
                tallies = tallies.filter { $0.key >= oldest }
            }
            tallies[index, default: [:]][kind, default: Tally()].add(reading)
        }

        func tally(_ kind: Kind, from start: Date, to end: Date) -> Tally {
            let first = Int((start.timeIntervalSince1970 / slot).rounded())
            let last = Int((end.timeIntervalSince1970 / slot).rounded())
            var total = Tally()
            for index in first..<max(first, last) {
                if let part = tallies[index]?[kind] { total.merge(part) }
            }
            return total
        }
    }

    private var fine = Track(slot: 30, retention: 2 * 3600)
    private var coarse = Track(slot: 600, retention: 26 * 3600)
    private var latest: [Kind: [String: Reading]] = [:]

    private init() {}

    func record(_ readings: [Reading], as kind: Kind) {
        let previous = latest[kind] ?? [:]
        var current: [String: Reading] = [:]
        for reading in readings {
            current[reading.id] = reading
            guard previous[reading.id] != reading else { continue }
            fine.add(reading, as: kind)
            coarse.add(reading, as: kind)
        }
        latest[kind] = current
    }

    func tally(_ kind: Kind, from start: Date, to end: Date) -> Tally {
        let track = end.timeIntervalSince(start) < coarse.slot ? fine : coarse
        return track.tally(kind, from: start, to: end)
    }

    func reset(_ kind: Kind) {
        for index in fine.tallies.keys { fine.tallies[index]?[kind] = nil }
        for index in coarse.tallies.keys { coarse.tallies[index]?[kind] = nil }
    }
}
