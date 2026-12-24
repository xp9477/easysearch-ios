import Foundation
import XCTest
@testable import EasySearch

final class AppGroupRollbackTests: XCTestCase {
    private var standard: UserDefaults!
    private var group: UserDefaults!
    private let standardSuite = "AppGroupRollbackTests.standard"
    private let groupSuite = "AppGroupRollbackTests.group"

    override func setUp() {
        super.setUp()
        standard = UserDefaults(suiteName: standardSuite)
        group = UserDefaults(suiteName: groupSuite)
        standard.removePersistentDomain(forName: standardSuite)
        group.removePersistentDomain(forName: groupSuite)
    }

    override func tearDown() {
        standard.removePersistentDomain(forName: standardSuite)
        group.removePersistentDomain(forName: groupSuite)
        super.tearDown()
    }

    func testRollbackCopiesGroupValuesOverStandard() {
        let entriesData = Data("group-entries".utf8)
        let expenseData = Data("group-expenses".utf8)
        group.set(entriesData, forKey: UTTrackerStorage.entriesKey)
        group.set(expenseData, forKey: ExpenseAssistantStorage.snapshotKey)
        group.set(Data("group-holiday".utf8), forKey: "\(AppGroupStorage.holidayCacheKeyPrefix)2026_v1")
        standard.set(Data("stale".utf8), forKey: UTTrackerStorage.entriesKey)

        AppGroupStorage.rollbackToStandardIfNeeded(standard: standard, group: group)

        XCTAssertEqual(standard.data(forKey: UTTrackerStorage.entriesKey), entriesData)
        XCTAssertEqual(standard.data(forKey: ExpenseAssistantStorage.snapshotKey), expenseData)
        XCTAssertEqual(
            standard.data(forKey: "\(AppGroupStorage.holidayCacheKeyPrefix)2026_v1"),
            Data("group-holiday".utf8)
        )
        XCTAssertTrue(standard.bool(forKey: AppGroupStorage.rollbackMarkerKey))
    }

    func testRollbackRunsOnlyOnce() {
        group.set(Data("first".utf8), forKey: ExpenseAssistantStorage.snapshotKey)
        AppGroupStorage.rollbackToStandardIfNeeded(standard: standard, group: group)

        group.set(Data("second".utf8), forKey: ExpenseAssistantStorage.snapshotKey)
        AppGroupStorage.rollbackToStandardIfNeeded(standard: standard, group: group)

        XCTAssertEqual(standard.data(forKey: ExpenseAssistantStorage.snapshotKey), Data("first".utf8))
    }

    func testRollbackKeepsStandardValuesWhenGroupIsEmpty() {
        let existing = Data("local-only".utf8)
        standard.set(existing, forKey: ExpenseAssistantStorage.snapshotKey)

        AppGroupStorage.rollbackToStandardIfNeeded(standard: standard, group: group)

        XCTAssertEqual(standard.data(forKey: ExpenseAssistantStorage.snapshotKey), existing)
    }

    func testRollbackMarksDoneWhenGroupUnavailable() {
        AppGroupStorage.rollbackToStandardIfNeeded(standard: standard, group: nil)

        XCTAssertTrue(standard.bool(forKey: AppGroupStorage.rollbackMarkerKey))
    }

    func testCloudIdentityStoreBindsFirstAccountAndRejectsDifferentAccount() {
        let key = "test.cloud.identity"
        let store = CloudSyncIdentityStore(userDefaults: standard, key: key)
        let firstUserID = UUID()
        let secondUserID = UUID()

        XCTAssertEqual(store.match(for: firstUserID), .unbound)

        store.bind(to: firstUserID)

        XCTAssertEqual(store.match(for: firstUserID), .matches)
        XCTAssertEqual(store.match(for: secondUserID), .mismatches)
    }

    func testCloudIdentityStoreRejectsCorruptBindingInsteadOfRebinding() {
        let key = "test.cloud.identity.corrupt"
        standard.set("not-a-uuid", forKey: key)
        let store = CloudSyncIdentityStore(userDefaults: standard, key: key)

        XCTAssertEqual(store.match(for: UUID()), .mismatches)
        XCTAssertEqual(standard.string(forKey: key), "not-a-uuid")
    }

    func testRemovedFeatureCleanupPurgesRemovedModuleKeysAndPrunesModuleOrder() {
        standard.set(Data("engines".utf8), forKey: "cached_search_engines")
        standard.set(["Google": 5], forKey: "search.engineUsage.counts.v1")
        standard.set(Data("workout".utf8), forKey: "training_log.snapshot.v1")
        standard.set(Data("rates".utf8), forKey: "currencyConverter.cachedRates.v2")
        standard.set(Data("ql".utf8), forKey: "qinglong.panel_profile.v1")
        standard.set(Data("webdav".utf8), forKey: "webdav.locations.v2")
        standard.set(
            ["training-log", "uttracker", "easysearch", "currency", "qinglong-management", "webdav", "expense-assistant"],
            forKey: "featureRegistry.moduleFeatureOrder"
        )
        let keptExpense = Data("keep-expense".utf8)
        standard.set(keptExpense, forKey: ExpenseAssistantStorage.snapshotKey)

        RemovedFeatureData.cleanup(userDefaults: standard)

        XCTAssertNil(standard.data(forKey: "cached_search_engines"))
        XCTAssertNil(standard.dictionary(forKey: "search.engineUsage.counts.v1"))
        XCTAssertNil(standard.data(forKey: "training_log.snapshot.v1"))
        XCTAssertNil(standard.data(forKey: "currencyConverter.cachedRates.v2"))
        XCTAssertNil(standard.data(forKey: "qinglong.panel_profile.v1"))
        XCTAssertNil(standard.data(forKey: "webdav.locations.v2"))
        XCTAssertEqual(
            standard.stringArray(forKey: "featureRegistry.moduleFeatureOrder"),
            ["uttracker", "expense-assistant"]
        )
        XCTAssertEqual(standard.data(forKey: ExpenseAssistantStorage.snapshotKey), keptExpense)
    }

    @MainActor
    func testOrbitNavigationRoutesSupportedDeepLinksAndRejectsRemovedModules() throws {
        let nav = AppNavigationState()

        XCTAssertTrue(nav.handleDeepLink(try XCTUnwrap(URL(string: "orbit://ut"))))
        XCTAssertEqual(nav.pendingModuleID, "uttracker")
        XCTAssertFalse(nav.isPresentingSettings)

        XCTAssertTrue(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://expense"))))
        XCTAssertEqual(nav.pendingModuleID, "expense-assistant")
        XCTAssertFalse(nav.isPresentingSettings)

        XCTAssertTrue(nav.handleDeepLink(try XCTUnwrap(URL(string: "orbit://settings"))))
        XCTAssertTrue(nav.isPresentingSettings)

        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://storage"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://webdav"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://qinglong"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "orbit://storage"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "orbit://qinglong"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://search?q=test"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "easysearch://training"))))
        XCTAssertFalse(nav.handleDeepLink(try XCTUnwrap(URL(string: "orbit://currency"))))
    }

    func testFeatureRegistryRegistersOnlyOrbitCoreModulesAndHomeSlots() {
        let registry = FeatureRegistry()
        let publicIDs = Set(registry.moduleListFeatures.map(\.id))
        XCTAssertEqual(
            publicIDs,
            ["uttracker", "expense-assistant"]
        )
        let focusIDs = Set(registry.moduleListFeatures.filter { $0.homeSlot == .focus }.map(\.id))
        let gridIDs = Set(registry.moduleListFeatures.filter { $0.homeSlot == .grid }.map(\.id))
        XCTAssertEqual(focusIDs, ["uttracker", "expense-assistant"])
        XCTAssertTrue(gridIDs.isEmpty)
        XCTAssertTrue(registry.primaryTabFeatures.isEmpty)
        XCTAssertEqual(registry.hiddenFeatures.map(\.id), ["hidden-space"])
        XCTAssertEqual(registry.hiddenFeatures.first?.homeSlot, .hidden)
    }
}
