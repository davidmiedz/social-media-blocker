//
//  DeviceActivityMonitorExtension.swift
//  StudyBlockMonitorExtension
//
//  Created by David Miedzybrodzki on 12/06/2026.
//

import DeviceActivity
import FamilyControls
import ManagedSettings
import Foundation

class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let store = ManagedSettingsStore()

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)

        guard SharedExtensionStorage.isSubscriptionCachedActive else {
            clearShields()
            debugLog("Ignoring scheduled block because cached subscription is inactive")
            return
        }

        guard let selection = SharedExtensionStorage.loadFamilyActivitySelection(), selection.hasBlockedItems else {
            clearShields()
            debugLog("Ignoring scheduled block because no app selection is saved")
            return
        }

        store.shield.applications = selection.applicationTokens
        store.shield.applicationCategories = ShieldSettings.ActivityCategoryPolicy.specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens

        debugLog("Automatic scheduled block started for \(activity.rawValue)")
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        clearShields()
        debugLog("Automatic scheduled block ended for \(activity.rawValue)")
    }

    private func clearShields() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
    }
}

private extension FamilyActivitySelection {
    var hasBlockedItems: Bool {
        !applicationTokens.isEmpty || !categoryTokens.isEmpty || !webDomainTokens.isEmpty
    }
}

private enum SharedExtensionStorage {
    static let appGroupID = "group.com.david.socialmediablocker"
    static let familyActivitySelectionKey = "familyActivitySelection"
    static let cachedSubscriptionActiveKey = "cachedSubscriptionActive"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static var isSubscriptionCachedActive: Bool {
        defaults?.bool(forKey: cachedSubscriptionActiveKey) ?? false
    }

    static func loadFamilyActivitySelection() -> FamilyActivitySelection? {
        guard let data = defaults?.data(forKey: familyActivitySelectionKey) else { return nil }

        do {
            return try JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        } catch {
            debugLog("Failed to decode family activity selection: \(error)")
            return nil
        }
    }
}

private func debugLog(_ message: String) {
    #if DEBUG
    print("[StudyBlockMonitorExtension] \(message)")
    #endif
}
