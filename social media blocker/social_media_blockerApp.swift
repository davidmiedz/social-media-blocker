//
//  social_media_blockerApp.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import SwiftUI

@main
struct social_media_blockerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var appSelectionStore = AppSelectionStore()
    @StateObject private var blockingManager = BlockingManager()
    @StateObject private var sessionManager = SessionManager()
    @StateObject private var purchaseManager = PurchaseManager()
    @StateObject private var studyScheduleManager = StudyScheduleManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appSelectionStore)
                .environmentObject(blockingManager)
                .environmentObject(sessionManager)
                .environmentObject(purchaseManager)
                .environmentObject(studyScheduleManager)
                .task {
                    #if DEBUG
                    print("[App] Startup purchase task began")
                    #endif
                    blockingManager.refreshAuthorizationStatus()
                    purchaseManager.startTransactionListener()
                    await purchaseManager.load(productIDs: PurchaseManager.subscriptionProductIDs)
                    #if DEBUG
                    print("[App] Startup product load finished. isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")
                    #endif
                    await purchaseManager.refreshEntitlements()
                    syncAutomaticScheduleMonitoring()
                    #if DEBUG
                    print("[App] Startup entitlement refresh finished. isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")
                    #endif
                }
                .onChange(of: purchaseManager.isSubscribed) { _, _ in
                    syncAutomaticScheduleMonitoring()
                }
                .onChange(of: blockingManager.isAuthorized) { _, _ in
                    syncAutomaticScheduleMonitoring()
                }
                .onReceive(appSelectionStore.$selection) { _ in
                    syncAutomaticScheduleMonitoring()
                }
                .onReceive(studyScheduleManager.$blocks) { _ in
                    syncAutomaticScheduleMonitoring()
                }
        }
    }

    private func syncAutomaticScheduleMonitoring() {
        studyScheduleManager.syncMonitoring(
            isSubscribed: purchaseManager.isSubscribed,
            isAuthorized: blockingManager.isAuthorized,
            selection: appSelectionStore.selection
        )
    }
}
