import Foundation

extension Int {
    init(safe value: Double) {
        guard value.isFinite else {
            self = 0
            return
        }
        self = Int(Swift.min(Swift.max(value, -1e15), 1e15))
    }
}

extension String {
    var finiteOrZero: String {
        guard let value = Double(self), value.isFinite else { return "0.0" }
        return self
    }

    func coordinateOrZero(limit: Double) -> String {
        guard let value = Double(self), value.isFinite, abs(value) <= limit else { return "0.0" }
        return self
    }
}

extension CoTViewModel.CoTMessage {
    var sanitized: CoTViewModel.CoTMessage {
        var copy = self
        (copy.lat, copy.lon) = Self.pair(lat, lon)
        (copy.homeLat, copy.homeLon) = Self.pair(homeLat, homeLon)
        (copy.pilotLat, copy.pilotLon) = Self.pair(pilotLat, pilotLon)
        copy.alt = alt.finiteOrZero
        copy.speed = speed.finiteOrZero
        copy.vspeed = vspeed.finiteOrZero
        return copy
    }

    private static func pair(_ lat: String, _ lon: String) -> (String, String) {
        let cleanLat = lat.coordinateOrZero(limit: 90)
        let cleanLon = lon.coordinateOrZero(limit: 180)
        guard cleanLat == lat, cleanLon == lon else { return ("0.0", "0.0") }
        return (lat, lon)
    }
}
