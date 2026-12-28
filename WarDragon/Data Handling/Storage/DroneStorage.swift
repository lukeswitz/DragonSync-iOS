//
//  DroneStorage.swift
//  WarDragon
//
//  Created by Luke on 1/21/25.
//

import Foundation
import CoreLocation
import UIKit


// Models
struct DroneEncounter: Codable, Identifiable, Hashable {
    let id: String
    let firstSeen: Date
    var lastSeen: Date
    var signatures: [SignatureData]
    var metadata: [String: String]
    var macHistory: Set<String>
    private var _flightPath: [FlightPathPoint]
    
    // Computed property for flight path
    var flightPath: [FlightPathPoint] {
        get {
            return _flightPath
        }
        set {
            _flightPath = newValue
        }
    }
    
    // CodingKeys to properly map private _flightPath property
    enum CodingKeys: String, CodingKey {
        case id
        case firstSeen
        case lastSeen
        case signatures
        case metadata
        case macHistory
        case _flightPath = "flightPath"
    }
    
    var headingDeg: Double {
        func parse(_ key: String) -> Double? {
            guard let raw = metadata[key]?
                .replacingOccurrences(of: "°", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  let value = Double(raw)
            else {
                return nil
            }
            return value
        }

        let rawHeading = parse("course") ?? parse("bearing") ?? parse("direction") ?? 0
        return (rawHeading.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }

    
    // User defined name/trust status
    var customName: String {
        get { metadata["customName"] ?? "" }
        set {
            if !newValue.isEmpty {
                metadata["customName"] = newValue
            }
        }
    }

    var trustStatus: DroneSignature.UserDefinedInfo.TrustStatus {
        get {
            if let statusString = metadata["trustStatus"],
               let status = DroneSignature.UserDefinedInfo.TrustStatus(rawValue: statusString) {
                return status
            }
            return .unknown
        }
        set { metadata["trustStatus"] = newValue.rawValue }
    }
    
    var sessionHistory: [String] {
        get {
            let historyString = metadata["sessionHistory"] ?? ""
            return historyString.components(separatedBy: ";").filter { !$0.isEmpty }
        }
        set {
            metadata["sessionHistory"] = newValue.joined(separator: ";")
        }
    }
    
    // Activity log tracks when drone was actively transmitting data
    var activityLog: [ActivityLogEntry] {
        get {
            let logString = metadata["activityLog"] ?? ""
            let entries = logString.components(separatedBy: ";").filter { !$0.isEmpty }
            return entries.compactMap { ActivityLogEntry.fromString($0) }
        }
        set {
            metadata["activityLog"] = newValue.map { $0.toString() }.joined(separator: ";")
        }
    }
    
    mutating func addCurrentSession() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH"
        let sessionKey = formatter.string(from: Date())
        var sessions = sessionHistory
        if !sessions.contains(sessionKey) {
            sessions.append(sessionKey)
            sessionHistory = sessions
        }
    }
    
    // Initialize with private flight path
    init(id: String, firstSeen: Date, lastSeen: Date, flightPath: [FlightPathPoint], signatures: [SignatureData], metadata: [String: String], macHistory: Set<String>) {
        self.id = id
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self._flightPath = flightPath
        self.signatures = signatures
        self.metadata = metadata
        self.macHistory = macHistory
    }
    
    var maxAltitude: Double {
        let validAltitudes = flightPath.map { $0.altitude }.filter { $0 > 0 }
        return validAltitudes.max() ?? 0
    }

    var maxSpeed: Double {
        let validSpeeds = signatures.map { $0.speed }.filter { $0 > 0 }
        return validSpeeds.max() ?? 0
    }

    var averageRSSI: Double {
        let validRSSI = signatures.map { $0.rssi }.filter { $0 != 0 }
        guard !validRSSI.isEmpty else { return 0 }
        return validRSSI.reduce(0, +) / Double(validRSSI.count)
    }

    var totalFlightTime: TimeInterval {
        lastSeen.timeIntervalSince(firstSeen)
    }
}

struct FlightPathPoint: Codable, Hashable {
    let latitude: Double
    let longitude: Double
    let altitude: Double
    let timestamp: TimeInterval
    let homeLatitude: Double?
    let homeLongitude: Double?
    let isProximityPoint: Bool
    let proximityRssi: Double?
    let proximityRadius: Double?
    
    enum CodingKeys: String, CodingKey {
            case latitude, longitude, altitude, timestamp, homeLatitude, homeLongitude, isProximityPoint, proximityRssi, proximityRadius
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

struct ActivityLogEntry: Codable, Hashable {
    var startTime: Date
    var endTime: Date
    
    var duration: TimeInterval {
        endTime.timeIntervalSince(startTime)
    }
    
    func toString() -> String {
        let formatter = ISO8601DateFormatter()
        return "\(formatter.string(from: startTime))|\(formatter.string(from: endTime))"
    }
    
    static func fromString(_ string: String) -> ActivityLogEntry? {
        let parts = string.components(separatedBy: "|")
        guard parts.count == 2 else { return nil }
        
        let formatter = ISO8601DateFormatter()
        guard let start = formatter.date(from: parts[0]),
              let end = formatter.date(from: parts[1]) else {
            return nil
        }
        
        return ActivityLogEntry(startTime: start, endTime: end)
    }
}

struct SignatureData: Codable, Hashable {
    let timestamp: TimeInterval
    let rssi: Double
    let speed: Double
    let height: Double
    let mac: String?
    
    // Ensure the charts are not messed up by mac randos
    var isValid: Bool {
        return rssi != 0
    }
    
    init?(timestamp: TimeInterval, rssi: Double, speed: Double, height: Double, mac: String?) {
        guard rssi != 0 else { return nil } // Skip invalid data - TODO decide how lean to be here for the elusive ones
        self.timestamp = timestamp
        self.rssi = rssi
        self.speed = speed
        self.height = height
        self.mac = mac
    }
}


//MARK: - CSV Export
extension DroneEncounter {
    static func csvHeaders() -> String {
        return "First Seen,First Seen Latitude,First Seen Longitude,First Seen Altitude (m)," +
        "Last Seen,Last Seen Latitude,Last Seen Longitude,Last Seen Altitude (m)," +
        "ID,CAA Registration,Primary MAC,Flight Path Points," +
        "Max Altitude (m),Max Speed (m/s),Average RSSI (dBm)," +
        "Flight Duration (HH:MM:SS),Height (m),Manufacturer," +
        "MAC Count,MAC History,Pilot Latitude,Pilot Longitude," +
        "Takeoff Latitude,Takeoff Longitude,Activity Periods,Total Active Time (HH:MM:SS)"
    }
    
    func toCSVRow() -> String {
        var row = [String]()
        
        let formatter = ISO8601DateFormatter()
        
        // First seen data
        row.append(formatter.string(from: firstSeen))
        if let firstPoint = flightPath.first {
            row.append(String(format: "%.6f", firstPoint.latitude))
            row.append(String(format: "%.6f", firstPoint.longitude))
            row.append(String(format: "%.1f", firstPoint.altitude))
        } else {
            row.append(contentsOf: ["","",""])
        }
        
        // Last seen data
        row.append(formatter.string(from: lastSeen))
        if let lastPoint = flightPath.last {
            row.append(String(format: "%.6f", lastPoint.latitude))
            row.append(String(format: "%.6f", lastPoint.longitude))
            row.append(String(format: "%.1f", lastPoint.altitude))
        } else {
            row.append(contentsOf: ["","",""])
        }
        
        // Identifiers
        row.append(id)
        row.append(metadata["caaRegistration"] ?? "")
        row.append(macHistory.isEmpty ? "" : macHistory.first ?? "")
        
        // Flight path stats
        row.append("\(flightPath.count)")
        
        // Flight metrics
        let maxAlt = flightPath.isEmpty ? 0 : flightPath.map { $0.altitude }.max() ?? 0
        row.append(String(format: "%.1f", maxAlt))
        
        let maxSpeed = signatures.isEmpty ? 0 : signatures.map { $0.speed }.max() ?? 0
        row.append(String(format: "%.1f", maxSpeed))
        
        let avgRssi = signatures.isEmpty ? 0 : signatures.map { $0.rssi }.reduce(0, +) / Double(signatures.count)
        row.append(String(format: "%.1f", avgRssi))
        
        // Flight duration
        let duration = lastSeen.timeIntervalSince(firstSeen)
        let hours = Int(duration) / 3600
        let minutes = Int(duration) % 3600 / 60
        let seconds = Int(duration) % 60
        row.append(String(format: "%02d:%02d:%02d", hours, minutes, seconds))
        
        // Height and manufacturer
        let avgHeight = signatures.isEmpty ? 0 : signatures.map { $0.height }.reduce(0, +) / Double(signatures.count)
        row.append(String(format: "%.1f", avgHeight))
        row.append(metadata["manufacturer"] ?? "")
        
        // MAC info
        row.append("\(macHistory.count)")
        row.append(macHistory.joined(separator: ";"))
        
        // Pilot location
        if let pilotLat = metadata["pilotLat"], let pilotLon = metadata["pilotLon"] {
            row.append(pilotLat)
            row.append(pilotLon)
        } else {
            row.append("")
            row.append("")
        }
        
        if let takeoffLat = metadata["homeLat"], let takeoffLon = metadata["homeLon"] {
            row.append(takeoffLat)
            row.append(takeoffLon)
        } else {
            row.append("")
            row.append("")
        }
        
        let activityPeriods = activityLog.count
        row.append("\(activityPeriods)")
        
        let totalActiveTime = activityLog.reduce(0) { $0 + $1.duration }
        let activeHours = Int(totalActiveTime) / 3600
        let activeMinutes = Int(totalActiveTime) % 3600 / 60
        let activeSeconds = Int(totalActiveTime) % 60
        row.append(String(format: "%02d:%02d:%02d", activeHours, activeMinutes, activeSeconds))
        
        return row.map { "\"\($0)\"" }.joined(separator: ",")
    }
}

//MARK: - Storage Manager

@MainActor
class DroneStorageManager: ObservableObject {
    static let shared = DroneStorageManager()
    var cotViewModel: CoTViewModel?
    
    // Reference to SwiftData manager (single source of truth)
    private let swiftDataManager = SwiftDataStorageManager.shared
    
    /// Returns all encounters as a dictionary for backward compatibility
    /// - Warning: This creates a new dictionary on every access. Prefer `fetchEncounter(id:)` instead.
    /// - Note: This property is deprecated and will be removed in a future version.
    @available(*, deprecated, message: "Use fetchEncounter(id:) or fetchAllEncounters() instead for better performance")
    var encounters: [String: StoredDroneEncounter] {
        let allEncounters = swiftDataManager.fetchAllEncountersLightweight()
        var dict: [String: StoredDroneEncounter] = [:]
        for encounter in allEncounters {
            dict[encounter.id] = encounter
        }
        return dict
    }
    
    /// Fetch a specific encounter by ID (preferred method)
    func fetchEncounter(id: String) -> StoredDroneEncounter? {
        return swiftDataManager.fetchEncounter(id: id)
    }
    
    /// Fetch all encounters from SwiftData
    func fetchAllEncounters() -> [StoredDroneEncounter] {
        return swiftDataManager.fetchAllEncounters()
    }
    
    init() {
        // Migration will happen automatically in app delegate
    }
    
    // Force save (call when app goes to background)
    func forceSave() {
        swiftDataManager.forceSave()
    }
    
    nonisolated func saveEncounter(_ message: CoTViewModel.CoTMessage, monitorStatus: StatusViewModel.StatusMessage? = nil) {
        Task { @MainActor in
            swiftDataManager.saveEncounter(message, monitorStatus: monitorStatus)
        }
    }

    func markAsDoNotTrack(id: String) {
        swiftDataManager.markAsDoNotTrack(id: id)
    }
    
    //MARK: - Storage Functions/CRUD
    
    func updateDroneInfo(id: String, name: String, trustStatus: DroneSignature.UserDefinedInfo.TrustStatus) {
        swiftDataManager.updateDroneInfo(id: id, name: name, trustStatus: trustStatus)
    }
    
    func deleteEncounter(id: String) {
        swiftDataManager.deleteEncounter(id: id)
    }
    
    func deleteAllEncounters() {
        swiftDataManager.deleteAllEncounters()
        
        UserDefaults.standard.removeObject(forKey: "DroneEncounters")
        UserDefaults.standard.synchronize()
        print("🗑️ Cleared UserDefaults backup")
        
        print("Deleted all encounters from SwiftData, UserDefaults, and in-memory cache")
    }
    
    func saveToStorage() {
        // No-op: SwiftData auto-saves
        swiftDataManager.forceSave()
    }
    
    func loadFromStorage() {
        // Check if migration has been completed
        let migrationCompleted = UserDefaults.standard.bool(forKey: "DataMigration_UserDefaultsToSwiftData_Completed")
        
        let swiftDataCount = swiftDataManager.countEncounters()
        print("Found \(swiftDataCount) encounters in SwiftData (not loaded into memory)")
        
        if swiftDataCount == 0 && !migrationCompleted {
            print("⚠️ SwiftData empty - migration may not be complete yet")
        } else if swiftDataCount == 0 && migrationCompleted {
            print("Migration completed - SwiftData is empty (fresh start or all deleted)")
        } else {
            print("Using \(swiftDataCount) encounters from SwiftData (lazy loading enabled)")
        }
    }
    
    func updatePilotLocation(droneId: String, latitude: Double, longitude: Double) {
        guard let storedEncounter = fetchEncounter(id: droneId) else {
            print("Encounter not found: \(droneId)")
            return
        }
        
        var metadata = storedEncounter.metadata
        metadata["pilotLat"] = String(latitude)
        metadata["pilotLon"] = String(longitude)
        
        let timestamp = Date().timeIntervalSince1970
        let pilotEntry = "\(timestamp):\(latitude),\(longitude)"
        
        if let existingHistory = metadata["pilotHistory"] {
            metadata["pilotHistory"] = existingHistory + ";" + pilotEntry
        } else {
            metadata["pilotHistory"] = pilotEntry
        }
        
        storedEncounter.metadata = metadata
        swiftDataManager.forceSave()
        
        print("Updated pilot location history for \(droneId)")
    }

    func updateHomeLocation(droneId: String, latitude: Double, longitude: Double) {
        guard let storedEncounter = fetchEncounter(id: droneId) else {
            print("Encounter not found: \(droneId)")
            return
        }
        
        var metadata = storedEncounter.metadata
        metadata["homeLat"] = String(latitude)
        metadata["homeLon"] = String(longitude)
        
        let timestamp = Date().timeIntervalSince1970
        let homeEntry = "\(timestamp):\(latitude),\(longitude)"
        
        if let existingHistory = metadata["homeHistory"] {
            metadata["homeHistory"] = existingHistory + ";" + homeEntry
        } else {
            metadata["homeHistory"] = homeEntry
        }
        
        storedEncounter.metadata = metadata
        swiftDataManager.forceSave()
        
        print("Updated home location history for \(droneId)")
    }

    private func calculateDistance(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let location1 = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let location2 = CLLocation(latitude: to.latitude, longitude: to.longitude)
        return location1.distance(from: location2)
    }

    func updateProximityPointsWithCorrectRadius() {
        swiftDataManager.fillMissingProximityRadii()
    }
    
    func exportToCSV() -> String {
        return swiftDataManager.exportToCSV()
    }
    
    func shareCSV(from viewController: UIViewController? = nil) {
        swiftDataManager.shareCSV(from: viewController)
    }
    
    class CSVDataItem: NSObject, UIActivityItemSource {
        private let fileURL: URL
        private let filename: String
        
        init(fileURL: URL, filename: String) {
            self.fileURL = fileURL
            self.filename = filename
            super.init()
        }
        
        func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
            return fileURL
        }
        
        func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
            return fileURL
        }
        
        func activityViewController(_ activityViewController: UIActivityViewController, dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String {
            return "public.comma-separated-values-text"
        }
        
        func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
            return filename
        }
        
        func activityViewController(_ activityViewController: UIActivityViewController, filenameForActivityType activityType: UIActivity.ActivityType?) -> String {
            return filename
        }
    }
}
