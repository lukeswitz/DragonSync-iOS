//
//  DroneDataModels.swift
//  WarDragon
//
//  Migration to SwiftData for persistent storage
//

import Foundation
import SwiftData
import CoreLocation
import OSLog

// MARK: - SwiftData Models

@Model
final class StoredDroneEncounter {
    private static let logger = Logger(subsystem: "com.wardragon", category: "StoredDroneEncounter")
    
    @Attribute(.unique) var id: String
    var firstSeen: Date
    var lastSeen: Date
    var customName: String
    var trustStatusRaw: String
    var metadata: [String: String]
    var macAddresses: [String]
    
    // Structured coordinate storage (replaces string-based metadata)
    var operatorLatitude: Double?
    var operatorLongitude: Double?
    var homeLatitude: Double?
    var homeLongitude: Double?
    
    // Cached computed values for performance
    var cachedMaxAltitude: Double = 0
    var cachedMaxSpeed: Double = 0
    var cachedAverageRSSI: Double = 0
    var cachedFlightPointCount: Int = 0
    var cachedSignatureCount: Int = 0
    
    @Relationship(deleteRule: .cascade) var flightPoints: [StoredFlightPoint] = []
    @Relationship(deleteRule: .cascade) var signatures: [StoredSignature] = []
    @Relationship(deleteRule: .cascade) var operatorLocations: [StoredOperatorLocation] = []
    @Relationship(deleteRule: .cascade) var homeLocations: [StoredHomeLocation] = []
    
    // Computed property for compatibility with legacy code
    var flightPath: [FlightPathPoint] {
        flightPoints.sorted { $0.timestamp < $1.timestamp }.map(\.pathPoint)
    }
    
    // Computed property for signature compatibility
    var signatureData: [SignatureData] {
        signatures.compactMap { sig in
            SignatureData(
                timestamp: sig.timestamp,
                rssi: sig.rssi,
                speed: sig.speed,
                height: sig.height,
                mac: sig.mac
            )
        }
    }
    
    // Computed property for MAC history compatibility
    var macHistory: Set<String> {
        Set(macAddresses)
    }
    
    init(id: String, 
         firstSeen: Date, 
         lastSeen: Date,
         customName: String = "",
         trustStatusRaw: String = "unknown",
         metadata: [String: String] = [:],
         macAddresses: [String] = [],
         operatorLatitude: Double? = nil,
         operatorLongitude: Double? = nil,
         homeLatitude: Double? = nil,
         homeLongitude: Double? = nil,
         flightPoints: [StoredFlightPoint] = [],
         signatures: [StoredSignature] = [],
         operatorLocations: [StoredOperatorLocation] = [],
         homeLocations: [StoredHomeLocation] = []) {
        self.id = id
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.customName = customName
        self.trustStatusRaw = trustStatusRaw
        self.metadata = metadata
        self.macAddresses = macAddresses
        self.operatorLatitude = operatorLatitude
        self.operatorLongitude = operatorLongitude
        self.homeLatitude = homeLatitude
        self.homeLongitude = homeLongitude
        self.flightPoints = flightPoints
        self.signatures = signatures
        self.operatorLocations = operatorLocations
        self.homeLocations = homeLocations
        
        self.cachedFlightPointCount = 0
        self.cachedSignatureCount = 0
        self.cachedMaxAltitude = 0
        self.cachedMaxSpeed = 0
        self.cachedAverageRSSI = 0
    }
    
    // Computed properties for easy access
    var operatorLocation: CLLocationCoordinate2D? {
        guard let lat = operatorLatitude, let lon = operatorLongitude,
              lat != 0 || lon != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    
    var homeLocation: CLLocationCoordinate2D? {
        guard let lat = homeLatitude, let lon = homeLongitude,
              lat != 0 || lon != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    
    func updateCachedStats() {
        updateCachedStats(
            pointCount: modelContext == nil ? 0 : flightPoints.count,
            maxAltitude: modelContext == nil ? 0 : flightPoints.lazy.filter { !$0.isProximityPoint }.map { $0.altitude }.max() ?? 0
        )
    }

    func updateCachedStats(pointCount: Int, maxAltitude: Double) {
        guard modelContext != nil else {
            cachedFlightPointCount = 0
            cachedSignatureCount = 0
            cachedMaxAltitude = 0
            cachedMaxSpeed = 0
            cachedAverageRSSI = 0
            return
        }
        
        cachedFlightPointCount = pointCount
        cachedSignatureCount = signatures.count
        cachedMaxAltitude = maxAltitude
        cachedMaxSpeed = signatures.lazy.map { $0.speed }.max() ?? 0
        
        let validRSSI = signatures.lazy.map { $0.rssi }.filter { $0 != 0 }
        let rssiArray = Array(validRSSI)
        cachedAverageRSSI = rssiArray.isEmpty ? 0 : rssiArray.reduce(0, +) / Double(rssiArray.count)
    }
    
    // Computed properties - now use cached values for performance
    var trustStatus: DroneSignature.UserDefinedInfo.TrustStatus {
        get {
            DroneSignature.UserDefinedInfo.TrustStatus(rawValue: trustStatusRaw) ?? .unknown
        }
        set {
            trustStatusRaw = newValue.rawValue
        }
    }
    
    var maxAltitude: Double {
        return cachedMaxAltitude
    }
    
    var maxSpeed: Double {
        return cachedMaxSpeed
    }
    
    var averageRSSI: Double {
        return cachedAverageRSSI
    }
    
    var totalFlightTime: TimeInterval {
        lastSeen.timeIntervalSince(firstSeen)
    }
    
    var headingDeg: Double {
        func parse(_ key: String) -> Double? {
            guard let raw = metadata[key]?
                .replacingOccurrences(of: "°", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  let value = Double(raw)
            else { return nil }
            return value
        }
        
        let rawHeading = parse("course") ?? parse("bearing") ?? parse("direction") ?? 0
        return (rawHeading.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }
    
    var sessionHistory: [String] {
        get {
            guard modelContext != nil else {
                Self.logger.warning("Cannot access sessionHistory for detached encounter: \(self.id)")
                return []
            }
            let historyString = metadata["sessionHistory"] ?? ""
            return historyString.components(separatedBy: ";").filter { !$0.isEmpty }
        }
        set {
            guard modelContext != nil else {
                Self.logger.warning("Cannot set sessionHistory for detached encounter: \(self.id)")
                return
            }
            metadata["sessionHistory"] = newValue.joined(separator: ";")
        }
    }
    
    // Activity log tracks when drone was actively transmitting data
    var activityLog: [ActivityLogEntry] {
        get {
            guard modelContext != nil else {
                Self.logger.warning("Cannot access activityLog for detached encounter: \(self.id)")
                // Return a fallback based on firstSeen/lastSeen if available
                if firstSeen != lastSeen {
                    return [ActivityLogEntry(startTime: firstSeen, endTime: lastSeen)]
                }
                return []
            }
            
            // Access metadata - this may return nil if the model has been faulted/deleted
            let logString = metadata["activityLog"] ?? ""
            
            let entries = logString.components(separatedBy: ";").filter { !$0.isEmpty }
            let parsedEntries = entries.compactMap { ActivityLogEntry.fromString($0) }
            
            if parsedEntries.isEmpty && (firstSeen != lastSeen || cachedFlightPointCount > 0 || cachedSignatureCount > 0) {
                if firstSeen != lastSeen {
                    return [ActivityLogEntry(startTime: firstSeen, endTime: lastSeen)]
                }
            }
            
            return parsedEntries
        }
        set {
            guard modelContext != nil else {
                Self.logger.warning("Cannot set activityLog for detached encounter: \(self.id)")
                return
            }
            
            metadata["activityLog"] = newValue.map { $0.toString() }.joined(separator: ";")
        }
    }
    
    func addCurrentSession() {
        guard modelContext != nil else {
            Self.logger.warning("Cannot add session for detached encounter: \(self.id)")
            return
        }
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH"
        let sessionKey = formatter.string(from: Date())
        var sessions = sessionHistory
        if !sessions.contains(sessionKey) {
            sessions.append(sessionKey)
            sessionHistory = sessions
            print("Added session \(sessionKey) to drone \(id)")
        }
    }
    
    // Log when drone was active (received data)
    func logActivity(timestamp: Date) {
        // Don't even check modelContext - just try and fail gracefully if the model is invalid
        // SwiftData can crash on ANY property access if the model is deleted/detached
        
        guard let logString = metadata["activityLog"] else {
            // Initialize new activity log
            metadata["activityLog"] = ActivityLogEntry(startTime: timestamp, endTime: timestamp).toString()
            return
        }
        
        // Parse existing logs
        let entries = logString.components(separatedBy: ";").filter { !$0.isEmpty }
        var parsedEntries = entries.compactMap { ActivityLogEntry.fromString($0) }
        
        // Update or append
        if let lastIndex = parsedEntries.indices.last, 
           timestamp.timeIntervalSince(parsedEntries[lastIndex].endTime) < 120 {
            parsedEntries[lastIndex].endTime = timestamp
        } else {
            parsedEntries.append(ActivityLogEntry(startTime: timestamp, endTime: timestamp))
        }
        
        // Save back
        metadata["activityLog"] = parsedEntries.map { $0.toString() }.joined(separator: ";")
    }
    
    func backfillActivityLog() {
        guard modelContext != nil else {
            Self.logger.warning("Cannot backfill activity log for detached encounter: \(self.id)")
            return
        }
        
        guard metadata["activityLog"] == nil || metadata["activityLog"]?.isEmpty == true else {
            return
        }
        
        let allTimestamps = flightPoints.map { $0.timestamp } + signatures.map { $0.timestamp }
        guard !allTimestamps.isEmpty else {
            if firstSeen != lastSeen {
                activityLog = [ActivityLogEntry(startTime: firstSeen, endTime: lastSeen)]
            }
            return
        }
        
        let sortedTimestamps = allTimestamps.sorted()
        var synthesized: [ActivityLogEntry] = []
        var currentStart = Date(timeIntervalSince1970: sortedTimestamps[0])
        var currentEnd = currentStart
        
        for i in 1..<sortedTimestamps.count {
            let timestamp = Date(timeIntervalSince1970: sortedTimestamps[i])
            let gap = timestamp.timeIntervalSince(currentEnd)
            
            if gap > 120 {
                synthesized.append(ActivityLogEntry(startTime: currentStart, endTime: currentEnd))
                currentStart = timestamp
                currentEnd = timestamp
            } else {
                currentEnd = timestamp
            }
        }
        
        synthesized.append(ActivityLogEntry(startTime: currentStart, endTime: currentEnd))
        activityLog = synthesized
    }
}

@Model
final class StoredFlightPoint {
    var latitude: Double
    var longitude: Double
    var altitude: Double
    var timestamp: TimeInterval
    var homeLatitude: Double?
    var homeLongitude: Double?
    var isProximityPoint: Bool
    var proximityRssi: Double?
    var proximityRadius: Double?
    
    // Movement vector data from DroneSignature
    var heading: Double?
    var groundSpeed: Double?
    var verticalSpeed: Double?
    var climbRate: Double?
    var turnRate: Double?
    
    // Height info from DroneSignature
    var heightAboveGround: Double?
    var heightAboveTakeoff: Double?
    var heightReferenceType: String?
    var heightConsistencyScore: Double?
    
    @Relationship(inverse: \StoredDroneEncounter.flightPoints) 
    var encounter: StoredDroneEncounter?
    
    init(latitude: Double,
         longitude: Double,
         altitude: Double,
         timestamp: TimeInterval,
         homeLatitude: Double? = nil,
         homeLongitude: Double? = nil,
         isProximityPoint: Bool = false,
         proximityRssi: Double? = nil,
         proximityRadius: Double? = nil,
         heading: Double? = nil,
         groundSpeed: Double? = nil,
         verticalSpeed: Double? = nil,
         climbRate: Double? = nil,
         turnRate: Double? = nil,
         heightAboveGround: Double? = nil,
         heightAboveTakeoff: Double? = nil,
         heightReferenceType: String? = nil,
         heightConsistencyScore: Double? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.timestamp = timestamp
        self.homeLatitude = homeLatitude
        self.homeLongitude = homeLongitude
        self.isProximityPoint = isProximityPoint
        self.proximityRssi = proximityRssi
        self.proximityRadius = proximityRadius
        self.heading = heading
        self.groundSpeed = groundSpeed
        self.verticalSpeed = verticalSpeed
        self.climbRate = climbRate
        self.turnRate = turnRate
        self.heightAboveGround = heightAboveGround
        self.heightAboveTakeoff = heightAboveTakeoff
        self.heightReferenceType = heightReferenceType
        self.heightConsistencyScore = heightConsistencyScore
    }

    var pathPoint: FlightPathPoint {
        FlightPathPoint(
            latitude: latitude,
            longitude: longitude,
            altitude: altitude,
            timestamp: timestamp,
            homeLatitude: homeLatitude,
            homeLongitude: homeLongitude,
            isProximityPoint: isProximityPoint,
            proximityRssi: proximityRssi,
            proximityRadius: proximityRadius
        )
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    var homeLocation: CLLocationCoordinate2D? {
        guard let homeLat = homeLatitude,
              let homeLon = homeLongitude else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: homeLat, longitude: homeLon)
    }
}

// New model for tracking operator movement over time
@Model
final class StoredOperatorLocation {
    var latitude: Double
    var longitude: Double
    var altitude: Double?
    var timestamp: TimeInterval
    
    @Relationship(inverse: \StoredDroneEncounter.operatorLocations)
    var encounter: StoredDroneEncounter?
    
    init(latitude: Double, longitude: Double, altitude: Double? = nil, timestamp: TimeInterval) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.timestamp = timestamp
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// New model for tracking home/takeoff point changes over time
@Model
final class StoredHomeLocation {
    var latitude: Double
    var longitude: Double
    var altitude: Double?
    var timestamp: TimeInterval
    
    @Relationship(inverse: \StoredDroneEncounter.homeLocations)
    var encounter: StoredDroneEncounter?
    
    init(latitude: Double, longitude: Double, altitude: Double? = nil, timestamp: TimeInterval) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.timestamp = timestamp
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

@Model
final class StoredSignature {
    var timestamp: TimeInterval
    var rssi: Double
    var speed: Double
    var height: Double
    var mac: String?
    
    // Store serialized DroneSignature for full data retention
    var signatureData: Data?
    
    // Spoof detection result
    var isSpoofed: Bool = false
    var spoofConfidence: Double = 0.0
    var spoofReasons: [String] = []
    
    @Relationship(inverse: \StoredDroneEncounter.signatures) 
    var encounter: StoredDroneEncounter?
    
    init(timestamp: TimeInterval,
         rssi: Double,
         speed: Double,
         height: Double,
         mac: String? = nil,
         signatureData: Data? = nil,
         isSpoofed: Bool = false,
         spoofConfidence: Double = 0.0,
         spoofReasons: [String] = []) {
        self.timestamp = timestamp
        self.rssi = rssi
        self.speed = speed
        self.height = height
        self.mac = mac
        self.signatureData = signatureData
        self.isSpoofed = isSpoofed
        self.spoofConfidence = spoofConfidence
        self.spoofReasons = spoofReasons
    }
    
    var isValid: Bool {
        rssi != 0
    }
    
    // Deserialize full DroneSignature
    var fullSignature: DroneSignature? {
        guard let data = signatureData else { return nil }
        return try? JSONDecoder().decode(DroneSignature.self, from: data)
    }
}

@Model
final class StoredADSBEncounter {
    @Attribute(.unique) var id: String  // ICAO hex
    var callsign: String
    var firstSeen: Date
    var lastSeen: Date
    var maxAltitude: Double
    var minAltitude: Double
    var totalSightings: Int
    
    init(id: String,
         callsign: String,
         firstSeen: Date,
         lastSeen: Date,
         maxAltitude: Double,
         minAltitude: Double,
         totalSightings: Int) {
        self.id = id
        self.callsign = callsign
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.maxAltitude = maxAltitude
        self.minAltitude = minAltitude
        self.totalSightings = totalSightings
    }
    
    var displayName: String {
        callsign.isEmpty ? id.uppercased() : callsign
    }
    
    var duration: TimeInterval {
        lastSeen.timeIntervalSince(firstSeen)
    }
    
    var formattedDuration: String {
        let interval = duration
        if interval < 60 {
            return "\(Int(interval))s"
        } else if interval < 3600 {
            return "\(Int(interval / 60))m"
        } else {
            return "\(Int(interval / 3600))h \(Int((interval.truncatingRemainder(dividingBy: 3600)) / 60))m"
        }
    }
}

// MARK: - Migration Helper Extensions

extension StoredDroneEncounter {
    /// Convert old DroneEncounter to new SwiftData model
    static func from(legacy encounter: DroneEncounter, context: ModelContext) -> StoredDroneEncounter {
        // Build flight points array BEFORE creating the model
        let flightPoints = encounter.flightPath.map { point in
            StoredFlightPoint(
                latitude: point.latitude,
                longitude: point.longitude,
                altitude: point.altitude,
                timestamp: point.timestamp,
                homeLatitude: point.homeLatitude,
                homeLongitude: point.homeLongitude,
                isProximityPoint: point.isProximityPoint,
                proximityRssi: point.proximityRssi,
                proximityRadius: point.proximityRadius
            )
        }
        
        // Build signatures array BEFORE creating the model
        let signatures = encounter.signatures.map { sig in
            StoredSignature(
                timestamp: sig.timestamp,
                rssi: sig.rssi,
                speed: sig.speed,
                height: sig.height,
                mac: sig.mac
            )
        }
        
        // Create the stored encounter with all data at once
        let stored = StoredDroneEncounter(
            id: encounter.id,
            firstSeen: encounter.firstSeen,
            lastSeen: encounter.lastSeen,
            customName: encounter.customName,
            trustStatusRaw: encounter.trustStatus.rawValue,
            metadata: encounter.metadata,
            macAddresses: Array(encounter.macHistory),
            flightPoints: flightPoints,
            signatures: signatures
        )
        
        return stored
    }
    
    /// Convert back to legacy format (for compatibility during migration)
    /// WARNING: This is expensive for encounters with many flight points/signatures
    /// Consider using toLegacyLightweight() for list views
    func toLegacy() -> DroneEncounter {
        // Filter out invalid 0/0 coordinates (except valid proximity points)
        let validFlightPoints = flightPoints.filter { point in
            !(point.latitude == 0 && point.longitude == 0) || point.isProximityPoint
        }
        
        let flightPath = validFlightPoints.map { point in
            FlightPathPoint(
                latitude: point.latitude,
                longitude: point.longitude,
                altitude: point.altitude,
                timestamp: point.timestamp,
                homeLatitude: point.homeLatitude,
                homeLongitude: point.homeLongitude,
                isProximityPoint: point.isProximityPoint,
                proximityRssi: point.proximityRssi,
                proximityRadius: point.proximityRadius
            )
        }
        
        let sigs = signatures.compactMap { sig in
            SignatureData(
                timestamp: sig.timestamp,
                rssi: sig.rssi,
                speed: sig.speed,
                height: sig.height,
                mac: sig.mac
            )
        }
        
        return DroneEncounter(
            id: id,
            firstSeen: firstSeen,
            lastSeen: lastSeen,
            flightPath: flightPath,
            signatures: sigs,
            metadata: metadata,
            macHistory: Set(macAddresses)
        )
    }
    
    func toLegacyLightweight() -> DroneEncounter {
        guard modelContext != nil else {
            Self.logger.warning("toLegacyLightweight() called on deleted/detached encounter: \(self.id)")
            return DroneEncounter(
                id: id,
                firstSeen: firstSeen,
                lastSeen: lastSeen,
                flightPath: [],
                signatures: [],
                metadata: [:],
                macHistory: []
            )
        }
        
        let isRecentlyActive = Date().timeIntervalSince(lastSeen) < 3600
        
        let pointLimit = isRecentlyActive ? 200 : 10
        
        let validFlightPoints = flightPoints.filter { point in
            !(point.latitude == 0 && point.longitude == 0) || point.isProximityPoint
        }
        
        let recentFlightPoints = validFlightPoints
            .suffix(pointLimit)
            .map { point in
                FlightPathPoint(
                    latitude: point.latitude,
                    longitude: point.longitude,
                    altitude: point.altitude,
                    timestamp: point.timestamp,
                    homeLatitude: point.homeLatitude,
                    homeLongitude: point.homeLongitude,
                    isProximityPoint: point.isProximityPoint,
                    proximityRssi: point.proximityRssi,
                    proximityRadius: point.proximityRadius
                )
            }
        
        let signatureLimit = isRecentlyActive ? 50 : 10
        let recentSignatures = signatures
            .suffix(signatureLimit)
            .compactMap { sig in
                SignatureData(
                    timestamp: sig.timestamp,
                    rssi: sig.rssi,
                    speed: sig.speed,
                    height: sig.height,
                    mac: sig.mac
                )
            }
        
        let safeMetadata = metadata
        let safeMacAddresses = macAddresses
        
        return DroneEncounter(
            id: id,
            firstSeen: firstSeen,
            lastSeen: lastSeen,
            flightPath: recentFlightPoints,
            signatures: recentSignatures,
            metadata: safeMetadata,
            macHistory: Set(safeMacAddresses)
        )
    }
}

extension StoredADSBEncounter {
    /// Convert old ADSBEncounter to new SwiftData model
    static func from(legacy encounter: StatusViewModel.ADSBEncounter) -> StoredADSBEncounter {
        StoredADSBEncounter(
            id: encounter.id,
            callsign: encounter.callsign,
            firstSeen: encounter.firstSeen,
            lastSeen: encounter.lastSeen,
            maxAltitude: encounter.maxAltitude,
            minAltitude: encounter.minAltitude,
            totalSightings: encounter.totalSightings
        )
    }
    
    /// Convert back to legacy format
    func toLegacy() -> StatusViewModel.ADSBEncounter {
        StatusViewModel.ADSBEncounter(
            id: id,
            callsign: callsign,
            firstSeen: firstSeen,
            lastSeen: lastSeen,
            maxAltitude: maxAltitude,
            minAltitude: minAltitude,
            totalSightings: totalSightings
        )
    }
}
