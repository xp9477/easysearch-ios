import SwiftUI

enum SettingsRoute: Hashable {
    case cloudSync
    case utTracker
    case expenseAssistant
    case qingLong
    case webDAV
    case softwareUpdate
    case hiddenSpace
}

@MainActor
final class AppNavigationState: ObservableObject {
    @Published var isPresentingSettings = false
    @Published var pendingSettingsRoute: SettingsRoute?
    /// 深链或快捷方式请求打开的模块(feature id)。
    @Published var pendingModuleID: String?

    func openSettings(_ route: SettingsRoute? = nil) {
        pendingSettingsRoute = route
        isPresentingSettings = true
    }

    func dismissSettings() {
        isPresentingSettings = false
        pendingSettingsRoute = nil
    }

    func openModule(_ featureID: String) {
        isPresentingSettings = false
        pendingSettingsRoute = nil
        pendingModuleID = featureID
    }

    /// 兼容旧调用命名。
    func openWorkbenchModule(_ featureID: String) {
        openModule(featureID)
    }

    /// 统一处理 easysearch:// 与 orbit:// 深链(Quick Actions / 分享 / 系统跳转)。
    func handleDeepLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "easysearch" || scheme == "orbit" else {
            return false
        }
        switch url.host?.lowercased() {
        case "ut":
            openModule("uttracker")
            return true
        case "expense":
            openModule("expense-assistant")
            return true
        case "storage", "webdav":
            openModule("webdav")
            return true
        case "qinglong":
            openModule("qinglong-management")
            return true
        case "settings":
            openSettings()
            return true
        default:
            return false
        }
    }
}

@main
struct EasySearchApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var registry = FeatureRegistry()
    @StateObject private var statusCenter = FeatureStatusCenter.shared

    init() {
        AppGroupStorage.rollbackToStandardIfNeeded()
        RemovedFeatureData.cleanup()
    }

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environmentObject(registry)
                .environmentObject(statusCenter)
                .environmentObject(CloudSyncViewModel.shared)
                .tint(ESUI.sage)
                .onAppear {
                    statusCenter.attach(registry: registry)
                    ShareActionRegistry.register(WebDAVStoreShareAction())
                }
                .task {
                    statusCenter.attach(registry: registry)
                    ShareActionRegistry.register(WebDAVStoreShareAction())
                    await UTNotificationManager.shared.configure()
                    await UTNotificationManager.shared.refreshSchedulesIfAuthorized()
                    await ExpenseAssistantNotificationManager.shared.configure()
                    await ExpenseAssistantNotificationManager.shared.refreshSchedulesIfAuthorized()
                    await CloudSyncViewModel.shared.prepareIfNeeded()
                    await statusCenter.refresh()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { DownloadBackground.shared.enteredBackground() }
                    guard phase == .active else { return }
                    DownloadBackground.shared.enteredForeground()
                    Task {
                        await UTNotificationManager.shared.refreshStateAndSchedules()
                        await ExpenseAssistantNotificationManager.shared.refreshStateAndSchedules()
                        await CloudSyncViewModel.shared.syncIfPossible()
                        await statusCenter.refresh()
                    }
                }
        }
    }
}

enum RemovedFeatureData {
    static let removedDefaultsKeys = [
        "search.history.v1",
        "cached_search_engines",
        "search_engines.remote_last_modified",
        "search.engineUsage.counts.v1",
        "search.engineUsage.lastUsed.v1",
        "training_log.snapshot.v1",
        "email-assistant.persisted-state.v1",
        "email-assistant.persisted-state.v2",
        "email-assistant.persisted-state.v3",
        "imageTranslate.targetLanguage",
        "imageTranslate.ai.baseURL",
        "imageTranslate.deepseek.model",
        "currencyConverter.cachedRates.v2",
        "currencyConverter.cachedDate.v2",
        "currencyConverter.cachedRate",
        "currencyConverter.cachedDate"
    ]

    static func cleanup(
        userDefaults: UserDefaults = .standard,
        fileManager: FileManager = .default
    ) {
        removedDefaultsKeys.forEach { userDefaults.removeObject(forKey: $0) }

        // Clean up removed feature IDs from persisted module ordering if present.
        let orderKey = "featureRegistry.moduleFeatureOrder"
        if let savedOrder = userDefaults.stringArray(forKey: orderKey) {
            let pruned = savedOrder.filter { $0 != "training-log" && $0 != "easysearch" && $0 != "currency" }
            if pruned != savedOrder {
                userDefaults.set(pruned, forKey: orderKey)
            }
        }

        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let imageTranslateDirectory = appSupport
            .appendingPathComponent("EasySearch/ImageTranslate", isDirectory: true)
        try? fileManager.removeItem(at: imageTranslateDirectory)

        let cachesDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let faviconCacheDirectory = cachesDirectory
            .appendingPathComponent("EasySearch/Favicons-v1", isDirectory: true)
        try? fileManager.removeItem(at: faviconCacheDirectory)

        KeychainStore(service: "com.easysearch.image-translate")
            .delete(account: "ai.api-key.v1")
    }
}

private struct AppShellView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var navigationState = AppNavigationState()
    @StateObject private var shareInboxCoordinator = ShareInboxCoordinator()
    @ObservedObject private var shortcutRouter = AppShortcutRouter.shared

    var body: some View {
        DashboardView(isTabActive: !navigationState.isPresentingSettings)
            .environmentObject(navigationState)
            .task {
                shareInboxCoordinator.refreshIfNeeded()
                shortcutRouter.consume(into: navigationState)
            }
            .onChange(of: shortcutRouter.pendingShortcutType) { _, newValue in
                guard newValue != nil else { return }
                shortcutRouter.consume(into: navigationState)
            }
            .onOpenURL { url in
                if navigationState.handleDeepLink(url) { return }
                shareInboxCoordinator.handleIncomingURL(url)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    shareInboxCoordinator.refreshIfNeeded()
                }
            }
            .sheet(isPresented: $navigationState.isPresentingSettings) {
                SettingsView()
                    .environmentObject(navigationState)
            }
            .sheet(item: $shareInboxCoordinator.presentedBatch) { batch in
                IncomingShareActionsView(items: batch.items) { _ in
                    shareInboxCoordinator.consume(batch)
                }
            }
    }
}
