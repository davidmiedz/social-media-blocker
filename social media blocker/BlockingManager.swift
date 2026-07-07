//
//  BlockingManager.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import Foundation
import Combine
import FamilyControls
import ManagedSettings

@MainActor
final class BlockingManager: ObservableObject {
    @Published var isAuthorized = false
    @Published var isBlocking = false

    private let store = ManagedSettingsStore()

    func refreshAuthorizationStatus() {
        isAuthorized = AuthorizationCenter.shared.authorizationStatus == .approved
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            refreshAuthorizationStatus()
            print("Screen Time authorization \(isAuthorized ? "granted" : "not granted")")
            return isAuthorized
        } catch {
            isAuthorized = false
            print("Authorization failed: \(error)")
            return false
        }
    }

    func block(selection: FamilyActivitySelection) {
        guard isAuthorized else {
            print("Blocking not enabled because Screen Time authorization is missing")
            return
        }

        store.shield.applications = selection.applicationTokens
        store.shield.applicationCategories = ShieldSettings.ActivityCategoryPolicy.specific(selection.categoryTokens)

        isBlocking = true
        print("Blocking enabled")
    }

    func unblock() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil

        isBlocking = false
        print("Blocking disabled")
    }

    func resetForFreshInstall() async {
        unblock()

        await withCheckedContinuation { continuation in
            AuthorizationCenter.shared.revokeAuthorization { result in
                switch result {
                case .success:
                    print("Screen Time authorization revoked")
                case .failure(let error):
                    print("Failed to revoke Screen Time authorization: \(error)")
                }

                continuation.resume()
            }
        }

        refreshAuthorizationStatus()
    }
}
