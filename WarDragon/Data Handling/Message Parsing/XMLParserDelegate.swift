//
//  XMLParserDelegate.swift
//  WarDragon
//
//  Created by Luke on 11/18/24.
//

import Foundation

class CoTMessageParser: NSObject, XMLParserDelegate {
    // MARK: - Properties
    var messageFormat: ZMQHandler.MessageFormat = .bluetooth
    private var rawMessage: [String: Any]?
    private var currentElement = ""
    private var currentIdType: String = "Unknown"
    private var parentElement = ""
    private var elementStack: [String] = []
    private var eventAttributes: [String: String] = [:]
    private var pointAttributes: [String: String] = [:]
    private var speed = "0.0"
    private var vspeed = "0.0"
    private var alt = "0.0"
    private var height = "0.0"
    private var pilotLat = "0.0"
    private var pilotLon = "0.0"
    private var pHomeLat = "0.0"
    private var pHomeLon = "0.0"
    private var droneDescription = ""
    private var currentValue = ""
    private var messageContent = ""
    private var remarks = ""
    private var cpuUsage: Double = 0.0
    private var bleData: [String: Any]?
    private var auxAdvInd: [String: Any]?
    private var adType: [String: Any]?
    private var aext: [String: Any]?
    private var location_protocol: String?
    private var op_status: String?
    private var height_type: String?
    private var ew_dir_segment: String?
    private var speed_multiplier: String?
    private var vertical_accuracy: String?
    private var horizontal_accuracy: String?
    private var baro_accuracy: String?
    private var speed_accuracy: String?
    private var timestamp: String?
    private var timestamp_accuracy: String?
    private var operator_id: String?
    private var operator_id_type: String?
    private var aux_rssi: Int?
    private var channel: Int?
    private var phy: Int?
    private var aa: Int?
    private var adv_mode: String?
    private var adv_mac: String?
    private var did: Int?
    private var sid: Int?
    private var index: String?
    private var runtime: String?
    var originalRawString: String?
    
    // Public method to parse JSON directly (for ZMQ messages)
    func parseJSONMessage(_ jsonData: [String: Any]) -> CoTViewModel.CoTMessage? {
        // Check if it's an array format or single object
        if let messages = jsonData["messages"] as? [[String: Any]] {
            processJSONArray(messages)
        } else {
            processSingleJSON(jsonData)
        }
        return cotMessage
    }
    
    // Public method to parse raw JSON string (handles both arrays and objects)
    func parseRawJSON(_ rawString: String) -> CoTViewModel.CoTMessage? {
        guard let jsonData = rawString.data(using: .utf8) else {
            print("DEBUG: Failed to convert string to data")
            return nil
        }
        
        do {
            // Try parsing as array first (DJI, BT/Ruko format)
            if let jsonArray = try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                print("DEBUG: Parsed JSON array with \(jsonArray.count) objects")
                processJSONArray(jsonArray)
                return cotMessage
            }
            // Try parsing as single object (ESP32 format)
            else if let jsonObject = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                print("DEBUG: Parsed JSON object")
                
                // Check if it contains an array under "messages" key
                if let messages = jsonObject["messages"] as? [[String: Any]] {
                    processJSONArray(messages)
                } else {
                    processSingleJSON(jsonObject)
                }
                return cotMessage
            }
        } catch {
            print("DEBUG: JSON parsing error: \(error)")
        }
        
        return nil
    }
    
    private var fpvFrequency: String?
    private var fpvSource: String?
    private var fpvBandwidth: String?
    private var fpvRSSI: Int?
    
    // Backend metadata fields
    private var freq: Double?
    private var seenBy: String?
    private var observedAt: Double?
    private var ridTimestamp: String?
    
    // FAA RID enrichment fields
    private var ridTracking: String?
    private var ridStatus: String?
    private var ridMake: String?
    private var ridModel: String?
    private var ridSource: String?
    private var ridLookupSuccess: Bool = false
    
    private var trackAttributes: [String: String] = [:]
    private var track_course: String?
    private var track_speed: String?
    private var track_bearing: String?
    
    private var classification: Int?
    private var system_timestamp: Int?
    private var location_status: Int?
    private var alt_pressure: Double?
    private var horiz_acc: Int?
    private var description_type: Int?
    
    private var memoryTotal: Double = 0.0
    private var memoryAvailable: Double = 0.0
    private var memoryUsed: Double = 0.0
    private var memoryFree: Double = 0.0
    private var memoryActive: Double = 0.0
    private var memoryInactive: Double = 0.0
    private var memoryPercent: Double = 0.0
    private var memoryBuffers: Double = 0.0
    private var memoryShared: Double = 0.0
    private var memorySlab: Double = 0.0
    private var memoryCached: Double = 0.0
    
    private var diskTotal: Double = 0.0
    private var diskUsed: Double = 0.0
    private var diskPercent: Double = 0.0
    private var diskFree: Double = 0.0
    
    private var temperature: Double = 0.0
    private var uptime: Double = 0.0
    
    private var plutoTemp: Double = 0.0
    private var zynqTemp: Double = 0.0
    
    private var gps_course: Double = 0.0
    private var gps_speed: Double = 0.0

    var cotMessage: CoTViewModel.CoTMessage?
    var statusMessage: StatusViewModel.StatusMessage?
    private var isStatusMessage = false
    
    private let macPrefixesByManufacturer = ZMQHandler().macPrefixesByManufacturer
    
    
    // MARK: - XMLParserDelegate
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String : String] = [:]) {
        currentElement = elementName
        currentValue = ""
        messageContent = ""
        
        elementStack.append(elementName)
        
        if elementName == "event" {
            
            eventAttributes = attributes
            remarks = ""

        } else if elementName == "point" {
            pointAttributes = attributes
            // For multicast message altitude is in hae
            if let haeAlt = attributes["hae"] {
                alt = haeAlt
            }
        } else if elementName == "track" {
            trackAttributes = attributes
            track_course   = attributes["course"]
            track_speed    = attributes["speed"]
//            print("DEBUG XML Parser: Extracted track - course: \(String(describing: track_course)), speed: \(String(describing: track_speed))")
        }
        
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentElement == "message" {
            messageContent += string
            if let jsonData = string.data(using: .utf8) {
                // Try array format first
                if let jsonArray = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                    processJSONArray(jsonArray)
                }
                // Then try single object
                else if let jsonObject = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                    processSingleJSON(jsonObject)
                }
            }
        } else if currentElement == "remarks" {
            remarks += string
        } else {
            currentValue += string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func processJSONArray(_ messages: [[String: Any]]) {
        // Check if this is an FPV Detection array first
        if let firstMessage = messages.first, firstMessage["FPV Detection"] != nil {
            print("DEBUG: Detected FPV Detection array format")
            // Process each FPV detection in the array
            for message in messages {
                if let fpvDetection = message["FPV Detection"] as? [String: Any] {
                    if let fpvMessage = processFPVDetection(fpvDetection) {
                        cotMessage = fpvMessage
                        return // Return first valid FPV detection
                    }
                }
            }
            return
        }
        
        var dronesBySerial: [String: [String: Any]] = [:]
        
        // Detect format: if first message has multiple message types, it's consolidated
        // If first message has only one message type key, it's BT split format
        let isConsolidatedFormat = messages.first.map { msg in
            let messageTypeKeys = ["Basic ID", "Location/Vector Message", "System Message", "Self-ID Message", "Operator ID Message", "Auth Message"]
            let count = messageTypeKeys.filter { msg[$0] != nil }.count
            return count > 1
        } ?? false
        
        print("DEBUG: Processing JSON array with \(messages.count) messages, consolidated format: \(isConsolidatedFormat)")
        
        if isConsolidatedFormat {
            // Process consolidated format (DJI, ESP32 array style)
            for message in messages {
                guard let basicId = message["Basic ID"] as? [String: Any],
                      let id = basicId["id"] as? String,
                      !id.isEmpty else {
                    continue
                }
                
                if dronesBySerial[id] == nil {
                    dronesBySerial[id] = [:]
                }
                
                dronesBySerial[id]?["index"] = message["index"]
                dronesBySerial[id]?["runtime"] = message["runtime"]
                
                // Store all message data 
                guard var droneData = dronesBySerial[id] else {
                    print("ERROR: dronesBySerial[\(id)] unexpectedly nil after initialization")
                    continue
                }
                storeDroneMessageData(message: message, into: &droneData)
                dronesBySerial[id] = droneData
            }
        } else {
            // Process BT split format - each array element has ONE message type
            // All elements in the burst belong to the same drone
            print("DEBUG: Processing BT split format")
            var currentDroneData: [String: Any] = [:]
            var currentDroneId: String?
            
            for (index, message) in messages.enumerated() {
                print("DEBUG: BT message \(index): \(message.keys.joined(separator: ", "))")
                
                // Extract Basic ID to get drone identifier
                if let basicId = message["Basic ID"] as? [String: Any],
                   let id = basicId["id"] as? String,
                   !id.isEmpty {
                    currentDroneId = id
                    print("DEBUG: Found drone ID: \(id)")
                }
                
                // Merge message data into current drone
                storeDroneMessageData(message: message, into: &currentDroneData)
            }
            
            // After processing all messages, add the drone to dictionary
            if let id = currentDroneId {
                currentDroneData["id"] = id
                dronesBySerial[id] = currentDroneData
                print("DEBUG: Created drone entry for ID: \(id)")
            } else {
                print("DEBUG: WARNING - No drone ID found in BT burst!")
            }
        }
        
        // Common processing for both formats
        guard let firstSerial = dronesBySerial.keys.first,
              let droneData = dronesBySerial[firstSerial] else {
            return
        }
        
        if dronesBySerial.count > 1 {
            print("WARNING: processJSONArray received \(dronesBySerial.count) drones but can only return first one. Use ZMQ flow instead.")
        }
        
        buildCoTMessageFromDroneData(droneData)
    }
    
    private func storeDroneMessageData(message: [String: Any], into droneData: inout [String: Any]) {
        // Store metadata fields if present (only in consolidated format)
        if let index = message["index"] {
            droneData["index"] = index
        }
        if let runtime = message["runtime"] {
            droneData["runtime"] = runtime
        }
        
        if let freq = message["freq"] as? Double {
            droneData["freq"] = freq
        }
        if let seenBy = message["seen_by"] as? String {
            droneData["seen_by"] = seenBy
        }
        if let observedAt = message["observed_at"] as? Double {
            droneData["observed_at"] = observedAt
        }
        if let ridTimestamp = message["rid_timestamp"] as? String {
            droneData["rid_timestamp"] = ridTimestamp
        }
        
        if let rid = message["rid"] as? [String: Any] {
            droneData["rid_tracking"] = rid["tracking"]
            droneData["rid_status"] = rid["status"]
            droneData["rid_make"] = rid["make"]
            droneData["rid_model"] = rid["model"]
            droneData["rid_source"] = rid["source"]
            droneData["rid_lookup_success"] = rid["lookup_success"] as? Bool ?? false
        }
        
        if let basicId = message["Basic ID"] as? [String: Any] {
            droneData["id"] = basicId["id"]
            droneData["id_type"] = basicId["id_type"]
            droneData["mac"] = basicId["MAC"]
            droneData["rssi"] = basicId["RSSI"]
            droneData["protocol_version"] = basicId["protocol_version"]
            droneData["ua_type"] = basicId["ua_type"]
            if let transport = basicId["transport"] {
                droneData["transport"] = transport
            }
            if let basicFreq = basicId["frequency_mhz"] {
                droneData["basic_frequency_mhz"] = basicFreq
            }
        }

        if let freqMsg = message["Frequency Message"] as? [String: Any],
           let f = freqMsg["frequency"] {
            droneData["frequency_message_mhz"] = f
        }
        
        if let location = message["Location/Vector Message"] as? [String: Any] {
            // Only update if value exists (don't overwrite with nil)
            if let lat = location["latitude"] {
                droneData["latitude"] = lat
            }
            if let lon = location["longitude"] {
                droneData["longitude"] = lon
            }
            if let speed = location["speed"] {
                droneData["speed"] = speed
            }
            if let vspeed = location["vert_speed"] {
                droneData["vert_speed"] = vspeed
            }
            if let geoAlt = location["geodetic_altitude"] {
                droneData["geodetic_altitude"] = geoAlt
            }
            if let heightAgl = location["height_agl"] {
                droneData["height_agl"] = heightAgl
            }
            if let dir = location["direction"] {
                droneData["direction"] = dir
            }
            if let opStatus = location["op_status"] {
                droneData["op_status"] = opStatus
            }
            if let heightType = location["height_type"] {
                droneData["height_type"] = heightType
            }
            if let vertAcc = location["vertical_accuracy"] {
                droneData["vertical_accuracy"] = vertAcc
            }
            if let horizAcc = location["horizontal_accuracy"] {
                droneData["horizontal_accuracy"] = horizAcc
            }
            if let baroAcc = location["baro_accuracy"] {
                droneData["baro_accuracy"] = baroAcc
            }
            if let speedAcc = location["speed_accuracy"] {
                droneData["speed_accuracy"] = speedAcc
            }
            if let ts = location["timestamp"] {
                droneData["timestamp"] = ts
            }
            if let status = location["status"] {
                droneData["status"] = status
            }
            if let altPress = location["alt_pressure"] {
                droneData["alt_pressure"] = altPress
            }
            if let horizAcc = location["horiz_acc"] {
                droneData["horiz_acc"] = horizAcc
            }
            if let vertAcc = location["vert_acc"] {
                droneData["vert_acc"] = vertAcc
            }
            if let speedAcc = location["speed_acc"] {
                droneData["speed_acc"] = speedAcc
            }
            if let ewDir = location["ew_dir_segment"] {
                droneData["ew_dir_segment"] = ewDir
            }
            if let speedMult = location["speed_multiplier"] {
                droneData["speed_multiplier"] = speedMult
            }
            if let pressAlt = location["pressure_altitude"] {
                droneData["pressure_altitude"] = pressAlt
            }
            if let tsAcc = location["timestamp_accuracy"] {
                droneData["timestamp_accuracy"] = tsAcc
            }
        }
        
        if let system = message["System Message"] as? [String: Any] {
            droneData["pilot_lat"] = system["operator_lat"] ?? system["latitude"]
            droneData["pilot_lon"] = system["operator_lon"] ?? system["longitude"]
            if let homeLat = system["home_lat"] {
                droneData["home_lat"] = homeLat
            }
            if let homeLon = system["home_lon"] {
                droneData["home_lon"] = homeLon
            }
            if let areaCount = system["area_count"] {
                droneData["area_count"] = areaCount
            }
            if let areaRadius = system["area_radius"] {
                droneData["area_radius"] = areaRadius
            }
            if let areaCeiling = system["area_ceiling"] {
                droneData["area_ceiling"] = areaCeiling
            }
            if let areaFloor = system["area_floor"] {
                droneData["area_floor"] = areaFloor
            }
            if let opAltGeo = system["operator_alt_geo"] {
                droneData["operator_alt_geo"] = opAltGeo
            }
            if let opAltGeoCanonical = system["operator_altitude_geo"] {
                droneData["operator_alt_geo"] = opAltGeoCanonical
            }
            if let classification = system["classification"] {
                droneData["classification"] = classification
            }
            if let classificationType = system["classification_type"] {
                droneData["classification_type"] = classificationType
            }
            if let opLocType = system["operator_location_type"] {
                droneData["operator_location_type"] = opLocType
            }
            if let sysTs = system["timestamp"] {
                droneData["system_timestamp"] = sysTs
            }
        }
        
        if let selfId = message["Self-ID Message"] as? [String: Any] {
            if let desc = selfId["description"] {
                droneData["description"] = desc
            }
            if let text = selfId["text"] {
                droneData["text"] = text
            }
            if let descType = selfId["description_type"] {
                droneData["description_type"] = descType
            }
            if let textType = selfId["text_type"] {
                droneData["self_id_text_type"] = textType
            }
        }
        
        if let operatorId = message["Operator ID Message"] as? [String: Any] {
            if let opId = operatorId["operator_id"] {
                droneData["operator_id"] = opId
            }
            if let opIdType = operatorId["operator_id_type"] {
                droneData["operator_id_type"] = opIdType
            }
            if let protocolVersion = operatorId["protocol_version"] {
                droneData["operator_protocol_version"] = protocolVersion
            }
        }
        
        if let authMessage = message["Auth Message"] as? [String: Any] {
            if let authType = authMessage["auth_type"] {
                droneData["auth_type"] = authType
            }
            if let authPage = authMessage["page"] {
                droneData["auth_page"] = authPage
            }
            if let authPageCount = authMessage["page_count"] {
                droneData["auth_page_count"] = authPageCount
            }
            if let authLength = authMessage["length"] {
                droneData["auth_length"] = authLength
            }
            if let authTs = authMessage["timestamp"] {
                droneData["auth_timestamp"] = authTs
            }
            if let authData = authMessage["auth_data"] {
                droneData["auth_data"] = authData
            }
        }
    }
    
    /// Checks if an ID is an ICAO 24-bit hex address (6 hex characters)
    /// ADS-B aircraft use ICAO hex addresses like "66D365", "F6F63B", etc.
    private func isICAOHexAddress(_ id: String) -> Bool {
        // Remove any prefix that might have been added
        let cleanId = id.replacingOccurrences(of: "drone-", with: "")
            .replacingOccurrences(of: "aircraft-", with: "")
        
        // ICAO hex address is exactly 6 hexadecimal characters
        guard cleanId.count == 6 else { return false }
        
        // Check if all characters are valid hex digits
        let hexCharacterSet = CharacterSet(charactersIn: "0123456789ABCDEFabcdef")
        return cleanId.unicodeScalars.allSatisfy { hexCharacterSet.contains($0) }
    }
    
    private func buildCoTMessageFromDroneData(_ droneData: [String: Any]) {
        
        let basicId = droneData["id"] as? String ?? ""
        
        // ADS-B aircraft use ICAO 24-bit hex addresses (6 hex digits)
        let isADSBAircraft = isICAOHexAddress(basicId)
        
        if isADSBAircraft {
            print("DEBUG: Rejecting ADS-B aircraft \(basicId) from drone processing pipeline")
            cotMessage = nil
            return
        }
        
        let mac = droneData["mac"] as? String ?? ""
        var manufacturer = droneData["manufacturer"] as? String
        
        if manufacturer == nil && !mac.isEmpty {
            let normalizedMac = mac.uppercased()
            for (key, prefixes) in macPrefixesByManufacturer {
                for prefix in prefixes {
                    let normalizedPrefix = prefix.uppercased()
                    if normalizedMac.hasPrefix(normalizedPrefix) {
                        manufacturer = key
                        break
                    }
                }
                if manufacturer != nil { break }
            }
        }
        
        // Remote ID drones use "drone-" prefix
        let droneId = basicId.hasPrefix("drone-") ? basicId : "drone-\(basicId)"
        
        var message = CoTViewModel.CoTMessage(
            uid: droneId,
            type: buildDroneType(droneData),
            lat: String(describing: droneData["latitude"] ?? "0.0"),
            lon: String(describing: droneData["longitude"] ?? "0.0"),
            homeLat: String(describing: droneData["home_lat"] ?? "0.0"),
            homeLon: String(describing: droneData["home_lon"] ?? "0.0"),
            speed: String(describing: droneData["speed"] ?? "0.0"),
            vspeed: String(describing: droneData["vert_speed"] ?? "0.0"),
            alt: String(describing: droneData["geodetic_altitude"] ?? "0.0"),
            pilotLat: String(describing: droneData["pilot_lat"] ?? "0.0"),
            pilotLon: String(describing: droneData["pilot_lon"] ?? "0.0"),
            description: droneData["description"] as? String ?? "",
            selfIDText: droneData["text"] as? String ?? "",
            uaType: mapUAType(droneData["ua_type"]),
            idType: droneData["id_type"] as? String ?? "Unknown",
            rawMessage: droneData
        )
        
        // Note: message.id is computed from uid, no need to set it directly
        
        message.height = droneData["height_agl"] as? String
        message.protocolVersion = droneData["protocol_version"] as? String
        message.mac = mac
        message.rssi = droneData["rssi"] as? Int
        message.manufacturer = manufacturer
        message.freq = droneData["freq"] as? Double
        message.seenBy = droneData["seen_by"] as? String
        message.observedAt = droneData["observed_at"] as? Double
        message.ridTimestamp = droneData["rid_timestamp"] as? String
        message.ridTracking = droneData["rid_tracking"] as? String
        message.ridStatus = droneData["rid_status"] as? String
        message.ridMake = droneData["rid_make"] as? String
        message.ridModel = droneData["rid_model"] as? String
        message.ridSource = droneData["rid_source"] as? String
        message.ridLookupSuccess = droneData["rid_lookup_success"] as? Bool ?? false
        message.location_protocol = droneData["protocol_version"] as? String
        message.op_status = droneData["op_status"] as? String
        message.height_type = droneData["height_type"] as? String
        message.ew_dir_segment = droneData["ew_dir_segment"] as? String
        message.speed_multiplier = droneData["speed_multiplier"] as? String
        message.direction = droneData["direction"] as? String
        message.geodetic_altitude = droneData["geodetic_altitude"] as? Double
        message.vertical_accuracy = droneData["vertical_accuracy"] as? String
        message.horizontal_accuracy = droneData["horizontal_accuracy"] as? String
        message.baro_accuracy = droneData["baro_accuracy"] as? String
        message.speed_accuracy = droneData["speed_accuracy"] as? String
        message.timestamp = droneData["timestamp"] as? String
        message.timestamp_accuracy = droneData["timestamp_accuracy"] as? String
        message.operator_id = droneData["operator_id"] as? String
        message.operator_id_type = droneData["operator_id_type"] as? String
        message.index = droneData["index"] as? String
        message.runtime = droneData["runtime"] as? String ?? ""
        message.trackCourse  = track_course
        message.trackSpeed   = track_speed
        message.originalRawString = originalRawString
        
        message.authType = droneData["auth_type"] as? String
        message.authPage = droneData["auth_page"] as? String
        message.authLength = droneData["auth_length"] as? String
        message.authTimestamp = droneData["auth_timestamp"] as? String
        message.authData = droneData["auth_data"] as? String
        
        if let classificationInt = droneData["classification"] as? Int {
            message.classification = String(classificationInt)
        }
        message.system_timestamp = droneData["system_timestamp"] as? Int
        message.location_status = droneData["status"] as? Int
        message.alt_pressure = droneData["alt_pressure"] as? Double
        message.horiz_acc = droneData["horiz_acc"] as? Int
        message.description_type = droneData["description_type"] as? Int

        // MARK: - droneid-go schema fields
        message.transport = (droneData["transport"] as? String)
        if let basicFreqDouble = droneData["basic_frequency_mhz"] as? Double {
            message.basicFrequencyMHz = basicFreqDouble
        } else if let basicFreqInt = droneData["basic_frequency_mhz"] as? Int {
            message.basicFrequencyMHz = Double(basicFreqInt)
        }
        if let freqMsgDouble = droneData["frequency_message_mhz"] as? Double {
            message.frequencyMessageMHz = freqMsgDouble
        } else if let freqMsgInt = droneData["frequency_message_mhz"] as? Int {
            message.frequencyMessageMHz = Double(freqMsgInt)
        }
        if let textTypeStr = droneData["self_id_text_type"] as? String {
            message.selfIdTextType = textTypeStr
        } else if let textTypeInt = droneData["self_id_text_type"] as? Int {
            message.selfIdTextType = String(textTypeInt)
        }
        if let authPageCountInt = droneData["auth_page_count"] as? Int {
            message.authPageCount = String(authPageCountInt)
        } else if let authPageCountStr = droneData["auth_page_count"] as? String {
            message.authPageCount = authPageCountStr
        }
        if let classificationType = droneData["classification_type"] as? String {
            message.classification_type = classificationType
        }
        if let opLocType = droneData["operator_location_type"] as? String {
            message.operator_location_type = opLocType
        }
        if let opAltGeoStr = droneData["operator_alt_geo"] as? String {
            message.operatorAltGeo = opAltGeoStr
        } else if let opAltGeoDouble = droneData["operator_alt_geo"] as? Double {
            message.operatorAltGeo = String(opAltGeoDouble)
        }
        if let areaCount = droneData["area_count"] {
            message.area_count = String(describing: areaCount)
            message.areaCount = String(describing: areaCount)
        }
        if let areaRadius = droneData["area_radius"] {
            message.area_radius = String(describing: areaRadius)
            message.areaRadius = String(describing: areaRadius)
        }
        if let areaCeiling = droneData["area_ceiling"] {
            message.area_ceiling = String(describing: areaCeiling)
            message.areaCeiling = String(describing: areaCeiling)
        }
        if let areaFloor = droneData["area_floor"] {
            message.area_floor = String(describing: areaFloor)
            message.areaFloor = String(describing: areaFloor)
        }
        if let timestampAcc = droneData["timestamp_accuracy"] as? String {
            message.timestamp_accuracy = timestampAcc
            message.timestampAccuracy = timestampAcc
        }

        cotMessage = message
    }
    
    private func processSingleJSON(_ json: [String: Any]) {
        // Check for FPV Detection in single object format
        if let fpvDetection = json["FPV Detection"] as? [String: Any] {
            if let fpvMessage = processFPVDetection(fpvDetection) {
                cotMessage = fpvMessage
                return
            }
        }
        
        // Check for AUX_ADV_IND (FPV update) format
        if json["AUX_ADV_IND"] != nil {
            if let auxMessage = processAuxAdvInd(json) {
                cotMessage = auxMessage
                return
            }
        }
        
        // Handle ESP32 format
        if let message = parseESP32Message(json) {
            cotMessage = message
        }
    }
    
    func parseESP32Message(_ jsonData: [String: Any]) -> CoTViewModel.CoTMessage? {
        let index = jsonData["index"] as? Int ?? 0
        let runtime = jsonData["runtime"] as? Int ?? 0
        
        if let basicId = jsonData["Basic ID"] as? [String: Any] {
            let id = basicId["id"] as? String ?? UUID().uuidString
            
            // Check if this is an ADS-B aircraft based on ID format
            let isADSBAircraft = isICAOHexAddress(id)

            if isADSBAircraft {
                print("DEBUG: Rejecting ADS-B aircraft \(id) from ESP32 drone processing pipeline")
                return nil
            }
            
            // Remote ID drones use "drone-" prefix
            let droneId = id.hasPrefix("drone-") ? id : "drone-\(id)"
            
            let idType = basicId["id_type"] as? String ?? ""
            
            var caaReg: String?
            if idType.contains("CAA") {
                caaReg = id
            }
            
            let droneType = buildDroneType(jsonData)
            
            let location = jsonData["Location/Vector Message"] as? [String: Any]
            let system = jsonData["System Message"] as? [String: Any]
            let selfId = jsonData["Self-ID Message"] as? [String: Any]
            let operatorID = jsonData["Operator ID Message"] as? [String: Any]
            let authMsg = jsonData["Auth Message"] as? [String: Any]
            
            var macAddress = basicId["MAC"] as? String ?? ""
            var manufacturer: String?
            
            if !macAddress.isEmpty {
                let normalizedMac = macAddress.uppercased()
                for (key, prefixes) in macPrefixesByManufacturer {
                    for prefix in prefixes {
                        let normalizedPrefix = prefix.uppercased()
                        if normalizedMac.hasPrefix(normalizedPrefix) {
                            manufacturer = key
                            break
                        }
                    }
                    if manufacturer != nil { break }
                }
            }
            
            if macAddress.isEmpty, let selfIDtext = selfId?["text"] as? String {
                macAddress = selfIDtext
                    .replacingOccurrences(of: "UAV ", with: "")
                    .replacingOccurrences(of: " operational", with: "")
                
                let normalizedMac = macAddress.uppercased()
                for (key, prefixes) in macPrefixesByManufacturer {
                    for prefix in prefixes {
                        let normalizedPrefix = prefix.uppercased()
                        if normalizedMac.hasPrefix(normalizedPrefix) {
                            manufacturer = key
                            break
                        }
                    }
                    if manufacturer != nil { break }
                }
            }
            
            let opID = operatorID?["operator_id"] as? String ?? ""
            let opIDType = operatorID?["operator_id_type"] as? String ?? ""
            
            if id.isEmpty || droneId == "drone-" {
                return nil
            }
            
            var message = CoTViewModel.CoTMessage(
                uid: droneId,
                type: droneType,
                lat: String(describing: location?["latitude"] ?? "0.0"),
                lon: String(describing: location?["longitude"] ?? "0.0"),
                homeLat: String(describing: system?["home_lat"] ?? "0.0"),
                homeLon: String(describing: system?["home_lon"] ?? "0.0"),
                speed: String(describing: location?["speed"] ?? "0.0"),
                vspeed: String(describing: location?["vert_speed"] ?? "0.0"),
                alt: String(describing: location?["geodetic_altitude"] ?? "0.0"),
                pilotLat: String(describing: system?["operator_lat"] ?? system?["latitude"] ?? "0.0"),
                pilotLon: String(describing: system?["operator_lon"] ?? system?["longitude"] ?? "0.0"),
                description: selfId?["description"] as? String ?? "",
                selfIDText: selfId?["text"] as? String ?? "",
                uaType: mapUAType(basicId["ua_type"] as? String),
                idType: idType,
                rawMessage: jsonData
            )
            
            message.caaRegistration = caaReg
            message.height = String(describing: location?["height_agl"] ?? "0.0")
            message.protocolVersion = location?["protocol_version"] as? String
            message.mac = macAddress
            message.rssi = basicId["RSSI"] as? Int ?? 0
            message.manufacturer = manufacturer
            message.freq = jsonData["freq"] as? Double
            message.seenBy = jsonData["seen_by"] as? String
            message.observedAt = jsonData["observed_at"] as? Double
            message.ridTimestamp = jsonData["rid_timestamp"] as? String
            message.ridTracking = jsonData["rid_tracking"] as? String
            message.ridStatus = jsonData["rid_status"] as? String
            message.ridMake = jsonData["rid_make"] as? String
            message.ridModel = jsonData["rid_model"] as? String
            message.ridSource = jsonData["rid_source"] as? String
            message.ridLookupSuccess = jsonData["rid_lookup_success"] as? Bool ?? false
            message.location_protocol = location?["protocol_version"] as? String
            message.op_status = location?["op_status"] as? String
            message.height_type = location?["height_type"] as? String
            message.ew_dir_segment = location?["ew_dir_segment"] as? String
            message.speed_multiplier = location?["speed_multiplier"] as? String
            message.direction = location?["direction"] as? String
            message.geodetic_altitude = location?["geodetic_altitude"] as? Double
            message.vertical_accuracy = location?["vertical_accuracy"] as? String
            message.horizontal_accuracy = location?["horizontal_accuracy"] as? String
            message.baro_accuracy = location?["baro_accuracy"] as? String
            message.speed_accuracy = location?["speed_accuracy"] as? String
            message.timestamp = location?["timestamp"] as? String
            message.timestamp_accuracy = location?["timestamp_accuracy"] as? String
            message.operator_id = opID
            message.operator_id_type = opIDType
            message.index = String(index)
            message.runtime = String(runtime)
            message.originalRawString = originalRawString
            
            message.authType = authMsg?["auth_type"] as? String
            message.authPage = authMsg?["page"] as? String
            message.authLength = authMsg?["length"] as? String
            message.authTimestamp = authMsg?["timestamp"] as? String
            message.authData = authMsg?["auth_data"] as? String
            
            if let classificationInt = system?["classification"] as? Int {
                message.classification = String(classificationInt)
            }
            message.system_timestamp = system?["timestamp"] as? Int
            message.location_status = location?["status"] as? Int
            message.alt_pressure = location?["alt_pressure"] as? Double
            message.horiz_acc = location?["horiz_acc"] as? Int
            message.description_type = selfId?["description_type"] as? Int

            // MARK: - droneid-go schema fields (ESP32 path)
            message.transport = basicId["transport"] as? String
            if let basicFreqDouble = basicId["frequency_mhz"] as? Double {
                message.basicFrequencyMHz = basicFreqDouble
            } else if let basicFreqInt = basicId["frequency_mhz"] as? Int {
                message.basicFrequencyMHz = Double(basicFreqInt)
            }
            if let freqMsg = jsonData["Frequency Message"] as? [String: Any] {
                if let f = freqMsg["frequency"] as? Double {
                    message.frequencyMessageMHz = f
                } else if let fi = freqMsg["frequency"] as? Int {
                    message.frequencyMessageMHz = Double(fi)
                }
            }
            if let textTypeStr = selfId?["text_type"] as? String {
                message.selfIdTextType = textTypeStr
            } else if let textTypeInt = selfId?["text_type"] as? Int {
                message.selfIdTextType = String(textTypeInt)
            }
            if let authPageCountInt = authMsg?["page_count"] as? Int {
                message.authPageCount = String(authPageCountInt)
            } else if let authPageCountStr = authMsg?["page_count"] as? String {
                message.authPageCount = authPageCountStr
            }
            if let classificationType = system?["classification_type"] as? String {
                message.classification_type = classificationType
            }
            if let opLocType = system?["operator_location_type"] as? String {
                message.operator_location_type = opLocType
            }
            if let opAltGeoCanonical = system?["operator_altitude_geo"] {
                message.operatorAltGeo = String(describing: opAltGeoCanonical)
            } else if let opAltGeoLegacy = system?["operator_alt_geo"] {
                message.operatorAltGeo = String(describing: opAltGeoLegacy)
            }
            if let areaCount = system?["area_count"] {
                let s = String(describing: areaCount)
                message.area_count = s
                message.areaCount = s
            }
            if let areaRadius = system?["area_radius"] {
                let s = String(describing: areaRadius)
                message.area_radius = s
                message.areaRadius = s
            }
            if let areaCeiling = system?["area_ceiling"] {
                let s = String(describing: areaCeiling)
                message.area_ceiling = s
                message.areaCeiling = s
            }
            if let areaFloor = system?["area_floor"] {
                let s = String(describing: areaFloor)
                message.area_floor = s
                message.areaFloor = s
            }
            if let timestampAcc = location?["timestamp_accuracy"] as? String {
                message.timestamp_accuracy = timestampAcc
                message.timestampAccuracy = timestampAcc
            }

            return message
        }
        return nil
    }
    
    private func buildDroneType(_ json: [String: Any]) -> String {
        var droneType = "a-u-A-M-H-R"
        
        if let basicId = json["Basic ID"] as? [String: Any] {
            let idType = basicId["id_type"] as? String
            if idType == "Serial Number (ANSI/CTA-2063-A)" {
                droneType += "-S"
            } else if idType == "CAA Assigned Registration ID" {
                droneType += "-R"
            } else {
                droneType += "-U"
            }
        }
        
        if let system = json["System Message"] as? [String: Any] {
            let operatorLat = system["operator_lat"] as? Double ?? system["latitude"] as? Double ?? 0.0
            let operatorLon = system["operator_lon"] as? Double ?? system["longitude"] as? Double ?? 0.0
            
            if operatorLat != 0.0 && operatorLon != 0.0 {
                droneType += "-O"
            }
        }
        
        return droneType
    }
    
    
    private func mapUAType(_ value: Any?) -> DroneSignature.IdInfo.UAType {
        if let intValue = value as? Int {
            switch intValue {
            case 0: return .none
            case 1: return .aeroplane
            case 2: return .helicopter
            case 3: return .gyroplane
            case 4: return .hybridLift
            case 5: return .ornithopter
            case 6: return .glider
            case 7: return .kite
            case 8: return .freeballoon
            case 9: return .captive
            case 10: return .airship
            case 11: return .freeFall
            case 12: return .rocket
            case 13: return .tethered
            case 14: return .groundObstacle
            default: return .other
            }
        } else if let strValue = value as? String {
            switch strValue {
            case "None": return .none
            case "Aeroplane", "Airplane": return .aeroplane
            case "Helicopter (or Multirotor)": return .helicopter
            case "Gyroplane": return .gyroplane
            case "Hybrid Lift": return .hybridLift
            case "Ornithopter": return .ornithopter
            case "Glider": return .glider
            case "Kite": return .kite
            case "Free Balloon": return .freeballoon
            case "Captive Balloon": return .captive
            case "Airship": return .airship
            case "Free Fall/Parachute": return .freeFall
            case "Rocket": return .rocket
            case "Tethered Powered Aircraft": return .tethered
            case "Ground Obstacle": return .groundObstacle
            default: return .helicopter
            }
        }
        return .helicopter
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let parent = elementStack.dropLast().last ?? ""
        
        if elementName == "remarks" {
            isStatusMessage = remarks.contains("CPU Usage:")
        }
        
        // Check if this is a pilot or home marker message that should be filtered
        // These are sent by DragonSync as separate CoT events
        if elementName == "event" {
            let uid = eventAttributes["uid"] ?? ""
            // Skip pilot and home marker messages - they are metadata, not drone tracks
            if uid.hasPrefix("pilot-") || uid.hasPrefix("home-") {
                print("DEBUG: Skipping pilot/home marker message: \(uid)")
                elementStack.removeLast()
                return
            }
        }
        
        // Route to appropriate handler based on message type
        if isStatusMessage {
            handleStatusMessage(elementName)
        } else {
            handleDroneMessage(elementName, parent)
        }
        
        // Clean up the element stack
        elementStack.removeLast()
    }
    
    
    // MARK: - Status Message Handler
    private func handleStatusMessage(_ elementName: String) {
        switch elementName {
        case "remarks":
            parseRemarks(remarks)
        case "event":
            let uid = eventAttributes["uid"] ?? "unknown"
            // Ensure uid has "wardragon-" prefix
            let fullUid = uid.hasPrefix("wardragon-") ? uid : "wardragon-" + uid
            let serialNumber = eventAttributes["uid"] ?? "unknown"
            let fullSerialNumber = serialNumber.hasPrefix("wardragon-") ? serialNumber: "wardragon-" + serialNumber
            let lat = Double(pointAttributes["lat"] ?? "0.0") ?? 0.0
            let lon = Double(pointAttributes["lon"] ?? "0.0") ?? 0.0
            let altitude = Double(pointAttributes["hae"] ?? "0.0") ?? 0.0
            
            statusMessage = StatusViewModel.StatusMessage(
                uid: fullUid,
                serialNumber: fullSerialNumber,
                timestamp: uptime,
                gpsData: .init(
                    latitude: lat,
                    longitude: lon,
                    altitude: altitude,
                    speed: gps_speed
                ),
                systemStats: .init(
                    cpuUsage: cpuUsage,
                    memory: .init(
                      total:     Int64(memoryTotal),
                      available: Int64(memoryAvailable),
                      percent:   memoryPercent,
                      used:      Int64(max(memoryUsed, memoryTotal - memoryAvailable)),
                      free:      Int64(memoryFree),
                      active:    Int64(memoryActive),
                      inactive:  Int64(memoryInactive),
                      buffers:   Int64(memoryBuffers),
                      cached:    Int64(memoryCached),
                      shared:    Int64(memoryShared),
                      slab:      Int64(memorySlab)
                    ),
                    disk: .init(
                      total: Int64(diskTotal),
                      used:  Int64(diskUsed),
                      free:  Int64(diskFree),
                      percent: diskPercent
                    ),
                    temperature: temperature,
                    uptime:      uptime
                  ),
                antStats: .init(
                    plutoTemp: plutoTemp,
                    zynqTemp: zynqTemp
                )
            )
            
            // Debug log to verify antStats are being created with correct values
            print("DEBUG XMLParser: Created StatusMessage with antStats - Pluto: \(plutoTemp)°C, Zynq: \(zynqTemp)°C")
        default:
            break
        }
    }
    
    
    
    // MARK: - Message Handler
    private func handleDroneMessage(_ elementName: String, _ parent: String) {
        switch elementName {
        case "remarks":
            let (mac, rssi, caaReg, idRegType, manufacturer, protocolVersion, description, speed, vspeed, alt, heightAGL,
                 heightType, _, ewDirSegment, speedMultiplier, opStatus,
                 direction, timestamp, runtime, index, status, altPressure, horizAcc,
                 vertAcc, baroAcc, speedAcc, selfIDtext, selfIDDesc, operatorID, uaType,
                 operatorLat, operatorLon, operatorAltGeo, classification,
                 channel, phy, accessAddress, advMode, _, _, advAddress,
                 _, homeLat, homeLon, trackCourse, trackSpeed,
                 freq, seenBy, observedAt, ridTimestamp, ridMake, ridModel, ridSource, transmissionType) = parseDroneRemarks(remarks)
            
            print("DEBUG - Parsing Remarks: \(remarks) and op lon is \(String(describing: operatorLon)) and home is \(String(describing: homeLat)) / \(String(describing: homeLon))")
            
            let finalDescription = description?.isEmpty ?? true ? selfIDDesc : description ?? ""
            
            if cotMessage == nil {
                var message = CoTViewModel.CoTMessage(
                    uid: eventAttributes["uid"] ?? "",
                    type: eventAttributes["type"] ?? "",
                    lat: pointAttributes["lat"] ?? "0.0",
                    lon: pointAttributes["lon"] ?? "0.0",
                    homeLat: homeLat?.description ?? "0.0",
                    homeLon: homeLon?.description ?? "0.0",
                    speed: speed?.description ?? "0.0",
                    vspeed: vspeed?.description ?? "0.0",
                    alt: pointAttributes["hae"] ?? (alt?.description ?? "0.0"),
                    pilotLat: operatorLat?.description ?? "0.0",
                    pilotLon: operatorLon?.description ?? "0.0",
                    description: finalDescription ?? "",
                    selfIDText: selfIDtext ?? "",
                    uaType: mapUAType(uaType),
                    idType: idRegType ?? "",
                    rawMessage: buildRawMessage(mac, rssi, description)
                )
                
                message.caaRegistration = caaReg
                message.height = heightAGL?.description ?? "0.0"
                message.protocolVersion = protocolVersion
                message.mac = mac
                message.rssi = rssi
                message.manufacturer = manufacturer
                
                if transmissionType == "WiFi" {
                    var raw = buildRawMessage(mac, rssi, description)
                    if var basicId = raw["Basic ID"] as? [String: Any] {
                        basicId["protocol_version"] = protocolVersion ?? "1.0"
                        raw["Basic ID"] = basicId
                    }
                    if raw["Location/Vector Message"] == nil {
                        raw["Location/Vector Message"] = [:]
                    }
                    message.rawMessage = raw
                }
                
                message.freq = freq
                message.seenBy = seenBy
                message.observedAt = observedAt
                message.ridTimestamp = ridTimestamp
                message.ridTracking = ridTracking
                message.ridStatus = ridStatus
                message.ridMake = ridMake
                message.ridModel = ridModel
                message.ridSource = ridSource
                message.ridLookupSuccess = ridLookupSuccess
                message.location_protocol = location_protocol
                message.op_status = opStatus
                message.height_type = heightType
                message.ew_dir_segment = ewDirSegment
                message.speed_multiplier = speedMultiplier?.description
                message.direction = direction?.description
                message.vertical_accuracy = vertAcc
                message.horizontal_accuracy = horizAcc?.description
                message.baro_accuracy = baroAcc?.description
                message.speed_accuracy = speedAcc?.description
                message.timestamp = timestamp
                message.timestamp_accuracy = timestamp_accuracy
                message.aux_rssi = aux_rssi
                message.channel = channel
                message.phy = phy
                message.aa = accessAddress
                message.adv_mode = advMode
                message.adv_mac = advAddress
                message.did = did
                message.sid = sid
                message.status = status
                message.opStatus = opStatus
                message.altPressure = altPressure?.description
                message.heightType = heightType
                message.horizAcc = horizAcc?.description
                message.vertAcc = vertAcc
                message.baroAcc = baroAcc?.description
                message.speedAcc = speedAcc?.description
                message.timestampAccuracy = timestamp_accuracy
                message.operator_id = operatorID
                message.advMode = advMode
                message.accessAddress = accessAddress
                message.operatorAltGeo = operatorAltGeo?.description
                message.classification = classification?.description
                message.index = index
                message.runtime = runtime ?? ""
                // Only overwrite track data from remarks if it exists, otherwise preserve <track> element values
                if let remarksCourse = trackCourse?.description {
                    message.trackCourse = remarksCourse
                } else {
                    message.trackCourse = track_course  // Preserve value from <track> element
                }
                
                if let remarksSpeed = trackSpeed?.description {
                    message.trackSpeed = remarksSpeed
                } else {
                    message.trackSpeed = track_speed  // Preserve value from <track> element
                }
                
//                print("DEBUG XML Parser (remarks path): Track data - course: \(String(describing: message.trackCourse)), speed: \(String(describing: message.trackSpeed))")
                message.originalRawString = originalRawString

                applyDroneidGoRemarks(remarks, to: &message)

                cotMessage = message
            }
        case "location_protocol", "op_status", "height_type", "ew_dir_segment",
            "speed_multiplier", "vertical_accuracy", "horizontal_accuracy",
            "baro_accuracy", "speed_accuracy", "timestamp", "timestamp_accuracy":
            handleLocationFields(elementName)
        case "operator_id", "operator_id_type", "aux_rssi", "channel", "phy",
            "aa", "adv_mode", "adv_mac", "did", "sid":
            handleTransmissionFields(elementName)
        case "message":
            if let data = messageContent.data(using: .utf8) {
                if let jsonArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    processJSONArray(jsonArray)
                } else if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    processSingleJSON(json)
                }
            }
            
        case "event":
            if cotMessage == nil {
                let jsonFormat: [String: Any] = [
                    "index": index ?? "",
                    "runtime": runtime ?? "",
                    "Basic ID": [
                        "id": eventAttributes["uid"] ?? "",
                        "mac": eventAttributes["MAC"] ?? "",
                        "rssi": eventAttributes["RSSI"] ?? "",
                        "id_type": eventAttributes["id_type"] ?? "",
                        "ua_type": "Helicopter (or Multirotor)"
                    ],
                    "Location/Vector Message": [
                        "latitude": pointAttributes["lat"] ?? "0.0",
                        "longitude": pointAttributes["lon"] ?? "0.0",
                        "speed": speed,
                        "vert_speed": vspeed,
                        "geodetic_altitude": alt,
                        "height_agl": height
                    ],
                    "System Message": [
                        "latitude": pilotLat,
                        "longitude": pilotLon,
                        "operator_lat": pilotLat,
                        "operator_lon": pilotLon,
                        "home_lat": pHomeLat,
                        "home_lon": pHomeLon
                    ],
                    "Self-ID Message": [
                        "text": droneDescription,
                        
                    ],
                    "AUX_ADV_IND": auxAdvInd ?? [:],
                    "adtype": adType ?? [:],
                    "aext": aext ?? [:]
                ]
                rawMessage = jsonFormat
                
                let id = eventAttributes["uid"] ?? ""
                
                // Check if this is an ADS-B aircraft based on ID format
                let isADSBAircraft = isICAOHexAddress(id)
                
                if isADSBAircraft {
                    print("DEBUG: Rejecting ADS-B aircraft \(id) from XML CoT drone processing pipeline")
                    cotMessage = nil
                    break
                }
                
                // Remote ID drones use "drone-" prefix
                let droneId = id.hasPrefix("drone-") ? id : "drone-\(id)"
                
                let mac = eventAttributes["MAC"] ?? ""
                var manufacturer: String?
                
                if !mac.isEmpty {
                    let normalizedMac = mac.uppercased()
                    for (key, prefixes) in macPrefixesByManufacturer {
                        for prefix in prefixes {
                            let normalizedPrefix = prefix.uppercased()
                            if normalizedMac.hasPrefix(normalizedPrefix) {
                                manufacturer = key
                                break
                            }
                        }
                        if manufacturer != nil { break }
                    }
                }
                
                let idType = ((eventAttributes["type"]?.contains("-S")) != nil) ? "Serial Number (ANSI/CTA-2063-A)" :
                ((eventAttributes["type"]?.contains("-R")) != nil) ? "CAA Registration ID" : "None"
                
                var caaReg: String?
                if idType == "CAA Registration ID" {
                    caaReg = droneId.replacingOccurrences(of: "drone-", with: "")
                }
                
                var message = CoTViewModel.CoTMessage(
                    uid: droneId,
                    type: eventAttributes["type"] ?? "",
                    lat: pointAttributes["lat"] ?? "0.0",
                    lon: pointAttributes["lon"] ?? "0.0",
                    homeLat: pHomeLat,
                    homeLon: pHomeLon,
                    speed: speed,
                    vspeed: vspeed,
                    alt: pointAttributes["hae"] ?? "0.0",
                    pilotLat: pilotLat,
                    pilotLon: pilotLon,
                    description: droneDescription,
                    selfIDText: "",
                    uaType: .helicopter,
                    idType: idType,
                    rawMessage: jsonFormat
                )
                
                message.caaRegistration = caaReg
                message.height = height
                message.mac = mac
                message.rssi = Int(eventAttributes["RSSI"] ?? "") ?? 0
                message.manufacturer = manufacturer
                message.location_protocol = location_protocol
                message.op_status = op_status
                message.height_type = height_type
                message.ew_dir_segment = ew_dir_segment
                message.speed_multiplier = speed_multiplier
                message.vertical_accuracy = vertical_accuracy
                message.horizontal_accuracy = horizontal_accuracy
                message.baro_accuracy = baro_accuracy
                message.speed_accuracy = speed_accuracy
                message.timestamp = timestamp
                message.timestamp_accuracy = timestamp_accuracy
                message.opStatus = op_status
                message.heightType = height_type
                message.horizAcc = horizontal_accuracy
                message.vertAcc = vertical_accuracy
                message.baroAcc = baro_accuracy
                message.speedAcc = speed_accuracy
                message.timestampAccuracy = timestamp_accuracy
                message.operator_id = operator_id
                message.operator_id_type = operator_id_type
                message.index = index
                message.runtime = runtime ?? ""
                message.trackCourse = track_course?.description
                message.trackSpeed = track_speed?.description
                message.originalRawString = originalRawString
                
                cotMessage = message
            }
        default:
            break
        }
    }
    
    //MARK: - FPV 
    
    private func processFPVDetection(_ fpvData: [String: Any]) -> CoTViewModel.CoTMessage? {
        let timestamp = fpvData["timestamp"] as? String ?? ""
        let manufacturer = fpvData["manufacturer"] as? String ?? ""
        let deviceType = fpvData["device_type"] as? String ?? ""
        let frequency = fpvData["frequency"] as? Int ?? 0
        let bandwidth = fpvData["bandwidth"] as? String ?? ""
        let signalStrength = fpvData["signal_strength"] as? Double ?? 0.0
        let detectionSource = fpvData["detection_source"] as? String ?? ""
        let estimatedDistance = fpvData["estimated_distance"] as? Double
        let sensorLat = fpvData["sensor_lat"] as? Double
        let sensorLon = fpvData["sensor_lon"] as? Double
        let status = fpvData["status"] as? String
        
        let fpvId = "fpv-\(detectionSource)-\(frequency)"
        
        var message = CoTViewModel.CoTMessage(
            uid: fpvId,
            type: "a-f-A-M-F-R",
            lat: sensorLat.map { String($0) } ?? "0.0",
            lon: sensorLon.map { String($0) } ?? "0.0",
            homeLat: "0.0", homeLon: "0.0",
            speed: "0.0", vspeed: "0.0", alt: "0.0",
            pilotLat: "0.0", pilotLon: "0.0",
            description: "FPV Detection: \(deviceType)",
            selfIDText: "FPV \(frequency)MHz \(bandwidth)",
            uaType: .helicopter, idType: "FPV Detection",
            rawMessage: fpvData
        )
        
        message.fpvTimestamp = timestamp
        message.fpvSource = detectionSource
        message.fpvFrequency = frequency
        message.fpvBandwidth = bandwidth
        message.fpvRSSI = signalStrength
        message.manufacturer = manufacturer
        message.fpvEstimatedDistance = estimatedDistance
        message.fpvSensorLat = sensorLat
        message.fpvSensorLon = sensorLon
        message.fpvStatus = status
        
        cotMessage = message
        return message
    }

    private func processAuxAdvInd(_ jsonObject: [String: Any]) -> CoTViewModel.CoTMessage? {
        guard let auxAdvInd = jsonObject["AUX_ADV_IND"] as? [String: Any],
              let aext = jsonObject["aext"] as? [String: Any] else {
            return nil
        }
        
        let rssi = auxAdvInd["rssi"] as? Double ?? 0.0
        let timestamp = auxAdvInd["time"] as? String ?? ""
        let advA = aext["AdvA"] as? String ?? ""
        let frequency = jsonObject["frequency"] as? Int ?? 0
        let distance = jsonObject["distance"] as? Double
        let location = jsonObject["location"] as? [String: Any]
        let sensorLat = location?["lat"] as? Double
        let sensorLon = location?["lon"] as? Double
        
        let detectionSource = advA.replacingOccurrences(of: " random", with: "")
        let fpvId = "fpv-\(detectionSource)-\(frequency)"
        
        var message = CoTViewModel.CoTMessage(
            uid: fpvId,
            type: "a-f-A-M-F-R",
            lat: sensorLat.map { String($0) } ?? "0.0",
            lon: sensorLon.map { String($0) } ?? "0.0",
            homeLat: "0.0", homeLon: "0.0",
            speed: "0.0", vspeed: "0.0", alt: "0.0",
            pilotLat: "0.0", pilotLon: "0.0",
            description: "FPV Update: \(detectionSource)",
            selfIDText: "FPV \(frequency)MHz Update",
            uaType: .helicopter, idType: "FPV Update",
            rawMessage: jsonObject
        )
        
        message.fpvTimestamp = timestamp
        message.fpvSource = detectionSource
        message.fpvFrequency = frequency
        message.fpvRSSI = rssi
        message.aa = auxAdvInd["aa"] as? Int
        message.fpvEstimatedDistance = distance
        message.fpvSensorLat = sensorLat
        message.fpvSensorLon = sensorLon
        message.fpvStatus = "LOCK UPDATE"
        
        cotMessage = message
        return message
    }
    
    // MARK: - Parsing helpers
    
    private func parseRemarks(_ remarks: String) {
        let components = remarks.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        for component in components {
            
            if component.hasPrefix("CPU Usage:") {
                cpuUsage = Double(component.replacingOccurrences(of: "CPU Usage: ", with: "").replacingOccurrences(of: "%", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Total:") {
                memoryTotal = Double(component.replacingOccurrences(of: "Memory Total: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Available:") {
                memoryAvailable = Double(component.replacingOccurrences(of: "Memory Available: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Disk Total:") {
                diskTotal = Double(component.replacingOccurrences(of: "Disk Total: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Disk Used:") {
                diskUsed = Double(component.replacingOccurrences(of: "Disk Used: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Temperature:") {
                temperature = Double(component.replacingOccurrences(of: "Temperature: ", with: "").replacingOccurrences(of: "°C", with: "")) ?? 0.0
            } else if component.hasPrefix("Uptime:") {
                uptime = Double(component.replacingOccurrences(of: "Uptime: ", with: "").replacingOccurrences(of: " seconds", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Used:") {
                memoryUsed = Double(component.replacingOccurrences(of: "Memory Used: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Free:") {
                memoryFree = Double(component.replacingOccurrences(of: "Memory Free: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Active:") {
                memoryActive = Double(component.replacingOccurrences(of: "Memory Active: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Inactive:") {
                memoryInactive = Double(component.replacingOccurrences(of: "Memory Inactive: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Buffers:") {
                memoryBuffers = Double(component.replacingOccurrences(of: "Memory Buffers: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Shared:") {
                memoryShared = Double(component.replacingOccurrences(of: "Memory Shared: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Cached:") {
                memoryCached = Double(component.replacingOccurrences(of: "Memory Cached: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Slab:") {
                memorySlab = Double(component.replacingOccurrences(of: "Memory Slab: ", with: "").replacingOccurrences(of: " MB", with: "")) ?? 0.0
            } else if component.hasPrefix("Memory Percent:") {
                memoryPercent = Double(component.replacingOccurrences(of: "Memory Percent: ", with: "").replacingOccurrences(of: " percent", with: "")) ?? 0.0
            } else if component.hasPrefix("Pluto Temp:") {
                plutoTemp = Double(component.replacingOccurrences(of: "Pluto Temp: ", with: "").replacingOccurrences(of: "°C", with: "")) ?? 0.0
                print("DEBUG XMLParser: Parsed Pluto Temp: \(plutoTemp)°C")
            } else if component.hasPrefix("Zynq Temp:") {
                zynqTemp = Double(component.replacingOccurrences(of: "Zynq Temp: ", with: "").replacingOccurrences(of: "°C", with: "")) ?? 0.0
                print("DEBUG XMLParser: Parsed Zynq Temp: \(zynqTemp)°C")
            } else if component.hasPrefix("GPS Course:") {
                gps_course = Double(component.replacingOccurrences(of: "GPS Course: ", with: "").replacingOccurrences(of: "°", with: "")) ?? 0.0
            } else if component.hasPrefix("GPS Speed:") {
                gps_speed = Double(component.replacingOccurrences(of: "GPS Speed: ", with: "").replacingOccurrences(of: " m/s", with: "")) ?? 0.0
            }
        }
    }
    
    private func parseDroneRemarks(_ remarks: String) -> (
        mac: String?,
        rssi: Int?,
        caaReg: String?,
        idRegType: String?,
        manufacturer: String?,
        protocolVersion: String?,
        description: String?,
        speed: Double?,
        vspeed: Double?,
        alt: Double?,
        heightAGL: Double?,
        heightType: String?,
        pressureAltitude: Double?,
        ewDirSegment: String?,
        speedMultiplier: Double?,
        opStatus: String?,
        direction: Double?,
        timestamp: String?,
        runtime: String?,
        index: String?,
        status: String?,
        altPressure: Double?,
        horizAcc: Int?,
        vertAcc: String?,
        baroAcc: Int?,
        speedAcc: Int?,
        selfIDtext: String?,
        selfIDDesc: String?,
        operatorID: String?,
        uaType: String?,
        operatorLat: Double?,
        operatorLon: Double?,
        operatorAltGeo: Double?,
        classification: Int?,
        channel: Int?, phy: Int?,
        accessAddress: Int?,
        advMode: String?,
        deviceId: Int?,
        sequenceId: Int?,
        advAddress: String?,
        timestampAdv: Double?,
        homeLat: Double?,
        homeLon: Double?,
        trackCourse: String?,
        trackSpeed: String?,
        freq: Double?,
        seenBy: String?,
        observedAt: Double?,
        ridTimestamp: String?,
        ridMake: String?,
        ridModel: String?,
        ridSource: String?,
        transmissionType: String?
    ) {
        var mac: String?
        var rssi: Int?
        var caaReg: String?
        var idRegType: String?
        var protocolVersion: String?
        var description: String?
        var speed: Double?
        var vspeed: Double?
        var alt: Double?
        var heightAGL: Double?
        var heightType: String?
        var pressureAltitude: Double?
        var ewDirSegment: String?
        var speedMultiplier: Double?
        var opStatus: String?
        var direction: Double?
        var timestamp: String?
        var runtime: String?
        var index: String?
        var status: String?
        var altPressure: Double?
        var horizAcc: Int?
        var vertAcc: String?
        var baroAcc: Int?
        var speedAcc: Int?
        var selfIDtext: String?
        var selfIDDesc: String?
        var operatorID: String?
        var uaType: String?
        var operatorLat: Double?
        var operatorLon: Double?
        let operatorAltGeo: Double? = nil  // Not currently parsed from remarks
        let classification: Int? = nil      // Not currently parsed from remarks
        var manufacturer: String?
        var channel: Int?
        var phy: Int?
        var accessAddress: Int?
        var advMode: String?
        var deviceId: Int?
        var sequenceId: Int?
        var advAddress: String?
        var timestampAdv: Double?
        var homeLat: Double?
        var homeLon: Double?
        var trackCourse: String?
        var trackSpeed: String?
        
        // Backend metadata variables
        var freq: Double?
        var seenBy: String?
        var observedAt: Double?
        var ridTimestamp: String?
        
        // FAA RID enrichment variables
        var ridMake: String?
        var ridModel: String?
        var ridSource: String?
        
        // Transmission type (WiFi vs BLE)
        var transmissionType: String?
        
        // First, extract and preserve special blocks that contain internal commas
        var specialBlocks: [String: String] = [:]
        var workingRemarks = remarks
        
        // Extract System block
        if let systemRange = remarks.range(of: "System: \\[[^\\]]+\\]", options: .regularExpression) {
            let systemBlock = String(remarks[systemRange])
            specialBlocks["SYSTEM_BLOCK"] = systemBlock
            workingRemarks = workingRemarks.replacingOccurrences(of: systemBlock, with: "SYSTEM_BLOCK")
        }
        
        // Extract Location/Vector block
        if let locationRange = remarks.range(of: "Location/Vector: \\[[^\\]]+\\]", options: .regularExpression) {
            let locationBlock = String(remarks[locationRange])
            specialBlocks["LOCATION_BLOCK"] = locationBlock
            workingRemarks = workingRemarks.replacingOccurrences(of: locationBlock, with: "LOCATION_BLOCK")
        }
        
        // Now normalize and split
        let normalized = workingRemarks.replacingOccurrences(of: "; ", with: "|")
            .replacingOccurrences(of: ", ", with: "|")
        var components = normalized.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        
        // Restore special blocks
        for i in 0..<components.count {
            if let block = specialBlocks[components[i]] {
                components[i] = block
            }
        }
        
        
        print("DEBUG: REMARKS COMPONENTS: \(components)")
        
        for component in components {
            let trimmed = component.trimmingCharacters(in: .whitespaces)
            
            if trimmed.hasPrefix("Transmission Type:") {
                transmissionType = trimmed.dropFirst(18).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("MAC:") {
                mac = trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces).components(separatedBy: " ").first
            } else if trimmed.hasPrefix("RSSI:") {
                rssi = Int(trimmed.dropFirst(5).replacingOccurrences(of: "dBm", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("ID Type:") {
                idRegType = trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)
                if idRegType?.contains("CAA") == true {
                    if let droneId = eventAttributes["uid"] {
                        caaReg = droneId.replacingOccurrences(of: "drone-", with: "")
                    }
                }
            } else if trimmed.hasPrefix("UA Type:") {
                uaType = trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Manufacturer:") {
                let mfr = trimmed.dropFirst(13).trimmingCharacters(in: .whitespaces)
                // Only set manufacturer if it's not empty and not "Unknown"
                if !mfr.isEmpty && mfr != "Unknown" {
                    manufacturer = mfr
                }
            } else if trimmed.hasPrefix("Channel:") {
                channel = Int(trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("PHY:") {
                phy = Int(trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Operator ID:") {
                operatorID = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Access Address:") {
                accessAddress = Int(trimmed.dropFirst(15).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Advertisement Mode:") {
                advMode = trimmed.dropFirst(18).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Device ID:") {
                deviceId = Int(trimmed.dropFirst(10).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Sequence ID:") {
                sequenceId = Int(trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Advertisement Address:") {
                advAddress = trimmed.dropFirst(21).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Advertisement Timestamp:") {
                if let tsStr = trimmed.dropFirst(23).trimmingCharacters(in: .whitespaces).components(separatedBy: " ").first {
                    timestampAdv = Double(tsStr)
                }
            } else if trimmed.lowercased().hasPrefix("course:") {
                let raw = trimmed.dropFirst("course:".count)
                    .trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "°", with: "")
                if let val = Double(raw) {
                    trackCourse = String(val)
                }
            } else if trimmed.lowercased().hasPrefix("speed:") {
                let raw = trimmed.dropFirst("speed:".count)
                    .trimmingCharacters(in: .whitespaces)
                    .components(separatedBy: " ")
                    .first ?? ""
                if let val = Double(raw) {
                    trackSpeed = String(val)
                    speed = val
                }
            } else if trimmed.hasPrefix("Protocol Version:") {
                protocolVersion = trimmed.dropFirst(17).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Description:") {
                description = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Speed:") {
                speed = Double(trimmed.dropFirst(6).replacingOccurrences(of: "m/s", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Vert Speed:") {
                vspeed = Double(trimmed.dropFirst(11).replacingOccurrences(of: "m/s", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Geodetic Altitude:") {
                alt = Double(trimmed.dropFirst(18).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Altitude:") {
                alt = Double(trimmed.dropFirst(9).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Height AGL:") {
                heightAGL = Double(trimmed.dropFirst(11).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("AGL:") {
                heightAGL = Double(trimmed.dropFirst(4).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Height Type:") {
                heightType = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Pressure Altitude:") {
                pressureAltitude = Double(trimmed.dropFirst(18).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("EW Direction Segment:") {
                ewDirSegment = trimmed.dropFirst(21).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Speed Multiplier:") {
                speedMultiplier = Double(trimmed.dropFirst(17).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Operational Status:") {
                opStatus = trimmed.dropFirst(19).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Direction:") {
                direction = Double(trimmed.dropFirst(10).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Timestamp:") {
                timestamp = trimmed.dropFirst(10).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Runtime:") {
                let runtimeStr = trimmed.dropFirst(8)
                    .replacingOccurrences(of: "]", with: "")
                    .trimmingCharacters(in: .whitespaces)
                runtime = runtimeStr
            } else if trimmed.hasPrefix("Index:") {
                let indexStr = trimmed.dropFirst(6)
                    .replacingOccurrences(of: "]", with: "")
                    .trimmingCharacters(in: .whitespaces)
                index = indexStr
            } else if trimmed.hasPrefix("Status:") {
                status = trimmed.dropFirst(7).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Alt Pressure:") {
                altPressure = Double(trimmed.dropFirst(13).replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Horizontal Accuracy:") {
                horizAcc = Int(trimmed.dropFirst(20).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Vertical Accuracy:") {
                vertAcc = trimmed.dropFirst(18).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Baro Accuracy:") {
                baroAcc = Int(trimmed.dropFirst(14).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Speed Accuracy:") {
                speedAcc = Int(trimmed.dropFirst(15).trimmingCharacters(in: .whitespaces))
            } else if trimmed.hasPrefix("Text:") {
                selfIDtext = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Self-ID Message: Text:") {
                selfIDtext = trimmed.dropFirst(22).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Self-ID Message: Description:") {
                selfIDDesc = trimmed.dropFirst(30).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("SelfID Description:") {
                selfIDDesc = trimmed.dropFirst(19).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("System:") {
                // Parse System message which is formatted as: System: [Operator Lat: X, Operator Lon: Y, Home Lat: Z, Home Lon: W]
                print("DEBUG: Found System block: \(trimmed)")
                let content = trimmed.components(separatedBy: "[").last?
                    .replacingOccurrences(of: "]", with: "") ?? ""
                print("DEBUG: System content: '\(content)'")
                let systemParts = content.components(separatedBy: ", ")
                print("DEBUG: System parts: \(systemParts)")
                for part in systemParts {
                    let clean = part.trimmingCharacters(in: .whitespaces)
                    if clean.hasPrefix("Operator Lat:") {
                        operatorLat = Double(clean.dropFirst(13)
                            .trimmingCharacters(in: .whitespaces))
                        print("DEBUG: Extracted operator lat: \(String(describing: operatorLat))")
                    } else if clean.hasPrefix("Operator Lon:") {
                        operatorLon = Double(clean.dropFirst(13)
                            .trimmingCharacters(in: .whitespaces))
                        print("DEBUG: Extracted operator lon: \(String(describing: operatorLon))")
                    } else if clean.hasPrefix("Home Lat:") {
                        homeLat = Double(clean.dropFirst(9)
                            .trimmingCharacters(in: .whitespaces))
                        print("DEBUG: Extracted home lat: \(String(describing: homeLat))")
                    } else if clean.hasPrefix("Home Lon:") {
                        homeLon = Double(clean.dropFirst(9)
                            .trimmingCharacters(in: .whitespaces))
                        print("DEBUG: Extracted home lon: \(String(describing: homeLon))")
                    }
                }
            } else if trimmed.contains("Location/Vector:") {
                let content = trimmed.components(separatedBy: "[").last?
                    .replacingOccurrences(of: "]", with: "") ?? ""
                let vectorParts = content.components(separatedBy: ",")
                for part in vectorParts {
                    let clean = part.trimmingCharacters(in: .whitespaces)
                    if clean.hasPrefix("Speed:") {
                        speed = Double(clean.dropFirst(6)
                            .replacingOccurrences(of: "m/s", with: "")
                            .trimmingCharacters(in: .whitespaces))
                    } else if clean.hasPrefix("Vert Speed:") {
                        vspeed = Double(clean.dropFirst(11)
                            .replacingOccurrences(of: "m/s", with: "")
                            .trimmingCharacters(in: .whitespaces))
                    } else if clean.hasPrefix("Geodetic Altitude:") {
                        alt = Double(clean.dropFirst(18)
                            .replacingOccurrences(of: "m", with: "")
                            .trimmingCharacters(in: .whitespaces))
                    } else if clean.hasPrefix("Height AGL:") {
                        heightAGL = Double(clean.dropFirst(11)
                            .replacingOccurrences(of: "m", with: "")
                            .trimmingCharacters(in: .whitespaces))
                    }
                }
            } else if trimmed.hasPrefix("Self-ID:") {
                description = trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("FPV Update") || trimmed.hasPrefix("FPV Detection") {
                   // Extract RSSI from FPV format
                   if let rssiMatch = trimmed.range(of: "RSSI: ([-]?\\d+(?:\\.\\d+)?)dBm", options: .regularExpression) {
                       let rssiStr = trimmed[rssiMatch].replacingOccurrences(of: "RSSI: ", with: "").replacingOccurrences(of: "dBm", with: "")
                       rssi = Int(safe: Double(rssiStr) ?? 0)
                   }
                   
                   // Extract frequency
                   if let freqMatch = trimmed.range(of: "Frequency: (\\d+(?:\\.\\d+)?)", options: .regularExpression) {
                       let freqStr = trimmed[freqMatch].replacingOccurrences(of: "Frequency: ", with: "").replacingOccurrences(of: " MHz", with: "")
                       fpvFrequency = freqStr
                   }
                   
                   // Extract source
                   if let sourceMatch = trimmed.range(of: "Source: ([^,]+)", options: .regularExpression) {
                       let sourceStr = trimmed[sourceMatch].replacingOccurrences(of: "Source: ", with: "")
                       fpvSource = sourceStr
                   }
            // Parse backend metadata fields from dragonsync.py
            } else if trimmed.hasPrefix("Freq:") {
                // Parse frequency - can be in Hz or MHz format
                let original = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                let hasHzSuffix = original.contains(" Hz")
                let hasMHzSuffix = original.contains(" MHz")
                
                let freqStr = original
                    .replacingOccurrences(of: " Hz", with: "")
                    .replacingOccurrences(of: " MHz", with: "")
                    .trimmingCharacters(in: .whitespaces)
                
                if let freqVal = Double(freqStr) {
                    if hasHzSuffix || (!hasMHzSuffix && freqVal > 100000) {
                        // Explicit Hz suffix OR large value (> 100 kHz) means it's Hz
                        freq = freqVal
                    } else {
                        // Explicit MHz suffix OR small value means MHz, convert to Hz
                        freq = freqVal * 1_000_000
                    }
                }
            } else if trimmed.hasPrefix("Seen By:") {
                seenBy = trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Observed At:") {
                // Can be Unix timestamp or ISO8601
                let obsStr = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
                if let unixTs = Double(obsStr) {
                    observedAt = unixTs
                } else {
                    // Try parsing as ISO8601
                    let formatter = ISO8601DateFormatter()
                    if let date = formatter.date(from: obsStr) {
                        observedAt = date.timeIntervalSince1970
                    }
                }
            } else if trimmed.hasPrefix("RID Time:") {
                ridTimestamp = trimmed.dropFirst(9).trimmingCharacters(in: .whitespaces)
            // Parse FAA RID enrichment fields
            } else if trimmed.hasPrefix("RID:") {
                // Parse "RID: Make Model (source)"
                let ridStr = trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces)
                
                // Extract source in parentheses
                if let sourceStart = ridStr.lastIndex(of: "("),
                   let sourceEnd = ridStr.lastIndex(of: ")") {
                    ridSource = String(ridStr[ridStr.index(after: sourceStart)..<sourceEnd])
                    
                    // Extract make/model before parentheses
                    let makeModelStr = ridStr[..<sourceStart].trimmingCharacters(in: .whitespaces)
                    let components = makeModelStr.components(separatedBy: " ")
                    if components.count >= 2 {
                        ridMake = components[0]
                        ridModel = components.dropFirst().joined(separator: " ")
                        ridLookupSuccess = true
                    }
                } else {
                    ridSource = "UNKNOWN"
                    let components = ridStr.components(separatedBy: " ")
                    if components.count >= 2 {
                        ridMake = components[0]
                        ridModel = components.dropFirst().joined(separator: " ")
                        ridLookupSuccess = true
                    }
                }
               }
        }
        
        // Only try MAC-based manufacturer lookup if not already set from remarks
        if manufacturer == nil, let mac = mac {
            print("MAC is \(mac)")
            let cleanMac = mac.replacingOccurrences(of: ":", with: "").uppercased()
            for (brand, prefixes) in macPrefixesByManufacturer {
                for prefix in prefixes {
                    let cleanPrefix = prefix.replacingOccurrences(of: ":", with: "").uppercased()
                    if cleanMac.hasPrefix(cleanPrefix) {
                        manufacturer = brand
                        print("Match found! Manufacturer: \(manufacturer ?? "nil")")
                        break
                    }
                }
                if manufacturer != nil { break }
            }
        }
        
        return (
            mac: mac,
            rssi: rssi,
            caaReg: caaReg,
            idRegType: idRegType,
            manufacturer: manufacturer,
            protocolVersion: protocolVersion,
            description: description,
            speed: speed,
            vspeed: vspeed,
            alt: alt,
            heightAGL: heightAGL,
            heightType: heightType,
            pressureAltitude: pressureAltitude,
            ewDirSegment: ewDirSegment,
            speedMultiplier: speedMultiplier,
            opStatus: opStatus,
            direction: direction,
            timestamp: timestamp,
            runtime: runtime,
            index: index,
            status: status,
            altPressure: altPressure,
            horizAcc: horizAcc,
            vertAcc: vertAcc,
            baroAcc: baroAcc,
            speedAcc: speedAcc,
            selfIDtext: selfIDtext,
            selfIDDesc: selfIDDesc,
            operatorID: operatorID,
            uaType: uaType,
            operatorLat: operatorLat,
            operatorLon: operatorLon,
            operatorAltGeo: operatorAltGeo,
            classification: classification,
            channel: channel,
            phy: phy,
            accessAddress: accessAddress,
            advMode: advMode,
            deviceId: deviceId,
            sequenceId: sequenceId,
            advAddress: advAddress,
            timestampAdv: timestampAdv,
            homeLat: homeLat,
            homeLon: homeLon,
            trackCourse: trackCourse,
            trackSpeed: trackSpeed,
            freq: freq,
            seenBy: seenBy,
            observedAt: observedAt,
            ridTimestamp: ridTimestamp,
            ridMake: ridMake,
            ridModel: ridModel,
            ridSource: ridSource,
            transmissionType: transmissionType
        )
    }
    
    
    
    // MARK: - droneid-go remarks token scan
    private func applyDroneidGoRemarks(_ remarks: String, to message: inout CoTViewModel.CoTMessage) {
        let normalized = remarks
            .replacingOccurrences(of: "; ", with: "|")
            .replacingOccurrences(of: ", ", with: "|")
        let components = normalized.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }

        for component in components {
            if component.hasPrefix("Transport:") {
                let v = component.dropFirst("Transport:".count).trimmingCharacters(in: .whitespaces)
                if !v.isEmpty { message.transport = v }
            } else if component.hasPrefix("BasicFrequency:") {
                let raw = component.dropFirst("BasicFrequency:".count)
                    .replacingOccurrences(of: "MHz", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if let v = Double(raw) { message.basicFrequencyMHz = v }
            } else if component.hasPrefix("FrequencyMessage:") {
                let raw = component.dropFirst("FrequencyMessage:".count)
                    .replacingOccurrences(of: "MHz", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if let v = Double(raw) { message.frequencyMessageMHz = v }
            } else if component.hasPrefix("Timestamp Accuracy:") {
                let v = component.dropFirst("Timestamp Accuracy:".count).trimmingCharacters(in: .whitespaces)
                if !v.isEmpty {
                    message.timestamp_accuracy = v
                    message.timestampAccuracy = v
                }
            } else if component.hasPrefix("Classification Type:") {
                message.classification_type = component.dropFirst("Classification Type:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Operator ID Type:") {
                message.operator_id_type = component.dropFirst("Operator ID Type:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Operator Location Type:") {
                message.operator_location_type = component.dropFirst("Operator Location Type:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Self-ID Text Type:") {
                message.selfIdTextType = component.dropFirst("Self-ID Text Type:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Area Count:") {
                let v = component.dropFirst("Area Count:".count).trimmingCharacters(in: .whitespaces)
                message.area_count = v
                message.areaCount = v
            } else if component.hasPrefix("Area Radius:") {
                let v = component.dropFirst("Area Radius:".count)
                    .replacingOccurrences(of: " m", with: "")
                    .trimmingCharacters(in: .whitespaces)
                message.area_radius = v
                message.areaRadius = v
            } else if component.hasPrefix("Area Floor:") {
                let v = component.dropFirst("Area Floor:".count)
                    .replacingOccurrences(of: " m", with: "")
                    .trimmingCharacters(in: .whitespaces)
                message.area_floor = v
                message.areaFloor = v
            } else if component.hasPrefix("Area Ceiling:") {
                let v = component.dropFirst("Area Ceiling:".count)
                    .replacingOccurrences(of: " m", with: "")
                    .trimmingCharacters(in: .whitespaces)
                message.area_ceiling = v
                message.areaCeiling = v
            } else if component.hasPrefix("Auth Type:") {
                message.authType = component.dropFirst("Auth Type:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Auth Page Count:") {
                message.authPageCount = component.dropFirst("Auth Page Count:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Auth Page:") {
                message.authPage = component.dropFirst("Auth Page:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Auth Length:") {
                message.authLength = component.dropFirst("Auth Length:".count)
                    .trimmingCharacters(in: .whitespaces)
            } else if component.hasPrefix("Auth Data:") {
                message.authData = component.dropFirst("Auth Data:".count)
                    .trimmingCharacters(in: .whitespaces)
            }
        }
    }

    private func handleLocationFields(_ elementName: String) {
        if cotMessage == nil { return }
        
        switch elementName {
        case "location_protocol":
            cotMessage?.location_protocol = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["protocol_version"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "op_status":
            cotMessage?.op_status = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["op_status"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "height_type":
            cotMessage?.height_type = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["height_type"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "ew_dir_segment":
            cotMessage?.ew_dir_segment = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["ew_dir_segment"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "speed_multiplier":
            cotMessage?.speed_multiplier = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["speed_multiplier"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "vertical_accuracy":
            cotMessage?.vertical_accuracy = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["vertical_accuracy"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "horizontal_accuracy":
            cotMessage?.horizontal_accuracy = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["horizontal_accuracy"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "baro_accuracy":
            cotMessage?.baro_accuracy = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["baro_accuracy"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "speed_accuracy":
            cotMessage?.speed_accuracy = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["speed_accuracy"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "timestamp":
            cotMessage?.timestamp = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["timestamp"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "timestamp_accuracy":
            cotMessage?.timestamp_accuracy = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var location = raw["Location/Vector Message"] as? [String: Any] {
                    location["timestamp_accuracy"] = currentValue
                    raw["Location/Vector Message"] = location
                    cotMessage?.rawMessage = raw
                }
            }
            
        default: break
        }
    }
    
    private func handleTransmissionFields(_ elementName: String) {
        if cotMessage == nil { return }
        
        switch elementName {
        case "operator_id":
            cotMessage?.operator_id = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var opMsg = raw["Operator ID Message"] as? [String: Any] {
                    opMsg["operator_id"] = currentValue
                    raw["Operator ID Message"] = opMsg
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "operator_id_type":
            cotMessage?.operator_id_type = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var opMsg = raw["Operator ID Message"] as? [String: Any] {
                    opMsg["operator_id_type"] = currentValue
                    raw["Operator ID Message"] = opMsg
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "aux_rssi":
            aux_rssi = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var auxData = raw["AUX_ADV_IND"] as? [String: Any] {
                    auxData["rssi"] = aux_rssi
                    raw["AUX_ADV_IND"] = auxData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "channel":
            channel = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var auxData = raw["AUX_ADV_IND"] as? [String: Any] {
                    auxData["chan"] = channel
                    raw["AUX_ADV_IND"] = auxData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "phy":
            phy = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var auxData = raw["AUX_ADV_IND"] as? [String: Any] {
                    auxData["phy"] = phy
                    raw["AUX_ADV_IND"] = auxData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "aa":
            aa = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var auxData = raw["AUX_ADV_IND"] as? [String: Any] {
                    auxData["aa"] = aa
                    raw["AUX_ADV_IND"] = auxData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "adv_mode":
            adv_mode = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var aextData = raw["aext"] as? [String: Any] {
                    aextData["AdvMode"] = adv_mode
                    raw["aext"] = aextData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "adv_mac":
            adv_mac = currentValue
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var aextData = raw["aext"] as? [String: Any] {
                    aextData["AdvA"] = adv_mac
                    raw["aext"] = aextData
                    cotMessage?.rawMessage = raw
                }
            }
            
        case "did":
            did = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var aextData = raw["aext"] as? [String: Any] {
                    if var advInfo = aextData["AdvDataInfo"] as? [String: Any] {
                        advInfo["did"] = did
                        aextData["AdvDataInfo"] = advInfo
                        raw["aext"] = aextData
                        cotMessage?.rawMessage = raw
                    }
                }
            }
            
        case "sid":
            sid = Int(currentValue)
            if var raw = cotMessage?.rawMessage as? [String: Any] {
                if var aextData = raw["aext"] as? [String: Any] {
                    if var advInfo = aextData["AdvDataInfo"] as? [String: Any] {
                        advInfo["sid"] = sid
                        aextData["AdvDataInfo"] = advInfo
                        raw["aext"] = aextData
                        cotMessage?.rawMessage = raw
                    }
                }
            }
            
        default: break
        }
    }
    
    private func buildRawMessage(_ mac: String?, _ rssi: Int?, _ desc: String?) -> [String: Any] {
        var raw: [String: Any] = [:]
        
        var basicId: [String: Any] = [:]
        if let mac = mac { basicId["MAC"] = mac }
        if let rssi = rssi { basicId["RSSI"] = rssi }
        if let desc = desc { basicId["description"] = desc }
        if !basicId.isEmpty { raw["Basic ID"] = basicId }
        
        var location: [String: Any] = [:]
        if let protocol_version = location_protocol { 
            location["protocol_version"] = protocol_version
            basicId["protocol_version"] = protocol_version
        }
        if let op_status = op_status { location["op_status"] = op_status }
        if let height_type = height_type { location["height_type"] = height_type }
        if let ew_dir_segment = ew_dir_segment { location["ew_dir_segment"] = ew_dir_segment }
        if let speed_multiplier = speed_multiplier { location["speed_multiplier"] = speed_multiplier }
        if let vertical_accuracy = vertical_accuracy { location["vertical_accuracy"] = vertical_accuracy }
        if let horizontal_accuracy = horizontal_accuracy { location["horizontal_accuracy"] = horizontal_accuracy }
        if let baro_accuracy = baro_accuracy { location["baro_accuracy"] = baro_accuracy }
        if let speed_accuracy = speed_accuracy { location["speed_accuracy"] = speed_accuracy }
        if let timestamp = timestamp { location["timestamp"] = timestamp }
        if let timestamp_accuracy = timestamp_accuracy { location["timestamp_accuracy"] = timestamp_accuracy }
        if !location.isEmpty { raw["Location/Vector Message"] = location }
        
        if let aux_rssi = aux_rssi,
           let channel = channel,
           let phy = phy {
            raw["AUX_ADV_IND"] = [
                "rssi": aux_rssi,
                "chan": channel,
                "phy": phy,
                "aa": aa ?? 0
            ]
        }
        
        if let adv_mode = adv_mode,
           let adv_mac = adv_mac,
           let did = did,
           let sid = sid {
            raw["aext"] = [
                "AdvMode": adv_mode,
                "AdvA": adv_mac,
                "AdvDataInfo": [
                    "did": did,
                    "sid": sid
                ]
            ]
        }
        
        if !basicId.isEmpty { raw["Basic ID"] = basicId }
        
        return raw
    }
    
    private func buildIdType() -> String {
        if eventAttributes["type"]?.contains("-S") == true {
            return "Serial Number (ANSI/CTA-2063-A)"
        } else if eventAttributes["type"]?.contains("-R") == true {
            return "CAA Assigned Registration ID"
        }
        return ""
    }
    
    private func mapUAType(_ typeStr: String?) -> DroneSignature.IdInfo.UAType {
        guard let typeStr = typeStr else { return .helicopter }
        switch typeStr {
        case "Helicopter (or Multirotor)": return .helicopter
        case "Aeroplane", "Airplane": return .aeroplane
        case "Gyroplane": return .gyroplane
        case "Hybrid Lift": return .hybridLift
        case "Ornithopter": return .ornithopter
        case "Glider": return .glider
        case "Kite": return .kite
        case "Free Balloon": return .freeballoon
        case "Captive Balloon": return .captive
        case "Airship": return .airship
        case "Free Fall/Parachute": return .freeFall
        case "Rocket": return .rocket
        case "Tethered Powered Aircraft": return .tethered
        case "Ground Obstacle": return .groundObstacle
        default: return .helicopter
        }
    }
    
    private func mapUAType(_ typeInt: Int) -> DroneSignature.IdInfo.UAType {
        switch typeInt {
        case 0: return .none
        case 1: return .aeroplane
        case 2: return .helicopter
        case 3: return .gyroplane
        case 4: return .hybridLift
        case 5: return .ornithopter
        case 6: return .glider
        case 7: return .kite
        case 8: return .freeballoon
        case 9: return .captive
        case 10: return .airship
        case 11: return .freeFall
        case 12: return .rocket
        case 13: return .tethered
        case 14: return .groundObstacle
        default: return .helicopter
        }
    }
}
