import SwiftUI
import SwiftData
import UserNotifications

@main
struct ClothLedgerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let container: ModelContainer

    init() {
        Theme.configureAppearance()
        do {
            container = try ModelContainer(for: LaundryBatch.self, ClothingItem.self, BatchPhoto.self)
        } catch {
            fatalError("ClothLedger could not open its ledger store: \(error)")
        }
        BackupManager.shared.attach(container)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(NotificationRouter.shared)
                .environmentObject(BackupManager.shared)
                .preferredColorScheme(.dark)
                .tint(Theme.brass)
        }
        .modelContainer(container)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        return true
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var expiry = ProvisioningInfo.expiry()

    var body: some View {
        LedgerHomeView(expiry: expiry)
            .background(Theme.background.ignoresSafeArea())
            .task { await launchSync() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background:
                    BackupManager.shared.flushIfNeeded()
                case .active:
                    let fresh = ProvisioningInfo.expiry()
                    if fresh != expiry {
                        expiry = fresh
                        ReminderScheduler.scheduleResign(expiry: fresh.date)
                    }
                default:
                    break
                }
            }
    }

    /// Re-syncs every reminder on launch (re-signing moves the expiry, and past ones drop off).
    private func launchSync() async {
        #if DEBUG
        DebugSupport.handleLaunch(context: context)
        #endif
        if expiry.date != nil {
            await ReminderScheduler.requestAuthorizationIfNeeded()
        }
        let batches = (try? context.fetch(FetchDescriptor<LaundryBatch>())) ?? []
        ReminderScheduler.rescheduleAll(batches, expiry: expiry.date)
    }
}
