//
//  DroneDetailView.swift
//  WarDragon
//
//  Created by Luke on 11/18/24.
//

import SwiftUI
import MapKit
import CoreLocation

struct DroneDetailView: View {
    let message: CoTViewModel.CoTMessage
    let flightPath: [CLLocationCoordinate2D]
    var cotViewModel: CoTViewModel
    @State private var mapCameraPosition: MapCameraPosition
    @State private var showAllLocations = true
    @State private var showFlightPath = true
    @State private var selectedMapStyle: MapStyleOption = .standard
    
    // FAA Lookup states
    @State private var showingFAAInfo = false
    @State private var showingFAAError = false
    @State private var faaData: [String: Any]?
    @State private var faaError: String?
    @State private var isLoadingFAA = false
    @StateObject private var faaService = FAAService.shared
    @State private var resolvedFlightPath: [CLLocationCoordinate2D] = []
    @State private var resolvedAlertRings: [CoTViewModel.AlertRing] = []
    
    enum MapStyleOption {
        case standard
        case hybrid
        case satellite
        
        var mapStyle: MapStyle {
            switch self {
            case .standard: return .standard
            case .hybrid: return .hybrid
            case .satellite: return .imagery
            }
        }
    }
    
    init(message: CoTViewModel.CoTMessage, flightPath: [CLLocationCoordinate2D], cotViewModel: CoTViewModel) {
        self.message = message
        self.flightPath = flightPath
        self.cotViewModel = cotViewModel
        
        if message.isFPVDetection {
            let initialRings = cotViewModel.alertRings.filter { $0.droneId == message.uid }
            if let ring = initialRings.first {
                let span = MKCoordinateSpan(
                    latitudeDelta: max(ring.radius / 55000, 0.01),
                    longitudeDelta: max(ring.radius / 55000, 0.01)
                )
                let region = MKCoordinateRegion(center: ring.centerCoordinate, span: span)
                _mapCameraPosition = State(initialValue: .region(region))
            } else {
                _mapCameraPosition = State(initialValue: .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
                    )
                ))
            }
        } else {
            let allCoordinates = Self.getAllRelevantCoordinates(message: message, flightPath: flightPath)
            
            if allCoordinates.isEmpty {
                _mapCameraPosition = State(initialValue: .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
                    )
                ))
            } else {
                let region = Self.calculateRegionForCoordinates(allCoordinates)
                _mapCameraPosition = State(initialValue: .region(region))
            }
        }
    }

    //MARK: - Main Detail View

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Show sections of details
                
                mapSection
            
                droneInfoSection
                
                locationDetailsSection
                
                if !flightPath.isEmpty {
                    flightPathStatsSection
                }
                
                // Signal information
                signalInfoSection
                
                // Raw data section
                rawDataSection
            }
            .padding()
        }
        .navigationTitle(message.uid)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingFAAInfo) {
            if let data = faaData {
                NavigationStack {
                    FAAInfoView(faaData: data)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    showingFAAInfo = false
                                }
                            }
                        }
                        .navigationTitle("FAA Lookup")
                        .navigationBarTitleDisplayMode(.inline)
                }
                .presentationDetents([.height(350)])
                .presentationDragIndicator(.visible)
            }
        }
        .alert("FAA Lookup Error", isPresented: $showingFAAError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(faaError ?? "Unknown error occurred")
        }
    }
    
    // MARK: - FAA Lookup
    
    private func triggerFAALookup() {
        guard let mac = message.mac else { return }
        let remoteId = message.uid.replacingOccurrences(of: "drone-", with: "")
        
        isLoadingFAA = true
        Task {
            if let data = await faaService.queryFAAData(mac: mac, remoteId: remoteId) {
                faaData = data
                showingFAAInfo = true
            } else if let error = faaService.error {
                faaError = error
                showingFAAError = true
            }
            isLoadingFAA = false
        }
    }
    
    private var mapSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text(message.isFPVDetection ? "Signal Range Map" : "Flight Map")
                    .font(.headline)
                Spacer()
                
                Menu {
                    Button {
                        selectedMapStyle = .standard
                    } label: {
                        Label("Standard", systemImage: selectedMapStyle == .standard ? "checkmark" : "map")
                    }
                    
                    Button {
                        selectedMapStyle = .hybrid
                    } label: {
                        Label("Hybrid", systemImage: selectedMapStyle == .hybrid ? "checkmark" : "map.fill")
                    }
                    
                    Button {
                        selectedMapStyle = .satellite
                    } label: {
                        Label("Satellite", systemImage: selectedMapStyle == .satellite ? "checkmark" : "globe.americas.fill")
                    }
                } label: {
                    Image(systemName: "map")
                        .foregroundStyle(Color.primary)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial)
                        .cornerRadius(8)
                }
                
                if !message.isFPVDetection {
                    Button {
                        showAllLocations.toggle()
                    } label: {
                        Text(showAllLocations ? "Drone Only" : "Show All")
                            .foregroundStyle(Color.primary)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial)
                            .cornerRadius(8)
                    }
                    
                    Button {
                        showFlightPath.toggle()
                    } label: {
                        Label(showFlightPath ? "Hide Path" : "Show Path", systemImage: showFlightPath ? "eye.slash" : "eye")
                            .foregroundStyle(Color.primary)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial)
                            .cornerRadius(8)
                    }
                }
            }

            Map(position: $mapCameraPosition) {
                if message.isFPVDetection {
                    let alertRings = cotViewModel.alertRings.filter { $0.droneId == message.uid }
                    ForEach(alertRings) { ring in
                        MapCircle(center: ring.centerCoordinate, radius: ring.radius)
                            .foregroundStyle(.orange.opacity(0.1))
                            .stroke(.orange, lineWidth: 3)
                        
                        Annotation("Monitor", coordinate: ring.centerCoordinate) {
                            ZStack {
                                Circle()
                                    .fill(.orange)
                                    .frame(width: 34, height: 34)
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .foregroundStyle(.white)
                                    .font(.title2)
                            }
                        }
                        
                        Annotation("FPV \(message.fpvFrequency ?? 0)MHz", coordinate: ring.centerCoordinate) {
                            VStack {
                                Text("FPV Signal")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                Text("\(Int(ring.radius))m radius")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            .padding(6)
                            .background(.ultraThinMaterial)
                            .cornerRadius(6)
                        }
                    }
                } else {
                    if let pt = message.coordinate {
                        Annotation("Drone", coordinate: pt) {
                            ZStack {
                                Circle()
                                    .fill(.blue)
                                    .frame(width: 30, height: 30)
                                Image(systemName: "airplane")
                                    .resizable()
                                    .frame(width: 18, height: 18)
                                    .rotationEffect(.degrees(message.headingDeg - 90))
                                    .foregroundStyle(.white)
                            }
                        }
                    }

                    if showAllLocations, let lat = Double(message.homeLat),
                       let lon = Double(message.homeLon),
                       lat != 0 || lon != 0 {
                        Annotation("Takeoff", coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)) {
                            ZStack {
                                Circle()
                                    .fill(.green)
                                    .frame(width: 30, height: 30)
                                Image(systemName: "house.fill")
                                    .foregroundStyle(.white)
                                    .font(.body)
                            }
                        }
                    }

                    if showAllLocations, let plat = Double(message.pilotLat),
                       let plon = Double(message.pilotLon),
                       plat != 0 || plon != 0 {
                        Annotation("Pilot", coordinate: CLLocationCoordinate2D(latitude: plat, longitude: plon)) {
                            ZStack {
                                Circle()
                                    .fill(.orange)
                                    .frame(width: 30, height: 30)
                                Image(systemName: "person.fill")
                                    .foregroundStyle(.white)
                                    .font(.body)
                            }
                        }
                    }

                    if showFlightPath && resolvedFlightPath.count > 1 {
                        MapPolyline(coordinates: DetectionViewCache.shared.smooth(resolvedFlightPath))
                            .stroke(.purple, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }

                    ForEach(resolvedAlertRings) { ring in
                        MapCircle(center: ring.centerCoordinate, radius: ring.radius)
                            .stroke(.red.opacity(0.2), lineWidth: 2)
                    }
                }
            }
            .mapStyle(selectedMapStyle.mapStyle)
            .frame(height: 300)
            .cornerRadius(12)
            .task(id: message.uid) {
                refreshFlightPath()
                refreshAlertRings()
            }
            .onChange(of: message.lastUpdated) {
                refreshFlightPath()
                refreshAlertRings()
                keepDroneInView()
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("DroneInfoUpdated"))) { _ in
                refreshFlightPath()
            }
            .onReceive(NotificationCenter.default.publisher(for: DetectionViewCache.pathLoaded)) { note in
                guard note.userInfo?["droneId"] as? String == message.uid else { return }
                refreshFlightPath()
            }
        }
    }

    private var trace: FlightTrace {
        let stored = DetectionViewCache.shared.trace(for: message.uid)
        return stored.pointCount > 0 ? stored : FlightTrace(flightPath)
    }

    private func refreshFlightPath() {
        let stored = trace.coordinates
        let same = stored.count == resolvedFlightPath.count
            && zip(stored, resolvedFlightPath).allSatisfy {
                $0.latitude == $1.latitude && $0.longitude == $1.longitude
            }
        if !same {
            resolvedFlightPath = stored
        }
    }

    private func keepDroneInView() {
        guard !message.isFPVDetection, !mapCameraPosition.positionedByUser,
              let drone = message.coordinate, let region = mapCameraPosition.region else { return }
        let isInView = abs(drone.latitude - region.center.latitude) < region.span.latitudeDelta * 0.45
            && abs(drone.longitude - region.center.longitude) < region.span.longitudeDelta * 0.45
        guard !isInView else { return }
        let shown = showAllLocations
            ? Self.getAllRelevantCoordinates(message: message, flightPath: resolvedFlightPath)
            : resolvedFlightPath + [drone]
        withAnimation {
            mapCameraPosition = .region(Self.calculateRegionForCoordinates(shown))
        }
    }

    private func refreshAlertRings() {
        let next = cotViewModel.alertRings.filter { $0.droneId == message.uid }
        let same = next.count == resolvedAlertRings.count
            && zip(next, resolvedAlertRings).allSatisfy { $0.id == $1.id && $0.radius == $1.radius }
        if !same {
            resolvedAlertRings = next
        }
    }

    private var droneInfoSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Drone Information")
                    .font(.headline)
                Spacer()
                
                // Add FAA lookup button for eligible drones
                if !message.isFPVDetection && 
                   (message.idType.contains("Serial Number") ||
                    message.idType.contains("ANSI") ||
                    message.idType.contains("CTA-2063-A")) {
                    Button(action: triggerFAALookup) {
                        HStack(spacing: 4) {
                            if isLoadingFAA {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "airplane.departure")
                            }
                            Text("FAA Lookup")
                                .font(.caption)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .disabled(isLoadingFAA || message.mac == nil)
                }
            }
            
            VStack(spacing: 4) {
                DroneInfoRow(title: "Type", value: message.type)
                DroneInfoRow(title: "ID", value: message.id)
                DroneInfoRow(title: "ID Type", value: message.idType)
                
                // FPV specific information
                if message.isFPVDetection {
                    if let frequency = message.fpvFrequency {
                        DroneInfoRow(title: "Frequency", value: "\(frequency) MHz")
                    }
                    if let bandwidth = message.fpvBandwidth {
                        DroneInfoRow(title: "Bandwidth", value: bandwidth)
                    }
                    if let source = message.fpvSource {
                        DroneInfoRow(title: "Detection Source", value: source)
                    }
                } else {
                    // Regular drone information
                    if !message.description.isEmpty {
                        DroneInfoRow(title: "Description", value: message.description)
                    }
                    if !message.selfIDText.isEmpty {
                        DroneInfoRow(title: "Self-ID", value: message.selfIDText)
                    }
                }
                
                if let manufacturer = message.manufacturer {
                    DroneInfoRow(title: "Manufacturer", value: manufacturer)
                }
                
                // Display FAA RID enrichment if available
                if message.ridLookupSuccess {
                    Divider()
                    if let make = message.ridMake, let model = message.ridModel {
                        DroneInfoRow(title: "FAA Registration", value: "\(make) \(model)")
                    }
                    if let source = message.ridSource {
                        DroneInfoRow(title: "RID Source", value: source.uppercased())
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    if let tracking = message.ridTracking {
                        DroneInfoRow(title: "Tracking Status", value: tracking)
                            .font(.caption2)
                            .foregroundColor(tracking.lowercased() == "active" ? .green : .orange)
                    }
                    if let status = message.ridStatus {
                        DroneInfoRow(title: "Registration Status", value: status)
                            .font(.caption2)
                            .foregroundColor(status.lowercased() == "valid" ? .green : .red)
                    }
                }
                
                // Display detection metadata
                if let seenBy = message.seenBy {
                    Divider()
                    DroneInfoRow(title: "Detected By", value: seenBy)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.secondarySystemBackground))
            )
        }
    }

    private var locationDetailsSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Location Details")
                    .font(.headline)
                Spacer()
            }
            
            VStack(spacing: 4) {
                if message.isFPVDetection {
                    // FPV doesn't have location data
                    DroneInfoRow(title: "Current Position", value: "0, 0")
                    DroneInfoRow(title: "Altitude", value: "0 m")
                    DroneInfoRow(title: "Speed", value: "0 m/s")
                    DroneInfoRow(title: "Vertical Speed", value: "0 m/s")
                    
                    Text("FPV signals do not provide location data")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                } else {
                    // Regular drone location data
                    DroneInfoRow(title: "Current Position", value: "\(message.lat), \(message.lon)")
                    
                    if let formattedAlt = message.formattedAltitude {
                        DroneInfoRow(title: "Altitude", value: formattedAlt)
                    } else {
                        DroneInfoRow(title: "Altitude", value: "\(message.alt) m")
                    }
                    
                    if let formattedHeight = message.formattedHeight {
                        DroneInfoRow(title: "Height AGL", value: formattedHeight)
                    }
                    
                    if message.speed != "0.0" && !message.speed.isEmpty {
                        DroneInfoRow(title: "Speed", value: "\(message.speed) m/s")
                    }
                    
                    if message.vspeed != "0.0" && !message.vspeed.isEmpty {
                        DroneInfoRow(title: "Vertical Speed", value: "\(message.vspeed) m/s")
                    }
                    
                    // Track data from CoT messages
                    if message.headingDeg != 0.0 {
                        DroneInfoRow(title: "Heading", value: String(format: "%.1f°", message.headingDeg))
                    }
                    
                    if let trackSpeed = message.trackSpeedFormatted {
                        DroneInfoRow(title: "Track Speed", value: trackSpeed)
                    }

                    Divider()
                    
                    // Home location
                    if message.homeLat != "0.0" && message.homeLon != "0.0" {
                        DroneInfoRow(title: "Home Location", value: "\(message.homeLat), \(message.homeLon)")
                    }
                    
                    // Pilot location
                    if message.pilotLat != "0.0" && message.pilotLon != "0.0" {
                        DroneInfoRow(title: "Pilot Location", value: "\(message.pilotLat), \(message.pilotLon)")
                    }
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.secondarySystemBackground))
            )
        }
    }

    private var signalInfoSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Signal Information")
                    .font(.headline)
                Spacer()
            }
            
            VStack(spacing: 4) {
                if message.isFPVDetection {
                    // FPV specific signal information
                    if let fpvRSSI = message.fpvRSSI {
                        DroneInfoRow(title: "Signal Strength", value: String(format: "%.1f", fpvRSSI))
                    } else if let rssi = message.rssi {
                        DroneInfoRow(title: "RSSI", value: "\(rssi) dBm")
                    }
                    
                    if let timestamp = message.fpvTimestamp {
                        DroneInfoRow(title: "Last Detection", value: formatTimestamp(timestamp))
                    }
                } else {
                    // Regular drone signal information
                    if let rssi = message.rssi {
                        DroneInfoRow(title: "RSSI", value: "\(rssi) dBm")
                    }
                    
                    if let mac = message.mac {
                        DroneInfoRow(title: "MAC Address", value: mac)
                    }
                    
                    if let freqHz = message.freq {
                        // Backend sends frequency in Hz, convert to MHz for display
                        let freqMHz = freqHz / 1_000_000
                        DroneInfoRow(title: "Frequency", value: String(format: "%.2f MHz", freqMHz))
                    }
                    
                    if let obs = message.observedAt {
                        DroneInfoRow(title: "Observed At", value: {
                            let date = Date(timeIntervalSince1970: obs)
                            let formatter = DateFormatter()
                            formatter.dateStyle = .none
                            formatter.timeStyle = .medium
                            return formatter.string(from: date)
                        }())
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    
                    if let ridts = message.ridTimestamp, ridts != message.timestamp {
                        DroneInfoRow(title: "RID Timestamp", value: ridts)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    
                    // Show MAC randomization if detected
                    if let macs = cotViewModel.macIdHistory[message.uid], macs.count > 1 {
                        DroneInfoRow(title: "MAC Randomization", value: "Detected (\(macs.count) MACs)")
                    }
                }
                
                // Show signal sources if available (common to both)
                if !message.signalSources.isEmpty {
                    DroneInfoRow(title: "Signal Sources", value: "\(message.signalSources.count)")
                    
                    // Show signal source details
                    ForEach(Array(message.signalSources.enumerated()), id: \.offset) { index, source in
                        HStack {
                            Text(source.type.rawValue.capitalized)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(source.rssi) dBm")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.leading, 16)
                    }
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.secondarySystemBackground))
            )
        }
    }

    private var flightPathStatsSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Flight Path Statistics")
                    .font(.headline)
                Spacer()
            }
            
            VStack(spacing: 4) {
                if message.isFPVDetection {
                    // FPV doesn't have flight path
                    DroneInfoRow(title: "Total Points", value: "0")
                    DroneInfoRow(title: "Total Distance", value: "0.0 m")
                    DroneInfoRow(title: "Area Covered", value: "0 m × 0 m")
                    
                    Text("FPV signals do not provide flight path data")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                } else {
                    let trace = trace
                    DroneInfoRow(title: "Total Points", value: "\(trace.pointCount)")

                    if trace.pointCount > 1 {
                        DroneInfoRow(title: "Total Distance", value: String(format: "%.1f m", trace.distance))

                        if let bounds = calculateFlightBounds(trace) {
                            DroneInfoRow(
                                title: "Area Covered",
                                value: String(format: "%.0f m × %.0f m", bounds.northSouthSpan, bounds.eastWestSpan)
                            )
                        }
                    }
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.secondarySystemBackground))
            )
        }
    }

    // Helper method to format FPV timestamps
    private func formatTimestamp(_ timestamp: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'"
        formatter.timeZone = TimeZone(identifier: "UTC")
        
        if let date = formatter.date(from: timestamp) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .none
            displayFormatter.timeStyle = .medium
            return displayFormatter.string(from: date)
        }
        
        return timestamp
    }
    
    
    private var rawDataSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Raw Data")
                    .font(.headline)
                Spacer()
            }
            
            ScrollView(.horizontal, showsIndicators: false) {
                Text(formatRawMessage())
                    .font(.system(.caption, design: .monospaced))
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.tertiarySystemBackground))
            )
        }
    }
    
    // MARK: - Helper Methods
    
    private static func getAllRelevantCoordinates(message: CoTViewModel.CoTMessage, flightPath: [CLLocationCoordinate2D]) -> [CLLocationCoordinate2D] {
        var coordinates: [CLLocationCoordinate2D] = []
        
        if message.isFPVDetection {
            // For FPV, we don't have drone coordinates, but we might have monitor location from alert ring
            return [] // Will be handled by updateMapRegion for FPV
        }
        
        // Current drone position
        if let droneCoordinate = message.coordinate {
            coordinates.append(droneCoordinate)
        }
        
        // Home location
        if let homeLat = Double(message.homeLat),
           let homeLon = Double(message.homeLon),
           homeLat != 0 || homeLon != 0 {
            coordinates.append(CLLocationCoordinate2D(latitude: homeLat, longitude: homeLon))
        }
        
        // Pilot location
        if let pilotLat = Double(message.pilotLat),
           let pilotLon = Double(message.pilotLon),
           pilotLat != 0 || pilotLon != 0 {
            coordinates.append(CLLocationCoordinate2D(latitude: pilotLat, longitude: pilotLon))
        }
        
        // Flight path
        coordinates.append(contentsOf: flightPath)
        
        return coordinates
    }
    
    private static func calculateRegionForCoordinates(_ coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
            )
        }
        
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        
        let minLat = latitudes.min() ?? 0
        let maxLat = latitudes.max() ?? 0
        let minLon = longitudes.min() ?? 0
        let maxLon = longitudes.max() ?? 0
        
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        
        let deltaLat = max((maxLat - minLat) * 1.3, 0.01) // Add 30% padding, minimum 0.01°
        let deltaLon = max((maxLon - minLon) * 1.3, 0.01)
        
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: deltaLat, longitudeDelta: deltaLon)
        )
    }
    
    private func calculateFlightBounds(_ trace: FlightTrace) -> (northSouthSpan: Double, eastWestSpan: Double)? {
        guard let latitudes = trace.latitudeRange, let longitudes = trace.longitudeRange else { return nil }
        let latDelta = latitudes.upperBound - latitudes.lowerBound
        let lonDelta = longitudes.upperBound - longitudes.lowerBound
        let midLatitude = (latitudes.upperBound + latitudes.lowerBound) / 2
        let metersPerDegree = 111_000.0
        let metersPerDegreeLon = metersPerDegree * cos(midLatitude * .pi / 180)
        let northSouthSpan = latDelta * metersPerDegree
        let eastWestSpan = lonDelta * metersPerDegreeLon
        return (northSouthSpan, eastWestSpan)
    }



    private func formatRawMessage() -> String {
        // First priority: show the original raw string if available
        if let originalRaw = message.originalRawString, !originalRaw.isEmpty {
            // Try to format it as JSON if it is JSON
            if let data = originalRaw.data(using: .utf8),
               let jsonObject = try? JSONSerialization.jsonObject(with: data),
               let prettyData = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.prettyPrinted]),
               let prettyString = String(data: prettyData, encoding: .utf8) {
                return prettyString
            }
            // Otherwise return as-is
            return originalRaw
        }
        
        // Fallback to FPV data construction (if FPV)
        if message.isFPVDetection {
            // Format FPV raw data more cleanly
            var fpvData: [String: Any] = [:]
            
            if let frequency = message.fpvFrequency {
                fpvData["frequency"] = frequency
            }
            if let rssi = message.fpvRSSI {
                fpvData["signal_strength"] = rssi
            }
            if let bandwidth = message.fpvBandwidth {
                fpvData["bandwidth"] = bandwidth
            }
            if let source = message.fpvSource {
                fpvData["detection_source"] = source
            }
            if let timestamp = message.fpvTimestamp {
                fpvData["timestamp"] = timestamp
            }
            
            if let jsonData = try? JSONSerialization.data(withJSONObject: fpvData, options: [.prettyPrinted]),
               let jsonString = String(data: jsonData, encoding: .utf8) {
                return jsonString
            }
        }
        
        // Final fallback to rawMessage dictionary
        if let jsonData = try? JSONSerialization.data(withJSONObject: message.rawMessage, options: [.prettyPrinted]),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            return jsonString
        }
        
        return "No raw data available"
    }
}

struct DroneInfoRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption)
                .fontWeight(.medium)
        }
    }
}
