//
//  HomeView.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import SwiftUI
import Combine
import DeviceActivity
import FamilyControls
import ManagedSettings
import UIKit

struct HomeView: View {
    @EnvironmentObject var appSelectionStore: AppSelectionStore
    @EnvironmentObject var blockingManager: BlockingManager
    @EnvironmentObject var sessionManager: SessionManager
    @EnvironmentObject var purchaseManager: PurchaseManager
    @EnvironmentObject var studyScheduleManager: StudyScheduleManager
    @Environment(\.scenePhase) private var scenePhase

    #if DEBUG
    private var paywallBypass: Bool { false }
    #else
    private var paywallBypass: Bool { false }
    #endif

    private let privacyPolicyURL = URL(string: "https://sites.google.com/view/miedz-studios-privacy-policy/home")!
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    @State private var showingAppPicker = false
    @State private var showingPaywall = false
    @State private var showingProof = false
    @State private var showingScheduleSettings = false
    @State private var showingDurationPicker = false
    @State private var showingAppSelectionLockedAlert = false
    @State private var showingUnblockedConfetti = false
    @State private var showingUnblockedCongrats = false
    @AppStorage("focusDurationSeconds") private var focusDurationSeconds = 20 * 60
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = true
    @State private var secondsRemaining = 20 * 60
    @State private var timerRunning = false
    @State private var isCheckingSubscription = false
    @State private var isRequestingScreenTimePermission = false
    @State private var hasSyncedScreenTimePermission = false
    @State private var showingFreshInstallResetConfirmation = false
    @State private var isScheduleBlockingActive = false
    #if DEBUG
    @State private var showingDebugActions = false
    @State private var showingDebugUsageReport = false
    #endif

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundView

                ScrollView {
                    VStack(spacing: 12) {
                        headerSection
                        statusSection
                        timerSection
                        sessionSection
                        setupSection
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if showingUnblockedConfetti {
                    ConfettiBurstView()
                        .transition(.opacity)
                }
            }
//            .navigationTitle("Focus and Study")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    appMenu
                }
            }
            .sheet(isPresented: $showingAppPicker) {
                AppPickerView()
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
                    .environmentObject(purchaseManager)
            }
            .sheet(isPresented: $showingProof) {
                ProofCaptureView {
                    validateAndUnblock()
                    showingProof = false
                }
            }
            .sheet(isPresented: $showingScheduleSettings) {
                NavigationStack {
                    ScheduleSelectionView()
                        .padding()
                        .navigationTitle("Automatic Blocks")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") {
                                    showingScheduleSettings = false
                                }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingDurationPicker) {
                DurationPickerSheet(selectedSeconds: $focusDurationSeconds)
            }
            #if DEBUG
            .sheet(isPresented: $showingDebugActions) {
                debugActionsSheet
            }
            .sheet(isPresented: $showingDebugUsageReport) {
                HomeDebugUsageReportSheet(selection: appSelectionStore.selection)
            }
            #endif
            .alert("Focus Session Active", isPresented: $showingAppSelectionLockedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("App selection is only available after your focus session is completed.")
            }
            .alert("Your apps are now unblocked, well done!", isPresented: $showingUnblockedCongrats) {
                Button("OK", role: .cancel) {}
            }
            .alert("Reset Debug State?", isPresented: $showingFreshInstallResetConfirmation) {
                Button("Reset Everything", role: .destructive) {
                    Task {
                        await resetEverythingForFreshInstallDebug()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears onboarding, app selection, timer defaults, session state, local subscription flags, and attempts to revoke Screen Time permission. A real active App Store subscription may return on the next StoreKit refresh.")
            }
            .onReceive(timer) { _ in
                reconcilePersistedSession()
                enforceAutomaticSchedule()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }

                blockingManager.refreshAuthorizationStatus()

                Task {
                    await refreshSubscriptionStatus(reason: "scene became active")
                }

                reconcilePersistedSession()
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
            .onChange(of: focusDurationSeconds) { _, _ in
                guard !timerRunning, sessionManager.state != .awaitingProof else { return }
                secondsRemaining = focusDurationSeconds
            }
            .onChange(of: purchaseManager.isSubscribed) { _, _ in
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
            .onChange(of: blockingManager.isAuthorized) { _, _ in
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
            .onReceive(appSelectionStore.$selection) { _ in
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
            .onReceive(studyScheduleManager.$blocks) { _ in
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
            .task {
                reconcilePersistedSession()
                await syncScreenTimePermissionOnStartup()
                reconcilePersistedSession()
                syncAutomaticScheduleMonitoring()
                enforceAutomaticSchedule()
            }
        }
    }

    private var headerSection: some View {
        VStack(spacing: 6) {
            Image(systemName: timerRunning ? "hourglass" : "lock.app.dashed")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(statusColor)
                .frame(width: 46, height: 46)
                .background {
                    Circle()
                        .fill(statusColor.opacity(0.14))
                }

            VStack(spacing: 6) {
                Text("Study first. Scroll later.")
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)

                Text("Block distracting apps for a timed study session, then submit proof to unlock.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var backgroundView: some View {
        LinearGradient(
            colors: [
                statusColor.opacity(0.16),
                Color(.systemGroupedBackground),
                Color(.secondarySystemGroupedBackground)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var setupSection: some View {
        HStack(spacing: 10) {
            Button {
                Task {
                    await handleAppSelectionTap()
                }
            } label: {
                CompactSettingTile(
                    systemImage: "app.badge",
                    title: "Select Blocked Apps",
                    value: appSelectionSummary,
                    statusColor: hasAppSelection ? .green : .orange
                )
            }
            .buttonStyle(.plain)
            .disabled(isRequestingScreenTimePermission)
            .opacity(isAppSelectionLocked ? 0.55 : 1)

            Button {
                showingScheduleSettings = true
            } label: {
                CompactSettingTile(
                    systemImage: "calendar.badge.clock",
                    title: "Set Automatic Focus Periods",
                    value: automaticScheduleSummary,
                    statusColor: studyScheduleManager.enabledBlocks.isEmpty ? .orange : .green
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var timerSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(statusColor.opacity(0.16), lineWidth: 10)

                Circle()
                    .trim(from: 0, to: timerProgress)
                    .stroke(
                        statusColor,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                timerCircleContent
                    .padding(.horizontal, 18)
            }
            .frame(width: 178, height: 178)

            if !timerRunning && !isScheduleBlockingActive && sessionManager.state != .awaitingProof {
                HStack(spacing: 8) {
                    ForEach([25 * 60, 45 * 60, 60 * 60], id: \.self) { presetSeconds in
                        Button(presetTitle(for: presetSeconds)) {
                            focusDurationSeconds = presetSeconds
                        }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(focusDurationSeconds == presetSeconds ? .accentColor : .secondary)
                    }

                    Button {
                        showingDurationPicker = true
                    } label: {
                        Text("Custom")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityLabel("Custom study length")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(statusColor.opacity(0.28), lineWidth: 1)
        }
        .shadow(color: statusColor.opacity(0.12), radius: 18, x: 0, y: 10)
    }

    @ViewBuilder
    private var timerCircleContent: some View {
        if sessionManager.state == .awaitingProof {
            VStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.title.weight(.bold))
                    .foregroundStyle(statusColor)

                Text("Proof Required")
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.72)
                    .lineLimit(2)

                Text("Apps still blocked")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Proof required")
            .accessibilityValue("Apps still blocked")
        } else {
            VStack(spacing: 2) {
                Text(timerDisplayText)
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .accessibilityLabel(timerAccessibilityLabel)
                    .accessibilityValue(timerAccessibilityValue)

                Text(timerAccessibilityLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var sessionSection: some View {
        VStack(spacing: 10) {
            if sessionManager.state == .awaitingProof {
                Button {
                    showingProof = true
                } label: {
                    Label("Submit Proof", systemImage: "checkmark.seal")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(statusColor)

                Text("Proof is required before your selected apps are unblocked.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Button {
                    Task {
                        await startSessionOrShowPaywall()
                    }
                } label: {
                    Label(startSessionButtonTitle, systemImage: startSessionButtonIcon)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(statusColorCTAButton)
                .disabled(isStartButtonDisabled)
            }
        }
    }

    private var appMenu: some View {
        Menu {
            Button {
                Task {
                    await handleAppSelectionTap()
                }
            } label: {
                Label("Apps", systemImage: "app.badge")
                    .foregroundStyle(isAppSelectionLocked ? .secondary : .primary)
            }
            .disabled(isRequestingScreenTimePermission)

            Button {
                showingScheduleSettings = true
            } label: {
                Label("Automatic Blocks", systemImage: "calendar.badge.clock")
            }

            Button {
                showingPaywall = true
            } label: {
                Label(subscriptionMenuTitle, systemImage: purchaseManager.isSubscribed ? "checkmark.seal" : "lock")
            }

            Link(destination: privacyPolicyURL) {
                Label("Privacy Policy", systemImage: "hand.raised")
            }

            Link(destination: termsOfUseURL) {
                Label("Terms of Use", systemImage: "doc.text")
            }

            #if DEBUG
            Divider()

            Button {
                showingDebugActions = true
            } label: {
                Label("Debug", systemImage: "ladybug")
            }
            #endif
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("App menu")
    }

    #if DEBUG
    private var debugActionsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    debugStatusRow(
                        title: purchaseManager.isSubscribed ? "Subscribed" : "Not Subscribed",
                        systemImage: purchaseManager.isSubscribed ? "checkmark.seal" : "lock"
                    )

                    debugStatusRow(
                        title: blockingManager.isAuthorized ? "Screen Time Granted" : "Screen Time Missing",
                        systemImage: blockingManager.isAuthorized ? "shield.checkered" : "exclamationmark.shield"
                    )

                    Divider()
                        .padding(.vertical, 4)

                    debugActionButton(title: "Paywall", systemImage: "creditcard") {
                        dismissDebugActionsThen {
                            showingPaywall = true
                        }
                    }

                    debugActionButton(title: "Selected Apps Usage", systemImage: "chart.bar.doc.horizontal") {
                        dismissDebugActionsThen {
                            showingDebugUsageReport = true
                        }
                    }

                    debugActionButton(title: "Refresh Subscription", systemImage: "arrow.clockwise") {
                        Task {
                            await refreshSubscriptionStatus(reason: "debug button")
                        }
                    }

                    debugActionButton(title: "Reset Subscription", systemImage: "xmark.seal") {
                        purchaseManager.isSubscribed = false
                    }

                    debugActionButton(title: "Restart Onboarding", systemImage: "arrow.uturn.backward") {
                        UserDefaults.standard.set(-1, forKey: "debugOnboardingStartStep")
                        hasCompletedOnboarding = false
                    }

                    debugActionButton(title: "Reset Onboarding", systemImage: "arrow.counterclockwise") {
                        resetOnboardingForDebug()
                    }

                    debugActionButton(title: "Test Commit Screen", systemImage: "checkmark.circle") {
                        UserDefaults.standard.set(false, forKey: "onboardingCommittedToFocus")
                        UserDefaults.standard.set(5, forKey: "debugOnboardingStartStep")
                        hasCompletedOnboarding = false
                    }

                    debugActionButton(title: "Test Proof Success", systemImage: "checkmark.seal.fill") {
                        validateAndUnblock()
                    }

                    if blockingManager.isBlocking || timerRunning || sessionManager.state == .awaitingProof {
                        debugActionButton(title: "Emergency Unblock", systemImage: "lock.open", role: .destructive) {
                            stopAndUnblock()
                        }
                    }

                    debugActionButton(title: "Fresh Install Reset", systemImage: "trash", role: .destructive) {
                        dismissDebugActionsThen {
                            showingFreshInstallResetConfirmation = true
                        }
                    }
                }
                .padding()
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        showingDebugActions = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func dismissDebugActionsThen(_ action: @escaping () -> Void) {
        showingDebugActions = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            action()
        }
    }

    private func debugStatusRow(title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func debugActionButton(
        title: String,
        systemImage: String,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
    #endif

    private var statusSection: some View {
        HStack(spacing: 10) {
            Label {
                Text(statusText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            } icon: {
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
            }

            Spacer()

            if !purchaseManager.isSubscribed {
                Label("Subscription required", systemImage: "lock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(statusColor.opacity(0.12), in: Capsule())
        .overlay {
            Capsule()
                .stroke(statusColor.opacity(0.22), lineWidth: 1)
        }
    }

    private var startSessionButtonTitle: String {
        if isScheduleBlockingActive {
            return "Automatic Focus Active"
        }

        if timerRunning {
            return "Focus Session Running"
        }

        if isCheckingSubscription {
            return "Checking Subscription..."
        }

        if isRequestingScreenTimePermission {
            return "Requesting Screen Time Permission..."
        }

        if focusDurationSeconds == 0 {
            return "Select Study Length"
        }

        if !hasAppSelection {
            return "Select Apps to Block"
        }

        return "Start \(durationTitle) Focus"
    }

    private var startSessionButtonIcon: String {
        if isScheduleBlockingActive {
            return "calendar.badge.clock"
        }

        if timerRunning {
            return "hourglass"
        }

        if isCheckingSubscription || isRequestingScreenTimePermission {
            return "arrow.triangle.2.circlepath"
        }

        if focusDurationSeconds == 0 {
            return "timer"
        }

        if !hasAppSelection {
            return "app.badge"
        }

        return "play.fill"
    }

    private var isStartButtonDisabled: Bool {
        timerRunning ||
        isScheduleBlockingActive ||
        isCheckingSubscription ||
        isRequestingScreenTimePermission ||
        focusDurationSeconds == 0 ||
        !hasAppSelection
    }

    private var durationTitle: String {
        let hours = focusDurationSeconds / 3600
        let minutes = (focusDurationSeconds % 3600) / 60
        let seconds = focusDurationSeconds % 60

        switch (hours, minutes, seconds) {
        case (0, 0, let seconds):
            return "\(seconds) Second"
        case (0, let minutes, 0):
            return "\(minutes) Minute"
        case (let hours, 0, 0):
            return "\(hours) Hour"
        case (0, let minutes, let seconds):
            return "\(minutes) Minute \(seconds) Second"
        case (let hours, let minutes, 0):
            return "\(hours) Hour \(minutes) Minute"
        case (let hours, 0, let seconds):
            return "\(hours) Hour \(seconds) Second"
        default:
            return "\(hours) Hour \(minutes) Minute \(seconds) Second"
        }
    }

    private var timerDisplayText: String {
        formattedTime(displayedTimerSeconds)
    }

    private var displayedTimerSeconds: Int {
        if isScheduleBlockingActive {
            return secondsRemaining
        }

        return timerRunning ? secondsRemaining : focusDurationSeconds
    }

    private var timerProgress: CGFloat {
        if timerRunning {
            guard focusDurationSeconds > 0 else { return 0 }
            let completed = 1 - (CGFloat(secondsRemaining) / CGFloat(focusDurationSeconds))
            return min(max(completed, 0), 1)
        }

        if isScheduleBlockingActive, let activeBlock = studyScheduleManager.activeBlock(), activeBlock.durationSeconds > 0 {
            let remaining = CGFloat(secondsRemaining)
            let completed = 1 - (remaining / CGFloat(activeBlock.durationSeconds))
            return min(max(completed, 0), 1)
        }

        if sessionManager.state == .awaitingProof {
            return 1
        }

        return 0
    }

    private var timerAccessibilityLabel: String {
        if isScheduleBlockingActive {
            return "Automatic focus remaining"
        }

        return timerRunning ? "Time remaining" : "Study length"
    }

    private var timerAccessibilityValue: String {
        formattedAccessibilityTime(displayedTimerSeconds)
    }

    private var hasAppSelection: Bool {
        !appSelectionStore.selection.applicationTokens.isEmpty || !appSelectionStore.selection.categoryTokens.isEmpty
    }

    private var isAppSelectionLocked: Bool {
        timerRunning || isScheduleBlockingActive || sessionManager.state == .awaitingProof
    }

    private var appSelectionSummary: String {
        let appCount = appSelectionStore.selection.applicationTokens.count
        let categoryCount = appSelectionStore.selection.categoryTokens.count

        switch (appCount, categoryCount) {
        case (0, 0):
            return "None selected"
        case (let apps, 0):
            return apps == 1 ? "1 app" : "\(apps) apps"
        case (0, let categories):
            return categories == 1 ? "1 category" : "\(categories) categories"
        default:
            return "\(appCount) apps, \(categoryCount) categories"
        }
    }

    private var automaticScheduleSummary: String {
        if isScheduleBlockingActive {
            return "Active now"
        }

        let enabledCount = studyScheduleManager.enabledBlocks.count

        if enabledCount == 0 {
            return "Off"
        }

        if enabledCount == 1, let block = studyScheduleManager.enabledBlocks.first {
            return block.title
        }

        return "\(enabledCount) enabled"
    }

    private var canAutomaticScheduleBlock: Bool {
        purchaseManager.isSubscribed &&
        blockingManager.isAuthorized &&
        hasAppSelection &&
        sessionManager.state != .awaitingProof &&
        !timerRunning
    }

    private var scheduleSectionMessage: String {
        if !studyScheduleManager.hasSelectedSchedules {
            return "Optional. Automatic blocks only run when you are subscribed, authorized, and have selected apps."
        }

        if isScheduleBlockingActive {
            return "An automatic study block is active now."
        }

        return "Enabled time blocks run automatically, even when the app is closed."
    }

    private var subscriptionMenuTitle: String {
        purchaseManager.isSubscribed ? "Manage Subscription" : "Subscription"
    }

    private var statusColor: Color {
        if sessionManager.state == .awaitingProof {
            return .red
        }

        if timerRunning || isScheduleBlockingActive {
            return .accentColor
        }

        if blockingManager.isBlocking {
            return .red
        }

        return .secondary
    }
    
    private var statusColorCTAButton: Color {
        if statusColor == .secondary {
            return .green
        }
        
        return statusColor
    }

    private var statusText: String {
        if sessionManager.state == .awaitingProof {
            return "Proof required to unblock your apps."
        }

        if timerRunning {
            return "Focus running"
        }

        if isScheduleBlockingActive {
            return "Automatic block active"
        }

        return blockingManager.isBlocking ? "Blocking active" : "Blocking inactive"
    }

    private func presetTitle(for seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes >= 60 ? "\(minutes / 60)h" : "\(minutes)m"
    }

    private func formattedTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }

        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func formattedAccessibilityTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        return "\(hours) hours, \(minutes) minutes, \(seconds) seconds"
    }

    private func startSessionOrShowPaywall() async {
        guard focusDurationSeconds > 0 else {
            debugLog("Start session ignored because study length is zero")
            return
        }

        guard hasAppSelection else {
            debugLog("Start session ignored because no apps or categories are selected")
            notifyWarning()
            return
        }

        guard !timerRunning, !isCheckingSubscription else {
            debugLog("Start session ignored. timerRunning=\(timerRunning), isCheckingSubscription=\(isCheckingSubscription)")
            return
        }

        debugLog("Start session tapped. initial isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")

        guard await requestScreenTimePermission(reason: "start session tap") else {
            debugLog("Start session stopped because Screen Time permission was not granted")
            return
        }

        isCheckingSubscription = true
        await refreshSubscriptionStatus(reason: "start session tap")
        isCheckingSubscription = false
        debugLog("Start session entitlement refresh finished. isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")

        if purchaseManager.isSubscribed {
            debugLog("Starting focus session because subscription is active")
            startFocusSession()
        } else {
            notifyWarning()
            debugLog("Showing paywall because no active subscription was found")
            showingPaywall = true
        }
    }

    private func handleAppSelectionTap() async {
        guard !isAppSelectionLocked else {
            showingAppSelectionLockedAlert = true
            return
        }

        await showAppPickerIfAuthorized()
    }

    private func showAppPickerIfAuthorized() async {
        guard await requestScreenTimePermission(reason: "choose apps tap") else {
            debugLog("App picker not shown because Screen Time permission was not granted")
            return
        }

        showingAppPicker = true
    }

    private func requestScreenTimePermission(reason: String) async -> Bool {
        blockingManager.refreshAuthorizationStatus()

        guard !blockingManager.isAuthorized else {
            debugLog("Screen Time permission already granted. reason=\(reason)")
            return true
        }

        guard !isRequestingScreenTimePermission else {
            debugLog("Screen Time permission request already in progress. reason=\(reason)")
            return false
        }

        debugLog("Requesting Screen Time permission. reason=\(reason)")
        isRequestingScreenTimePermission = true
        let isAuthorized = await blockingManager.requestAuthorization()
        isRequestingScreenTimePermission = false
        debugLog("Screen Time permission request finished. reason=\(reason), isAuthorized=\(isAuthorized)")
        return isAuthorized
    }

    private func syncScreenTimePermissionOnStartup() async {
        guard !hasSyncedScreenTimePermission else { return }

        hasSyncedScreenTimePermission = true
        debugLog("Syncing Screen Time permission on startup")
        _ = await requestScreenTimePermission(reason: "startup sync")
    }

    private func refreshSubscriptionStatus(reason: String) async {
        debugLog("Refreshing subscription status. reason=\(reason), before isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")
        await purchaseManager.refreshEntitlements()
        debugLog("Finished subscription status refresh. reason=\(reason), after isSubscribed=\(purchaseManager.isSubscribed), activeProductID=\(purchaseManager.activeProductID ?? "nil")")
    }

    private func reconcilePersistedSession() {
        if sessionManager.reconcileExpiredSession() {
            FocusLiveActivityManager.shared.promptForStudyProof()
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }

        switch sessionManager.state {
        case .running:
            timerRunning = true
            secondsRemaining = sessionManager.timeRemaining()
            isScheduleBlockingActive = false
            if blockingManager.isAuthorized && hasAppSelection && !blockingManager.isBlocking {
                blockingManager.block(selection: appSelectionStore.selection)
            }
        case .awaitingProof:
            timerRunning = false
            secondsRemaining = 0
            isScheduleBlockingActive = false
            if blockingManager.isAuthorized && hasAppSelection && !blockingManager.isBlocking {
                blockingManager.block(selection: appSelectionStore.selection)
            }
        case .idle, .unblocked:
            timerRunning = false
            secondsRemaining = focusDurationSeconds
        }
    }

    private func startFocusSession() {
        debugLog("Focus session starting for \(focusDurationSeconds) seconds")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isScheduleBlockingActive = false
        sessionManager.start(durationSeconds: focusDurationSeconds)
        secondsRemaining = sessionManager.timeRemaining()
        timerRunning = true
        blockingManager.block(selection: appSelectionStore.selection)
        FocusLiveActivityManager.shared.startManualFocus(durationSeconds: focusDurationSeconds)
    }

    private func completeFocusSession() {
        timerRunning = false
        sessionManager.complete()
        FocusLiveActivityManager.shared.promptForStudyProof()
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func stopAndUnblock() {
        timerRunning = false
        isScheduleBlockingActive = false
        secondsRemaining = focusDurationSeconds
        blockingManager.unblock()
        sessionManager.unblock()
        FocusLiveActivityManager.shared.endFocusActivity()
    }

    private func validateAndUnblock() {
        debugLog("Proof accepted. Unblocking apps")
        isScheduleBlockingActive = false
        blockingManager.unblock()
        sessionManager.unblock()
        FocusLiveActivityManager.shared.endFocusActivity()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        showUnblockedFeedback()
    }

    private func showUnblockedFeedback() {
        showingUnblockedCongrats = false

        withAnimation(.easeOut(duration: 0.2)) {
            showingUnblockedConfetti = true
        }

        Task {
            try? await Task.sleep(for: .seconds(2.35))
            showingUnblockedCongrats = true

            try? await Task.sleep(for: .seconds(0.45))

            withAnimation(.easeOut(duration: 0.4)) {
                showingUnblockedConfetti = false
            }
        }
    }

    private func notifyWarning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func resetEverythingForFreshInstallDebug() async {
        debugLog("Starting fresh install debug reset")

        showingAppPicker = false
        showingPaywall = false
        showingProof = false
        showingUnblockedConfetti = false
        showingUnblockedCongrats = false
        isCheckingSubscription = false
        isRequestingScreenTimePermission = false
        hasSyncedScreenTimePermission = false
        timerRunning = false

        focusDurationSeconds = 20 * 60
        secondsRemaining = focusDurationSeconds
        hasCompletedOnboarding = false
        resetOnboardingPersonalization()

        appSelectionStore.resetSelection()
        studyScheduleManager.reset()
        sessionManager.reset()
        purchaseManager.resetLocalPurchaseStateForDebug()
        await blockingManager.resetForFreshInstall()

        UserDefaults.standard.set(20 * 60, forKey: "focusDurationSeconds")

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        debugLog("Fresh install debug reset finished")
    }

    private func resetOnboardingPersonalization() {
        let onboardingKeys = [
            "onboardingFirstName",
            "onboardingStudyGoal",
            "onboardingBiggestDistraction",
            "onboardingReferralSource",
            "onboardingCommittedToFocus",
            "lastVersionPromptedForOnboardingReview",
            "debugOnboardingStartStep"
        ]

        for key in onboardingKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func resetOnboardingForDebug() {
        resetOnboardingPersonalization()
        focusDurationSeconds = 25 * 60
        UserDefaults.standard.set(25 * 60, forKey: "focusDurationSeconds")
        UserDefaults.standard.set(-1, forKey: "debugOnboardingStartStep")
        hasCompletedOnboarding = false
    }

    private func syncAutomaticScheduleMonitoring() {
        studyScheduleManager.syncMonitoring(
            isSubscribed: purchaseManager.isSubscribed,
            isAuthorized: blockingManager.isAuthorized,
            selection: appSelectionStore.selection
        )
    }

    private func enforceAutomaticSchedule() {
        let shouldBlock = studyScheduleManager.isActive() && canAutomaticScheduleBlock
        let activeScheduleRemaining = studyScheduleManager.activeBlockTimeRemaining() ?? 0

        if shouldBlock && !isScheduleBlockingActive {
            debugLog("Starting automatic schedule block")
            isScheduleBlockingActive = true
            secondsRemaining = activeScheduleRemaining
            blockingManager.block(selection: appSelectionStore.selection)
            if let activeBlock = studyScheduleManager.activeBlock() {
                FocusLiveActivityManager.shared.startAutomaticFocus(block: activeBlock, remainingSeconds: activeScheduleRemaining)
            }
            return
        }

        if shouldBlock && isScheduleBlockingActive {
            secondsRemaining = activeScheduleRemaining
            return
        }

        if !shouldBlock && isScheduleBlockingActive {
            debugLog("Ending automatic schedule block")
            isScheduleBlockingActive = false
            secondsRemaining = focusDurationSeconds
            blockingManager.unblock()
            FocusLiveActivityManager.shared.endFocusActivity()
        }
    }
}

private struct CompactSettingTile: View {
    let systemImage: String
    let title: String
    let value: String
    let statusColor: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(statusColor)
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(statusColor.opacity(0.14))
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(value)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
        }
        .padding(10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(.white.opacity(0.35), lineWidth: 1)
        }
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity)
    }
}

private struct DurationPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedSeconds: Int

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                StudyTimeDisplay(
                    selectedSeconds: $selectedSeconds,
                    remainingSeconds: selectedSeconds,
                    isSelecting: true
                )

                HStack(spacing: 8) {
                    ForEach([25 * 60, 45 * 60, 60 * 60], id: \.self) { presetSeconds in
                        Button(presetTitle(for: presetSeconds)) {
                            selectedSeconds = presetSeconds
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                Spacer()
            }
            .padding()
            .navigationTitle("Study Length")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func presetTitle(for seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes >= 60 ? "\(minutes / 60)h" : "\(minutes)m"
    }
}

struct AppSelectionButtonLabel: View {
    let applicationTokens: [ApplicationToken]
    let categoryTokens: [ActivityCategoryToken]
    let hasSelection: Bool

    private var previewApplicationTokens: [ApplicationToken] {
        Array(applicationTokens.prefix(3))
    }

    private var previewCategoryTokens: [ActivityCategoryToken] {
        let remainingSlots = max(0, 3 - previewApplicationTokens.count)
        return Array(categoryTokens.prefix(remainingSlots))
    }

    private var selectionCount: Int {
        applicationTokens.count + categoryTokens.count
    }

    var body: some View {
        HStack(spacing: 8) {
            if hasSelection {
                HStack(spacing: -6) {
                    ForEach(previewApplicationTokens, id: \.self) { token in
                        SelectionTokenIcon {
                            Label(token)
                        }
                    }

                    ForEach(previewCategoryTokens, id: \.self) { token in
                        SelectionTokenIcon {
                            Label(token)
                        }
                    }

                    if selectionCount > 3 {
                        Text("...")
                            .font(.headline)
                            .frame(width: 28, height: 28)
                            .background(.background)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            Text(hasSelection ? "Edit App Selection" : "Choose Apps to Block")
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct SelectionTokenIcon<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .labelStyle(.iconOnly)
            .frame(width: 28, height: 28)
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct StudyTimeDisplay: View {
    @Binding var selectedSeconds: Int
    let remainingSeconds: Int
    let isSelecting: Bool
    let textColor: Color
    let unitColor: Color
    let accentColor: Color
    let surfaceColor: Color
    let strokeColor: Color

    init(
        selectedSeconds: Binding<Int>,
        remainingSeconds: Int,
        isSelecting: Bool,
        textColor: Color = .primary,
        unitColor: Color = .secondary,
        accentColor: Color = .accentColor,
        surfaceColor: Color = Color(.secondarySystemGroupedBackground),
        strokeColor: Color = Color.secondary.opacity(0.18)
    ) {
        self._selectedSeconds = selectedSeconds
        self.remainingSeconds = remainingSeconds
        self.isSelecting = isSelecting
        self.textColor = textColor
        self.unitColor = unitColor
        self.accentColor = accentColor
        self.surfaceColor = surfaceColor
        self.strokeColor = strokeColor
    }

    private let hourRange = 0...12
    private let minuteRange = 0...59
    private let secondRange = 0...59

    var body: some View {
        Group {
            if isSelecting {
                wheelPicker
            } else {
                countdownDisplay
            }
        }
        .frame(height: isSelecting ? 166 : 150)
    }

    private var wheelPicker: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(surfaceColor)

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accentColor.opacity(0.13))
                .frame(height: 44)
                .padding(.horizontal, 12)

            HStack(spacing: 0) {
                Picker("Hours", selection: hoursBinding) {
                    ForEach(Array(hourRange), id: \.self) { hour in
                        Text("\(hour)")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(textColor)
                            .tag(hour)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 58, height: 150)
                .clipped()

                Text("h")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(unitColor)
                    .frame(width: 24, alignment: .leading)

                Picker("Minutes", selection: minutesBinding) {
                    ForEach(Array(minuteRange), id: \.self) { minute in
                        Text("\(minute)")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(textColor)
                            .tag(minute)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 58, height: 150)
                .clipped()

                Text("m")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(unitColor)
                    .frame(width: 24, alignment: .leading)

                Picker("Seconds", selection: secondsBinding) {
                    ForEach(Array(secondRange), id: \.self) { second in
                        Text("\(second)")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(textColor)
                            .tag(second)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 58, height: 150)
                .clipped()

                Text("s")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(unitColor)
                    .frame(width: 20, alignment: .leading)
            }
            .tint(accentColor)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(strokeColor, lineWidth: 1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Study length")
        .accessibilityValue(accessibilityValue)
    }

    private var countdownDisplay: some View {
        Text(formattedTime(remainingSeconds))
            .font(.system(size: 56, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Time remaining")
            .accessibilityValue(formattedAccessibilityTime(remainingSeconds))
    }

    private var hoursBinding: Binding<Int> {
        Binding(
            get: { selectedSeconds / 3600 },
            set: { newHours in
                selectedSeconds = (newHours * 3600) + (selectedSeconds % 3600)
            }
        )
    }

    private var minutesBinding: Binding<Int> {
        Binding(
            get: { (selectedSeconds % 3600) / 60 },
            set: { newMinutes in
                let hours = selectedSeconds / 3600
                let seconds = selectedSeconds % 60
                selectedSeconds = (hours * 3600) + (newMinutes * 60) + seconds
            }
        )
    }

    private var secondsBinding: Binding<Int> {
        Binding(
            get: { selectedSeconds % 60 },
            set: { newSeconds in
                selectedSeconds = ((selectedSeconds / 60) * 60) + newSeconds
            }
        )
    }

    private var accessibilityValue: String {
        formattedAccessibilityTime(selectedSeconds)
    }

    private func formattedTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }

        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func formattedAccessibilityTime(_ totalSeconds: Int) -> String {
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        return "\(hours) hours, \(minutes) minutes, \(seconds) seconds"
    }
}

private struct ConfettiBurstView: View {
    @State private var animationPhase = 0

    private let colors: [Color] = [
        .red,
        .blue,
        .green,
        .yellow,
        .orange,
        .purple,
        .pink,
        .mint,
        .cyan
    ]
    private let pieceCount = 110

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<pieceCount, id: \.self) { index in
                    confettiPiece(for: index)
                        .foregroundStyle(colors[index % colors.count])
                        .frame(width: pieceSize(for: index).width, height: pieceSize(for: index).height)
                        .scaleEffect(animationPhase == 0 ? 0.25 : scale(for: index))
                        .rotationEffect(.degrees(Double(rotation(for: index))))
                        .offset(
                            x: horizontalOffset(for: index, width: geometry.size.width),
                            y: verticalOffset(for: index, height: geometry.size.height)
                        )
                        .opacity(animationPhase == 2 ? 0 : 1)
                        .animation(
                            phaseAnimation(for: index),
                            value: animationPhase
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .position(x: geometry.size.width / 2, y: geometry.size.height * 0.72)
        }
        .allowsHitTesting(false)
        .onAppear {
            animationPhase = 0

            withAnimation {
                animationPhase = 1
            }

            Task {
                try? await Task.sleep(for: .seconds(0.48))

                withAnimation {
                    animationPhase = 2
                }
            }
        }
    }

    @ViewBuilder
    private func confettiPiece(for index: Int) -> some View {
        switch index % 5 {
        case 0:
            Circle()
        case 1:
            Capsule()
        case 2:
            Triangle()
        case 3:
            SparkleDiamond()
        default:
            RoundedRectangle(cornerRadius: 2)
        }
    }

    private func pieceSize(for index: Int) -> CGSize {
        switch index % 5 {
        case 0:
            let side = CGFloat(8 + ((index * 3) % 8))
            return CGSize(width: side, height: side)
        case 1:
            return CGSize(width: CGFloat(8 + ((index * 5) % 10)), height: CGFloat(16 + ((index * 7) % 12)))
        case 2:
            let side = CGFloat(12 + ((index * 4) % 9))
            return CGSize(width: side, height: side)
        case 3:
            let side = CGFloat(10 + ((index * 6) % 10))
            return CGSize(width: side, height: side)
        default:
            return CGSize(width: CGFloat(7 + ((index * 2) % 8)), height: CGFloat(14 + ((index * 5) % 14)))
        }
    }

    private func horizontalOffset(for index: Int, width: CGFloat) -> CGFloat {
        switch animationPhase {
        case 0:
            return CGFloat(((index * 29) % 76) - 38)
        case 1:
            let spread = width * 0.62
            let position = CGFloat((index * 37) % 100) / 100
            let wave = sin(Double(index) * 0.72) * 26
            return ((position - 0.5) * spread) + wave
        default:
            let spread = width * 1.12
            let position = CGFloat((index * 37) % 100) / 100
            let wave = sin(Double(index) * 0.72) * 48
            return ((position - 0.5) * spread) + wave
        }
    }

    private func verticalOffset(for index: Int, height: CGFloat) -> CGFloat {
        switch animationPhase {
        case 0:
            return CGFloat((index * 11) % 34)
        case 1:
            let launchHeight = height * 0.52
            return -launchHeight - CGFloat((index * 17) % 130)
        default:
            let fallDistance = height * 0.42
            return fallDistance + CGFloat((index * 19) % 230)
        }
    }

    private func rotation(for index: Int) -> Int {
        switch animationPhase {
        case 0:
            return (index * 31) % 180
        case 1:
            return ((index * 61) % 360) + 180
        default:
            return ((index * 83) % 720) + 540
        }
    }

    private func scale(for index: Int) -> CGFloat {
        0.85 + (CGFloat((index * 11) % 40) / 100)
    }

    private func phaseAnimation(for index: Int) -> Animation {
        switch animationPhase {
        case 1:
            return .easeOut(duration: 0.4 + (Double((index * 7) % 18) / 100))
                .delay(Double(index % 12) * 0.012)
        case 2:
            return .easeIn(duration: 1.65 + (Double((index * 17) % 60) / 100))
                .delay(Double(index % 10) * 0.02)
        default:
            return .easeOut(duration: 0.2)
        }
    }
}

#if DEBUG
private struct HomeDebugUsageReportSheet: View {
    let selection: FamilyActivitySelection
    @Environment(\.dismiss) private var dismiss

    private var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Selected Apps Usage")
                            .font(.title2.weight(.bold))

                        Text("This renders the same last 30 days Screen Time report shown in onboarding.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HomeDebugUsageRow(title: "Applications", value: "\(selection.applicationTokens.count)")
                        HomeDebugUsageRow(title: "Categories", value: "\(selection.categoryTokens.count)")
                        HomeDebugUsageRow(title: "Web domains", value: "\(selection.webDomainTokens.count)")
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
                    }

                    if hasSelection {
                        HomeDebugSelectedAppsLast30DaysReportView(selection: selection)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "app.badge")
                                .font(.system(size: 36, weight: .semibold))
                                .foregroundStyle(.orange)

                            Text("No apps selected")
                                .font(.headline)

                            Text("Select apps or categories before opening this report.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    Text("The total is calculated inside the Device Activity Report extension. Watch the Xcode console for [FocusReportExtension] selectedAppsLast30Days totalDurationSeconds when this report renders.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Usage Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct HomeDebugUsageRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .font(.body.weight(.semibold))
        }
        .font(.subheadline)
    }
}

private struct HomeDebugSelectedAppsLast30DaysReportView: View {
    let selection: FamilyActivitySelection

    private var filter: DeviceActivityFilter {
        let calendar = Calendar.current
        let end = Date()
        let start = calendar.date(byAdding: .day, value: -30, to: end) ?? end

        return DeviceActivityFilter(
            segment: .daily(during: DateInterval(start: start, end: end)),
            users: .all,
            devices: .init([.iPhone, .iPad]),
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens
        )
    }

    private var reportRefreshID: Int {
        guard let data = try? JSONEncoder().encode(selection) else {
            return selection.applicationTokens.count ^ selection.categoryTokens.count ^ selection.webDomainTokens.count
        }

        return data.hashValue
    }

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                Image(systemName: "hourglass")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.blue)

                Text("Loading Screen Time report")
                    .font(.headline)

                Text("If this stays here, the Device Activity Report extension is not returning a rendered value for the current selected tokens.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()

            DeviceActivityReport(.selectedAppsLast30Days, filter: filter)
                .id(reportRefreshID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        }
    }
}
#endif

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct SparkleDiamond: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private func debugLog(_ message: String) {
    #if DEBUG
    print("[HomeView] \(message)")
    #endif
}

#Preview {
    HomeView()
        .environmentObject(AppSelectionStore())
        .environmentObject(BlockingManager())
        .environmentObject(SessionManager())
        .environmentObject(PurchaseManager())
        .environmentObject(StudyScheduleManager())
}
