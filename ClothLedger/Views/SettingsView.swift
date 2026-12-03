import SwiftUI
import SwiftData
import UserNotifications
import UniformTypeIdentifiers

struct SettingsView: View {
    let expiry: ProvisioningInfo.Expiry

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var backup: BackupManager
    @Query private var batches: [LaundryBatch]

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showFolderPicker = false
    @State private var showImporter = false
    @State private var pendingImport: Data?
    @State private var message: String?
    @State private var isBackingUp = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    signingCard
                    notificationsCard
                    autoBackupCard
                    manualBackupCard
                    aboutCard
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 32)
            }
            .background(Theme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
            .task { await refreshStatus() }
            .alert("ClothLedger", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
            .confirmationDialog("Replace all data with this backup?",
                                isPresented: Binding(get: { pendingImport != nil },
                                                     set: { if !$0 { pendingImport = nil } }),
                                titleVisibility: .visible) {
                Button("Replace Everything", role: .destructive) { restorePending() }
                Button("Cancel", role: .cancel) { pendingImport = nil }
            } message: {
                Text("Every current batch, photo and reminder is replaced by the backup's contents.")
            }
            .fileExporter(isPresented: $showExporter, document: exportDocument,
                          contentType: .json, defaultFilename: BackupManager.suggestedFileName()) { result in
                if case .failure(let error) = result { message = error.localizedDescription }
                else { message = "Backup exported." }
            }
        }
        .tint(Theme.brass)
    }

    // MARK: Cards

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).sectionHeader().padding(.top, 24)
            VStack(alignment: .leading, spacing: 12) { content() }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ledgerCard()
        }
    }

    private var signingCard: some View {
        card("Signing") {
            switch expiry {
            case .exact(let date):
                row("Signed until", LedgerFormat.dateTime(date), alert: date.timeIntervalSinceNow < 48 * 3600)
            case .estimated(let date):
                row("Signed until (est.)", LedgerFormat.dateTime(date), alert: date.timeIntervalSinceNow < 48 * 3600)
            case .none:
                row("Signed until", "No expiry (simulator)", alert: false)
            }
            Text("A free Apple ID signs the app for 7 days. When it expires, nothing is lost. Connect to the Mac and press Run in Xcode, and everything is back. You'll get reminders 2 days, 1 day and 3 hours before.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var notificationsCard: some View {
        card("Notifications") {
            row("Status", statusText, alert: notificationStatus == .denied)
            switch notificationStatus {
            case .notDetermined:
                Button("Allow Notifications") {
                    Task {
                        await ReminderScheduler.requestAuthorizationIfNeeded()
                        await refreshStatus()
                        ReminderScheduler.rescheduleAll(batches, expiry: expiry.date)
                    }
                }
                .fontWeight(.semibold)
            case .denied:
                Button("Open Notification Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .fontWeight(.semibold)
            default:
                EmptyView()
            }
        }
    }

    private var autoBackupCard: some View {
        card("Auto-backup") {
            row("Folder", backup.folderName ?? "Off", alert: false)
            if let last = backup.lastBackup {
                row("Last backup", LedgerFormat.dateTime(last), alert: false)
            }
            if let error = backup.lastError {
                Text(error).font(.footnote).foregroundStyle(Theme.oxbloodText)
            }
            Text("Pick a folder once (iCloud Drive or On My iPhone). ClothLedger saves the latest copy there after every change, and keeps the last 4 weekly copies.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 10) {
                Button(backup.isAutoBackupOn ? "Change Folder" : "Choose Folder") { showFolderPicker = true }
                    .buttonStyle(BrassButtonStyle())
                if backup.isAutoBackupOn {
                    Button {
                        isBackingUp = true
                        Task {
                            await backup.backupNow()
                            isBackingUp = false
                            if backup.lastError == nil { message = "Backed up to \(backup.folderName ?? "folder")." }
                        }
                    } label: {
                        if isBackingUp { ProgressView().tint(Theme.background) } else { Text("Back Up Now") }
                    }
                    .buttonStyle(BrassButtonStyle(fill: Theme.input, foreground: Theme.brass))
                }
            }
            if backup.isAutoBackupOn {
                Button("Turn Off Auto-backup", role: .destructive) { backup.clearFolder() }
                    .font(.footnote)
                    .foregroundStyle(Theme.oxbloodText)
            }
        }
        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                do {
                    try backup.setFolder(url)
                    Task { await backup.backupNow() }
                } catch { message = error.localizedDescription }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private var manualBackupCard: some View {
        card("Export & Import") {
            Text("Save a single backup file anywhere, or restore from one. A restore replaces everything in the ledger.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 10) {
                Button("Export") {
                    do {
                        exportDocument = BackupDocument(data: try backup.exportData())
                        showExporter = true
                    } catch { message = error.localizedDescription }
                }
                .buttonStyle(BrassButtonStyle())
                Button("Import") { showImporter = true }
                    .buttonStyle(BrassButtonStyle(fill: Theme.input, foreground: Theme.brass))
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    _ = try BackupManager.decode(data)
                    pendingImport = data
                } catch { message = error.localizedDescription }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private var aboutCard: some View {
        card("About") {
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            row("Version", version, alert: false)
            row("Batches", "\(batches.count)", alert: false)
            row("Photos", "\(batches.reduce(0) { $0 + $1.photos.count })", alert: false)
        }
    }

    private func row(_ label: String, _ value: String, alert: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: 12)
            Text(value)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(alert ? Theme.oxbloodText : Theme.text)
        }
        .font(.subheadline)
    }

    private var statusText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral: "On"
        case .denied: "Off"
        case .notDetermined: "Not asked yet"
        @unknown default: "Unknown"
        }
    }

    // MARK: Actions

    private func refreshStatus() async {
        notificationStatus = await ReminderScheduler.authorizationStatus()
    }

    private func restorePending() {
        guard let data = pendingImport else { return }
        pendingImport = nil
        do {
            let n = try backup.restore(from: data)
            backup.scheduleAutoBackup()
            message = "Restored \(n) \(n == 1 ? "batch" : "batches")."
        } catch { message = error.localizedDescription }
    }
}
