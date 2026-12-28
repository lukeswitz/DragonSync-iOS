//
//  StatusViewModel.swift
//  WarDragon
//
//  Created by Luke on 11/18/24.
//

import Foundation
import CoreLocation
import SwiftUI
import SwiftData
import UserNotifications

@MainActor
class StatusViewModel: ObservableObject {
    @Published var statusMessages: [StatusMessage] = []
    @Published var lastStatusMessageReceived: Date?
    @Published var showESP32LocationAlert = false
    @Published var adsbEncounterHistory: [ADSBEncounter] = []
    private var locationManager = LocationManager.shared
    private var locationStopTimer: Timer?
    
    // Reference to model context for SwiftData
    var modelContext: ModelContext?
    
    // MARK: - ADS-B Encounter Tracking
    
    /// Simple ADS-B encounter record for history
    struct ADSBEncounter: Identifiable, Codable {
        let id: String  // ICAO hex
        let callsign: String
        let firstSeen: Date
        var lastSeen: Date
        var maxAltitude: Double
        var minAltitude: Double
        var totalSightings: Int
        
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
    
    /// Track an aircraft encounter
    func trackAircraft(hex: String, callsign: String?, altitude: Double?) {
        let now = Date()
        let cleanCallsign = callsign?.trimmingCharacters(in: .whitespaces) ?? ""
        
        if let index = adsbEncounterHistory.firstIndex(where: { $0.id == hex }) {
            // Update existing encounter
            var encounter = adsbEncounterHistory[index]
            encounter.lastSeen = now
            encounter.totalSightings += 1
            
            if let altitude = altitude {
                encounter.maxAltitude = max(encounter.maxAltitude, altitude)
                encounter.minAltitude = min(encounter.minAltitude, altitude)
            }
            
            adsbEncounterHistory[index] = encounter
            
            // Update in SwiftData
            if let context = modelContext {
                let predicate = #Predicate<StoredADSBEncounter> { stored in
                    stored.id == hex
                }
                let descriptor = FetchDescriptor(predicate: predicate)
                if let stored = try? context.fetch(descriptor).first {
                    stored.lastSeen = now
                    stored.totalSightings += 1
                    if let altitude = altitude {
                        stored.maxAltitude = max(stored.maxAltitude, altitude)
                        stored.minAltitude = min(stored.minAltitude, altitude)
                    }
                    try? context.save()
                }
            }
        } else {
            // Create new encounter
            let encounter = ADSBEncounter(
                id: hex,
                callsign: cleanCallsign,
                firstSeen: now,
                lastSeen: now,
                maxAltitude: altitude ?? 0,
                minAltitude: altitude ?? 0,
                totalSightings: 1
            )
            adsbEncounterHistory.append(encounter)
            
            // Save to SwiftData
            if let context = modelContext {
                let stored = StoredADSBEncounter(
                    id: hex,
                    callsign: cleanCallsign,
                    firstSeen: now,
                    lastSeen: now,
                    maxAltitude: altitude ?? 0,
                    minAltitude: altitude ?? 0,
                    totalSightings: 1
                )
                context.insert(stored)
                try? context.save()
            }
        }
        
        // Keep only last 500 encounters to prevent memory issues
        if adsbEncounterHistory.count > 500 {
            adsbEncounterHistory.removeFirst(adsbEncounterHistory.count - 500)
        }
    }
    
    /// Clear ADS-B encounter history
    func clearADSBHistory() {
        adsbEncounterHistory.removeAll()
        
        // Clear from SwiftData too
        if let context = modelContext {
            do {
                // Fetch all encounters fresh from context
                let descriptor = FetchDescriptor<StoredADSBEncounter>()
                let allEncounters = try context.fetch(descriptor)
                
                print("🗑️ Clearing \(allEncounters.count) ADSB encounters from SwiftData...")
                
                // Delete all
                for encounter in allEncounters {
                    context.delete(encounter)
                }
                
                // Save the deletions
                try context.save()
                
                print("Successfully cleared ADSB history")
            } catch {
                print("Failed to clear ADSB history: \(error)")
            }
        }
    }
    
    /// Stop location updates when no longer receiving data
    func stopLocationUpdatesIfNeeded() {
        // Stop location updates if we haven't received a message recently
        if !isSystemOnline {
            locationManager.stopLocationUpdates()
            print("DEBUG:  StatusViewModel: Stopped location updates (system offline)")
        }
    }
    
    /// Load ADS-B encounters from SwiftData
    func loadADSBEncounters() {
        guard let context = modelContext else { return }
        
        let descriptor = FetchDescriptor<StoredADSBEncounter>(
            sortBy: [SortDescriptor(\.lastSeen, order: .reverse)]
        )
        
        do {
            let stored = try context.fetch(descriptor)
            self.adsbEncounterHistory = stored.map { $0.toLegacy() }
        } catch {
            print("Failed to load ADSB encounters: \(error)")
        }
    }
    
    // MARK: - Status Connection Logic
    
    var isSystemOnline: Bool {
        guard let lastReceived = lastStatusMessageReceived else { return false }
        return Date().timeIntervalSince(lastReceived) < 300 // Consider offline if no message in 5min
    }
    
    var statusColor: Color {
        isSystemOnline ? .green : .red
    }
    
    var statusText: String {
        isSystemOnline ? "ONLINE" : "OFFLINE"
    }
    
    var lastReceivedText: String {
        guard let lastReceived = lastStatusMessageReceived else { return "Never" }
        
        let timeInterval = Date().timeIntervalSince(lastReceived)
        
        if timeInterval < 60 {
            return "\(Int(timeInterval))s ago"
        } else if timeInterval < 3600 {
            return "\(Int(timeInterval / 60))m ago"
        } else if timeInterval < 86400 {
            return "\(Int(timeInterval / 3600))h ago"
        } else {
            return "\(Int(timeInterval / 86400))d ago"
        }
    }
    
    struct StatusMessage: Identifiable  {
        var id: String { serialNumber }  // Use serial number as unique ID
        let uid: String
        var serialNumber: String
        var timestamp: Double
        var gpsData: GPSData
        var systemStats: SystemStats
        var antStats: ANTStats
        
        
        struct GPSData {
            var latitude: Double
            var longitude: Double
            var altitude: Double
            var speed: Double
            
            var coordinate: CLLocationCoordinate2D {
                CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            }
        }
        
        struct SystemStats {
            var cpuUsage: Double
            var memory: MemoryStats
            var disk: DiskStats
            var temperature: Double
            var uptime: Double
            
            struct MemoryStats {
                var total: Int64
                var available: Int64
                var percent: Double
                var used: Int64
                var free: Int64
                var active: Int64
                var inactive: Int64
                var buffers: Int64
                var cached: Int64
                var shared: Int64
                var slab: Int64
            }
            
            struct DiskStats {
                var total: Int64
                var used: Int64
                var free: Int64
                var percent: Double
            }
        }
        
        struct ANTStats {
            var plutoTemp: Double
            var zynqTemp: Double
        }
    }
    
    // MARK: - Message Management
    
    func addStatusMessage(_ message: StatusMessage) {
        let processedMessage = processStatusMessage(message)
        
        // Check if we already have a message from this device
        if let index = statusMessages.firstIndex(where: { $0.serialNumber == processedMessage.serialNumber }) {
            // Update existing message
            statusMessages[index] = processedMessage
            print("Updated existing status message for \(processedMessage.serialNumber)")
        } else {
            // Add new message
            statusMessages.append(processedMessage)
            print("➕ Added new status message for \(processedMessage.serialNumber)")
        }
        
        lastStatusMessageReceived = Date()
        
        // Start location updates if needed (we're actually receiving messages)
        if Settings.shared.useUserLocationForStatus {
            locationManager.startLocationUpdates()
            resetLocationStopTimer()
        }
        
        // Debug log to verify antStats values
        print("DEBUG StatusViewModel: Received status message with antStats - Pluto: \(processedMessage.antStats.plutoTemp)°C, Zynq: \(processedMessage.antStats.zynqTemp)°C")
        
        // Keep only the last 100 unique devices to prevent memory issues
        if statusMessages.count > 100 {
            statusMessages.removeFirst(statusMessages.count - 100)
        }
        
        checkSystemThresholds(processedMessage)
        sendRegularStatusIfDue(processedMessage)
    }
    
    /// Reset the timer that stops location updates when idle
    private func resetLocationStopTimer() {
        locationStopTimer?.invalidate()
        locationStopTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stopLocationUpdatesIfNeeded()
            }
        }
    }
    
    private func processStatusMessage(_ message: StatusMessage) -> StatusMessage {
        var processedMessage = message
        
        if needsLocationSubstitution(message) {
            if !Settings.shared.hasShownStatusLocationPrompt {
                DispatchQueue.main.async { self.showESP32LocationAlert = true }
            }
            
            if Settings.shared.useUserLocationForStatus, let userLocation = locationManager.userLocation {
                processedMessage.gpsData.latitude = userLocation.coordinate.latitude
                processedMessage.gpsData.longitude = userLocation.coordinate.longitude
                processedMessage.gpsData.altitude = userLocation.altitude
                processedMessage.gpsData.speed = max(0, userLocation.speed)
            }
        }
        return processedMessage
    }

    private func needsLocationSubstitution(_ message: StatusMessage) -> Bool {
        let isESP32 = message.serialNumber.contains("ESP32")
        let hasNoGPS = message.gpsData.latitude == 0.0 && message.gpsData.longitude == 0.0
        return isESP32 || hasNoGPS
    }
    
    private func checkSystemThresholds(_ message: StatusMessage) {
        let settings = Settings.shared
        guard settings.systemWarningsEnabled else { return }

        let stats = message.systemStats
        let memoryLimit = settings.memoryWarningThreshold * 100

        if stats.cpuUsage > settings.cpuWarningThreshold {
            sendThresholdAlert(.cpuAlert, "High CPU Usage", "CPU usage is at \(Int(safe: stats.cpuUsage))%", from: message)
        }
        if stats.memory.percent > memoryLimit {
            sendThresholdAlert(.memoryAlert, "High Memory Usage", "Memory usage is at \(Int(safe: stats.memory.percent))%", from: message)
        }
        if stats.temperature > settings.tempWarningThreshold {
            sendThresholdAlert(.temperatureAlert, "High Temperature", "System temperature is at \(Int(safe: stats.temperature))°C", from: message)
        }
        if message.antStats.plutoTemp > settings.plutoTempThreshold {
            sendThresholdAlert(.temperatureAlert, "High Pluto Temperature", "Pluto temperature is at \(Int(safe: message.antStats.plutoTemp))°C", from: message)
        }
        if message.antStats.zynqTemp > settings.zynqTempThreshold {
            sendThresholdAlert(.temperatureAlert, "High Zynq Temperature", "Zynq temperature is at \(Int(safe: message.antStats.zynqTemp))°C", from: message)
        }
    }

    /// Sends each kind of alert at most once every 5 minutes per device
    private func sendThresholdAlert(_ event: WebhookEvent, _ title: String, _ body: String, from message: StatusMessage) {
        let settings = Settings.shared
        let notify = settings.notificationsEnabled && settings.statusNotificationsEnabled
            && settings.statusNotificationInterval != .never
            && (settings.statusNotificationThresholds || settings.statusNotificationInterval == .thresholdOnly)
        guard notify || settings.webhooksEnabled else { return }

        let key = "\(message.serialNumber)-\(title)"
        let now = Date()
        lastNotificationSent = lastNotificationSent.filter { now.timeIntervalSince($0.value) < 300 }
        guard lastNotificationSent[key] == nil else { return }
        lastNotificationSent[key] = now

        if notify { deliver(title, body, identifier: key) }
        sendStatusWebhook(event, title, body, from: message)
    }

    private func sendRegularStatusIfDue(_ message: StatusMessage) {
        let settings = Settings.shared
        guard settings.shouldSendStatusNotification(),
              settings.notificationsEnabled || settings.webhooksEnabled else { return }
        settings.lastStatusNotificationTime = Date()

        let stats = message.systemStats
        let title = "System Status"
        let body = "CPU: \(Int(safe: stats.cpuUsage))%, Memory: \(Int(safe: stats.memory.percent))%, Temp: \(Int(safe: stats.temperature))°C"
        if settings.notificationsEnabled { deliver(title, body, identifier: "status-\(message.serialNumber)") }
        sendStatusWebhook(.systemAlert, title, body, from: message)
    }

    private func deliver(_ title: String, _ body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { error in
            if let error {
                print("Status notification failed: \(error)")
            } else {
                print("Status notification sent: \(title)")
            }
        }
    }

    private func sendStatusWebhook(_ event: WebhookEvent, _ title: String, _ body: String, from message: StatusMessage) {
        func finite(_ value: Double) -> Double { value.isFinite ? value : 0 }
        WebhookManager.shared.sendWebhook(event: event, data: [
            "title": title,
            "message": body,
            "serial_number": message.serialNumber,
            "cpu_usage": finite(message.systemStats.cpuUsage),
            "memory_usage": finite(message.systemStats.memory.percent),
            "temperature": finite(message.systemStats.temperature),
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ])
    }

    private var lastNotificationSent: [String: Date] = [:]
}


