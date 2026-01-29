import SwiftUI
import SwiftData
import BackgroundTasks

@main
struct ScutuApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    // SwiftData model container
    let swiftDataService = SwiftDataService.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    // Migrate from JSON on first launch
                    await migrateIfNeeded()
                }
        }
        .modelContainer(swiftDataService.modelContainer)
    }
    
    private func migrateIfNeeded() async {
        do {
            try await swiftDataService.migrateFromJSON()
        } catch {
            print("❌ [ScutuApp] Migration failed: \(error)")
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Register background tasks
        RefreshService.shared.registerBackgroundTasks()

        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Schedule background tasks when entering background
        RefreshService.shared.scheduleBackgroundTasks()

        // Prune old cache
        Task {
            _ = await RefreshService.shared.pruneCache()
        }
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Refresh library when coming to foreground
        Task { @MainActor in
            await RefreshService.shared.refreshLibrary()
        }
    }
}
