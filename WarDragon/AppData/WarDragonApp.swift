//
//  WarDragonApp.swift
//  WarDragon
//
//  Created by Luke on 11/18/24.
//

import SwiftUI
import SwiftData
import BackgroundTasks
import UserNotifications

extension Font {
    static let appDefault    = Font.system(.body,       design: .monospaced)
    static let appHeadline   = Font.system(.headline,   design: .monospaced)
    static let appSubheadline = Font.system(.subheadline, design: .monospaced)
    static let appCaption    = Font.system(.caption,    design: .monospaced)
}

@main
struct WarDragonApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    
    @StateObject private var statusViewModel = StatusViewModel()
    @StateObject private var spectrumViewModel = SpectrumData.SpectrumViewModel()
    @StateObject private var cotViewModel: CoTViewModel
    
    init() {
        let statusVM = StatusViewModel()
        let spectrumVM = SpectrumData.SpectrumViewModel()
        let cotVM = CoTViewModel(statusViewModel: statusVM, spectrumViewModel: spectrumVM)
        
        _statusViewModel = StateObject(wrappedValue: statusVM)
        _spectrumViewModel = StateObject(wrappedValue: spectrumVM)
        _cotViewModel = StateObject(wrappedValue: cotVM)
        
        #if DEBUG
        SeriesSmoother.selfCheck()
        #endif

        let container = modelContainer
        Task { @MainActor in
            OpenSkyService.shared.cotViewModel = cotVM
            PerfHeartbeat.shared.cotViewModel = cotVM
            PerfHeartbeat.shared.start()
            MainThreadWatchdog.shared.start()

            Self.wireStorage(container, statusVM)
            if Self.isUsingTemporaryStore && UIApplication.shared.applicationState == .background {
                Self.isResumePostponed = true
                BackgroundDiagnostics.shared.log(.lifecycle, "resume postponed", "saved detections are not readable yet")
            } else {
                cotVM.resumeAfterUnexpectedExit()
            }
        }
    }

    @MainActor static var isResumePostponed = false

    @MainActor
    private static func wireStorage(_ container: ModelContainer, _ statusVM: StatusViewModel) {
        SwiftDataStorageManager.shared.modelContext = container.mainContext
        SwiftDataStorageManager.shared.statusViewModel = statusVM
        statusVM.modelContext = container.mainContext
    }
    
    // SwiftData model container with recovery
    let modelContainer: ModelContainer = {
        let schema = Schema([
            StoredDroneEncounter.self,
            StoredFlightPoint.self,
            StoredSignature.self,
            StoredADSBEncounter.self,
            OpenSkySettings.self,
            CachedAircraft.self
        ])
        
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true
        )
        
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            print("SwiftData initialization failed: \(error.localizedDescription)")

            if WarDragonApp.isStoreReadable() {
                let moved = WarDragonApp.moveStoreAside()
                if let container = try? ModelContainer(for: schema, configurations: [modelConfiguration]) {
                    print("Opened a new store; previous files kept: \(moved.map(\.kept.lastPathComponent))")
                    WarDragonApp.storeWarning = "Your saved detections could not be read, so a new database was started. The old file was kept on this device and nothing was deleted. You can restore a backup in Settings, Database Management."
                    return container
                }
                WarDragonApp.restoreStore(moved)
            }

            WarDragonApp.isUsingTemporaryStore = true
            WarDragonApp.storeWarning = "The database could not be opened. New detections will be lost when the app closes. Close the app fully and open it again."
            let temporary = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: [temporary])
            } catch {
                fatalError("Could not create an in-memory ModelContainer: \(error)")
            }
        }
    }()

    static var isUsingTemporaryStore = false
    private static var storeWarning: String?
    @State private var shownStoreWarning: String?

    private struct MovedFile {
        let original: URL
        let kept: URL
    }

    private static func isStoreReadable() -> Bool {
        guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return false }
        let store = directory.appendingPathComponent("default.store")
        guard FileManager.default.fileExists(atPath: store.path) else { return true }
        guard let handle = try? FileHandle(forReadingFrom: store) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) != nil
    }

    private static func moveStoreAside() -> [MovedFile] {
        let fileManager = FileManager.default
        guard let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return [] }
        let stamp = Int(Date().timeIntervalSince1970)

        return ["default.store", "default.store-wal", "default.store-shm"].compactMap { name in
            let original = directory.appendingPathComponent(name)
            let kept = directory.appendingPathComponent("unreadable-\(stamp)-\(name)")
            guard fileManager.fileExists(atPath: original.path) else { return nil }
            do {
                try fileManager.moveItem(at: original, to: kept)
                return MovedFile(original: original, kept: kept)
            } catch {
                print("Could not set aside \(name): \(error.localizedDescription)")
                return nil
            }
        }
    }

    private static func restoreStore(_ moved: [MovedFile]) {
        guard !moved.isEmpty else { return }
        let fileManager = FileManager.default

        if let directory = moved.first?.original.deletingLastPathComponent() {
            for name in ["default.store-wal", "default.store-shm"] where !moved.contains(where: { $0.original.lastPathComponent == name }) {
                try? fileManager.removeItem(at: directory.appendingPathComponent(name))
            }
        }

        for file in moved {
            do {
                if fileManager.fileExists(atPath: file.original.path) {
                    _ = try fileManager.replaceItemAt(file.original, withItemAt: file.kept)
                } else {
                    try fileManager.moveItem(at: file.kept, to: file.original)
                }
            } catch {
                print("Could not restore \(file.original.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .modelContainer(modelContainer)
                .environmentObject(statusViewModel)
                .environmentObject(spectrumViewModel)
                .environmentObject(cotViewModel)
                .alert("Saved Detections", isPresented: Binding(
                    get: { shownStoreWarning != nil },
                    set: { if !$0 { shownStoreWarning = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(shownStoreWarning ?? "")
                }
                .task {
                    shownStoreWarning = Self.storeWarning
                    await configureOpenSkyService()
                    await performMigrationIfNeeded()
                }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            switch newPhase {
            case .background:
                print("Scene Phase: Background")
            case .inactive:
                print("Scene Phase: Inactive (from \(oldPhase))")
            case .active:
                print("Scene Phase: Active")
            @unknown default:
                break
            }
        }
    }
    
    @MainActor
    private func configureOpenSkyService() async {
        let context = modelContainer.mainContext
        OpenSkyService.shared.configure(with: context)
    }
    
    @MainActor
    private func performMigrationIfNeeded() async {
        let context = modelContainer.mainContext
        let migrationManager = DataMigrationManager.shared
        print("Migration Status: \(migrationManager.migrationStatus)")

        guard !Self.isUsingTemporaryStore else {
            print("Skipping migration while the database is unavailable")
            return
        }

        guard migrationManager.needsMigration else {
            print("No migration needed - data already in SwiftData")
            DroneStorageManager.shared.loadFromStorage()
            return
        }
        
        print("DEBUG:  Starting data migration (first run)...")
        print("   This is a one-time process to migrate your data to the new storage system")
        
        do {
            // Only create backup if one doesn't already exist
            let existingBackups = (try? migrationManager.listBackupFiles()) ?? []
            let hasLegacyBackup = existingBackups.contains { $0.lastPathComponent.hasPrefix("wardragon_backup_") }
            
            if !hasLegacyBackup {
                do {
                    let backupURL = try migrationManager.createBackup()
                    print("Backup created at: \(backupURL.path)")
                } catch {
                    print("Warning: Backup creation failed (non-fatal): \(error.localizedDescription)")
                    print("   Migration will continue, but you may want to manually backup your data")
                }
            } else {
                print("Backup already exists, skipping duplicate backup creation")
            }
            
            // Perform migration with retry logic
            var migrationSucceeded = false
            var lastError: Error?
            
            for attempt in 1...3 {
                do {
                    if attempt > 1 {
                        print("Migration attempt \(attempt)/3...")
                        try await Task.sleep(nanoseconds: 500_000_000)
                    }
                    
                    try await migrationManager.migrate(modelContext: context)
                    migrationSucceeded = true
                    break
                } catch {
                    lastError = error
                    print("Migration attempt \(attempt) failed: \(error.localizedDescription)")
                    
                    if attempt < 3 {
                        print("   Will retry...")
                    }
                }
            }
            
            if migrationSucceeded {
                print("Migration completed successfully!")
                print("   Your data has been migrated to the new storage system")
                print("   New Migration Status: \(migrationManager.migrationStatus)")
                
                // Verify migration by checking data count
                let verifyDescriptor = FetchDescriptor<StoredDroneEncounter>()
                let count = try context.fetchCount(verifyDescriptor)
                print("Verification: \(count) encounters now stored in SwiftData")
                
                // Force DroneStorageManager to reload from SwiftData
                DroneStorageManager.shared.loadFromStorage()
                
                // Update cached stats in batches to avoid loading everything at once
                print("DEBUG:  Checking for encounters needing stat updates...")
                var updateDescriptor = FetchDescriptor<StoredDroneEncounter>(
                    predicate: #Predicate<StoredDroneEncounter> { encounter in
                        encounter.cachedFlightPointCount == 0 || encounter.cachedMaxAltitude == 0
                    }
                )
                updateDescriptor.fetchLimit = 50  // Process 50 at a time max
                
                let encountersNeedingUpdate = try context.fetch(updateDescriptor)
                
                if !encountersNeedingUpdate.isEmpty {
                    print("   Updating cached stats for \(encountersNeedingUpdate.count) encounters...")
                    for encounter in encountersNeedingUpdate {
                        encounter.updateCachedStats()
                    }
                    try context.save()
                    print(" Updated cached stats for \(encountersNeedingUpdate.count) encounters")
                } else {
                    print("   All encounters already have cached stats - skipping")
                }
                
                print("Migration complete - app is now using the new storage system")
            } else {
                throw lastError ?? NSError(domain: "Migration", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unknown migration error"])
            }
            
        } catch {
            print("Migration failed after all attempts: \(error.localizedDescription)")
            print("   Don't worry - your data is safe!")
            print("   • App will continue using UserDefaults as fallback")
            print("   • Migration will be retried automatically on next launch")
            print("   • Your original data has been preserved")
            
            // Load from UserDefaults fallback
            DroneStorageManager.shared.loadFromStorage()
            
            // Log additional debugging info
            if let nsError = error as NSError? {
                print("   Debug info: domain=\(nsError.domain), code=\(nsError.code)")
                if let underlyingError = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
                    print("   Underlying: \(underlyingError.localizedDescription)")
                }
            }
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    private let bgIDs = [
        "com.wardragon.processMessages",
        "com.wardragon.updateStatus",
        "com.wardragon.refreshConnections"
    ]

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        // Clear background monitoring flag on startup
        UserDefaults.standard.set(false, forKey: "BackgroundMonitoringActive")
        UserDefaults.standard.synchronize()

        UNUserNotificationCenter.current().delegate = self
        BackgroundDiagnostics.shared.startHeartbeat()
        setupAppLifecycleObservers()
        registerBGTasks()
        scheduleAllBGTasks()
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            scene.windows.first?.frame = scene.windows.first?.frame ?? .zero
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func application(_ application: UIApplication,
                     didReceiveRemoteNotification userInfo: [AnyHashable : Any],
                     fetchCompletionHandler completion: @escaping (UIBackgroundFetchResult) -> Void) {

        if let trigger = (userInfo["dragon"] as? [String : String])?["trigger"],
           trigger == "processMessages" {
            scheduleBGTask(id: "com.wardragon.processMessages", delay: 0)
        }
        completion(.newData)
    }

    private func setupAppLifecycleObservers() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(appMovingToBackground),
                                               name: UIApplication.didEnterBackgroundNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(appMovingToForeground),
                                               name: UIApplication.willEnterForegroundNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleMemoryWarning),
                                               name: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil)
    }
    
    @objc private func handleMemoryWarning() {
        print("⚠️ Memory warning received - performing aggressive cleanup")
        BackgroundDiagnostics.shared.log(.memory, "system memory warning",
                                         String(format: "resident=%.1fMB", getMemoryUsage()))

        Task { @MainActor in
            // Get memory info before cleanup
            let memoryBefore = getMemoryUsage()
            print("   Memory before cleanup: \(memoryBefore)MB")
            
            DroneStorageManager.shared.forceSave()
            SwiftDataStorageManager.shared.forceSave()
            BackgroundManager.shared.checkMemoryUsage()
            
            // If in background and memory is critical, temporarily pause processing
            if UIApplication.shared.applicationState == .background {
                let memoryAfter = getMemoryUsage()
                print("   Memory after cleanup: \(memoryAfter)MB")
                
                if memoryAfter > 80 {  // If still using >80MB in background, that's a lot
                    print("⚠️ High memory usage in background - consider pausing if issues persist")
                }
            }
            
            print("✅ Memory warning cleanup completed")
        }
    }
    
    private func getMemoryUsage() -> Double {
        var taskInfo = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size)/4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &taskInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        
        if kerr == KERN_SUCCESS {
            return Double(taskInfo.resident_size) / 1024.0 / 1024.0
        }
        return 0
    }

    private var foregroundCacheCapacity: (memory: Int, disk: Int)?

    @objc private func appMovingToBackground() {
        print("App moving to background")
        BackgroundDiagnostics.shared.log(.lifecycle, "entered background", "")

        MainActor.assumeIsolated {
            BackgroundManager.shared.startBackgroundProcessing()
        }

        if foregroundCacheCapacity == nil {
            foregroundCacheCapacity = (URLCache.shared.memoryCapacity, URLCache.shared.diskCapacity)
        }

        Task { @MainActor in
            let memoryBefore = getMemoryUsage()
            print("   Memory before background prep: \(memoryBefore)MB")
            
            // AGGRESSIVE memory cleanup for background
            SwiftDataStorageManager.shared.releaseBackgroundMemory()
            DroneStorageManager.shared.forceSave()
            
            // Clear ALL caches
            URLCache.shared.removeAllCachedResponses()
            URLCache.shared.memoryCapacity = 0  // Disable memory cache
            URLCache.shared.diskCapacity = 0     // Disable disk cache
            
            ZMQHandler.shared.clearCaches()
            
            // Force garbage collection
            autoreleasepool {
                // Intentionally empty - just forces cleanup
            }
            
            let memoryAfter = getMemoryUsage()
            print("   Memory after cleanup: \(memoryAfter)MB (freed \(String(format: "%.1f", memoryBefore - memoryAfter))MB)")
            
            // iOS kills apps >50MB in background. If we're still high, warn
            if memoryAfter > 50 {
                print("⚠️ WARNING: Still using \(memoryAfter)MB - iOS may kill us!")
                print("   Normal background limit is 50-80MB")
            }
            
            print("Forced data save and memory cleanup completed")
            
            let isListening = Settings.shared.isListening
            let enableBg = Settings.shared.enableBackgroundDetection
            
            print("AppDelegate: isListening=\(isListening), enableBackgroundDetection=\(enableBg)")
            
            if isListening && enableBg {
                print("App entering background - ALWAYS continue monitoring")
                UserDefaults.standard.set(true, forKey: "BackgroundMonitoringActive")
                UserDefaults.standard.synchronize()
                
                ZMQHandler.shared.setBackgroundMode(true)
                print("Background monitoring enabled")
            } else {
                print("App entering background - NOT monitoring (user not listening or bg disabled)")
                BackgroundDiagnostics.shared.log(.lifecycle, "background monitoring off",
                                                 "isListening=\(isListening) enableBg=\(enableBg)")
                UserDefaults.standard.set(false, forKey: "BackgroundMonitoringActive")
                UserDefaults.standard.synchronize()
            }
            BackgroundDiagnostics.shared.flush()
        }
    }

    @objc private func appMovingToForeground() {
        print("App moving to foreground")
        BackgroundDiagnostics.shared.reportForegroundGap()
        BackgroundDiagnostics.shared.log(.lifecycle, "returned to foreground", "")

        if let capacity = foregroundCacheCapacity {
            URLCache.shared.memoryCapacity = capacity.memory
            URLCache.shared.diskCapacity = capacity.disk
            foregroundCacheCapacity = nil
        }

        Task { @MainActor in
            WarDragonApp.isResumePostponed = false
            ZMQHandler.shared.setBackgroundMode(false)
            
            UserDefaults.standard.set(false, forKey: "BackgroundMonitoringActive")
            UserDefaults.standard.synchronize()
            
            BackgroundManager.shared.stopBackgroundProcessing(stopKeepAlive: !Settings.shared.isListening)

            print("Returned to foreground mode")
        }
    }

    private func registerBGTasks() {
        bgIDs.forEach { id in
            BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
                self.handleBGTask(task)
            }
        }
    }

    private func scheduleAllBGTasks() {
        Task { @MainActor in
            guard Settings.shared.enableBackgroundDetection else {
                print("Background detection disabled - skipping BGTask scheduling")
                return
            }
            
            bgIDs.forEach { id in scheduleBGTask(id: id, delay: 15*60) }
        }
    }

    private func scheduleBGTask(id: String, delay: TimeInterval) {
        let req = BGProcessingTaskRequest(identifier: id)
        req.requiresNetworkConnectivity = true
        req.earliestBeginDate = Date(timeIntervalSinceNow: delay)
        try? BGTaskScheduler.shared.submit(req)
    }

    private func handleBGTask(_ task: BGTask) {
        BackgroundDiagnostics.shared.log(.bgtask, "BGProcessingTask fired", task.identifier)
        scheduleBGTask(id: task.identifier, delay: 15*60)

        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let isInBackground = UIApplication.shared.applicationState == .background
                if WarDragonApp.isUsingTemporaryStore && isInBackground
                    && (WarDragonApp.isResumePostponed || !Settings.shared.isListening) {
                    BackgroundDiagnostics.shared.flush()
                    task.setTaskCompleted(success: true)
                    exit(0)
                }

                BackgroundManager.shared.startBackgroundProcessing()
                SwiftDataStorageManager.shared.forceSave()
                BackgroundDiagnostics.shared.flush()

                guard isInBackground, Settings.shared.isListening, Settings.shared.enableBackgroundDetection else {
                    task.setTaskCompleted(success: true)
                    return
                }
                self.keepListeningUntilAudioRuns(task)
            }
        }
    }

    @MainActor
    private func keepListeningUntilAudioRuns(_ task: BGTask) {
        let hold = Task { @MainActor in
            repeat {
                try? await Task.sleep(for: .seconds(5))
            } while !Task.isCancelled && Settings.shared.isListening && !SilentAudioKeepAlive.shared.isRunning

            SwiftDataStorageManager.shared.forceSave()
            BackgroundDiagnostics.shared.flush()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { hold.cancel() }
    }

    func applicationWillTerminate(_ application: UIApplication) {
        MainActor.assumeIsolated {
            SwiftDataStorageManager.shared.forceSave()
            Settings.shared.isListening = false
        }
        BackgroundDiagnostics.shared.log(.lifecycle, "app terminating", "")
        BackgroundDiagnostics.shared.flush()
        ZMQHandler.shared.disconnect()
    }

    deinit { NotificationCenter.default.removeObserver(self) }
}
