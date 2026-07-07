import SwiftUI
import FamilyControls
import ManagedSettings

struct OnboardingView: View {
    @EnvironmentObject var appSelectionStore: AppSelectionStore
    @EnvironmentObject var blockingManager: BlockingManager
    @EnvironmentObject var purchaseManager: PurchaseManager
    @EnvironmentObject var studyScheduleManager: StudyScheduleManager

    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("focusDurationSeconds") private var focusDurationSeconds = 20 * 60
    @AppStorage("onboardingFirstName") private var firstName = ""
    @AppStorage("onboardingStudyGoal") private var studyGoal = ""
    @AppStorage("onboardingBiggestDistraction") private var biggestDistraction = ""
    @AppStorage("onboardingCommittedToFocus") private var committedToFocus = false

    @State private var step = 0
    @State private var showingAppPicker = false
    @State private var showingPaywall = false
    @State private var isRequestingScreenTimePermission = false
    @State private var isStepVisible = false

    private let stepCount = 13
    private let studyGoalOptions = ["Finish homework", "Revise for exams", "Write essays", "Practice questions", "Read textbooks", "Build a study habit"]
    private let distractionOptions = ["Social media", "YouTube / video", "Messaging", "Games", "Browsing", "Everything at once"]

    private var hasAppSelection: Bool {
        !appSelectionStore.selection.applicationTokens.isEmpty || !appSelectionStore.selection.categoryTokens.isEmpty
    }

    private var trimmedFirstName: String {
        firstName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayName: String {
        trimmedFirstName.isEmpty ? "you" : trimmedFirstName
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                progressView

                Spacer(minLength: 8)

                currentStep
                    .frame(maxWidth: .infinity)
                    .opacity(isStepVisible ? 1 : 0)
                    .offset(y: isStepVisible ? 0 : 12)
                    .animation(.easeOut(duration: 0.45), value: isStepVisible)

                Spacer(minLength: 8)

                primaryControls
            }
            .padding()
            .navigationTitle("Get Set Up")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingAppPicker) {
                AppPickerView()
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
                    .environmentObject(purchaseManager)
            }
            .task {
                blockingManager.refreshAuthorizationStatus()
                showCurrentStep()
            }
            .onChange(of: purchaseManager.isSubscribed) { _, isSubscribed in
                if isSubscribed && step == 11 {
                    advanceToStep(12)
                }
            }
            .onChange(of: step) { _, _ in
                showCurrentStep()
            }
        }
    }

    private var progressView: some View {
        HStack(spacing: 6) {
            ForEach(0..<stepCount, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(height: 4)
            }
        }
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(step + 1) of \(stepCount)")
    }

    @ViewBuilder
    private var currentStep: some View {
        switch step {
        case 0:
            OnboardingMessageView(
                systemImage: "lock.shield",
                title: "Block distractions until real work is done",
                message: "Pick the apps that pull you away, set a study timer, then unlock only after proof is accepted."
            )
        case 1:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "person.crop.circle",
                    title: "Make this yours",
                    message: "What should we call you while you build better study sessions?"
                )

                TextField("First name", text: $firstName)
                    .textContentType(.givenName)
                    .submitLabel(.done)
                    .font(.title3.weight(.semibold))
                    .padding(14)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        case 2:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "target",
                    title: "What are you studying for?",
                    message: "Choosing a goal makes every block feel attached to something concrete."
                )

                OptionGrid(options: studyGoalOptions, selection: $studyGoal)
            }
        case 3:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "bolt.slash",
                    title: "What pulls you away most?",
                    message: "We will use this to make setup feel focused instead of generic."
                )

                OptionGrid(options: distractionOptions, selection: $biggestDistraction)
            }
        case 4:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "hand.raised.fill",
                    title: "Commit to one protected session",
                    message: "A short commitment now makes the block feel intentional when distractions show up."
                )

                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        committedToFocus.toggle()
                    }
                } label: {
                    Label(
                        committedToFocus ? "Committed to Focus" : "I want to protect my study time",
                        systemImage: committedToFocus ? "checkmark.seal.fill" : "seal"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(committedToFocus ? .green : .accentColor)
            }
        case 5:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "list.bullet.clipboard",
                    title: "Here is the plan, \(displayName)",
                    message: "Choose apps, start a session, stay blocked when time ends, then take a proof photo to unlock."
                )

                VStack(alignment: .leading, spacing: 10) {
                    OnboardingStepRow(number: 1, text: "Choose distracting apps")
                    OnboardingStepRow(number: 2, text: "Set a study timer")
                    OnboardingStepRow(number: 3, text: "Submit proof when finished")
                    OnboardingStepRow(number: 4, text: "Get your apps back")
                }
            }
        case 6:
            OnboardingMessageView(
                systemImage: "camera.viewfinder",
                title: "Proof makes the block stronger",
                message: "Your apps do not unlock just because time passed. They unlock when you show notes, answers, textbook work, or a worksheet."
            )
        case 7:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "hourglass.badge.plus",
                    title: "Enable Screen Time blocking",
                    message: "Screen Time permission lets the app block only the apps and categories you choose during focus sessions."
                )

                PermissionStatusPill(isAuthorized: blockingManager.isAuthorized)
            }
        case 8:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "app.badge",
                    title: "Block the right distractions",
                    message: biggestDistraction.isEmpty ? "Pick individual apps or whole categories. You can edit this anytime." : "Start with \(biggestDistraction.lowercased()), then add anything else that gets in the way."
                )

                Button {
                    Task { await showAppPickerIfAuthorized() }
                } label: {
                    AppSelectionButtonLabel(
                        applicationTokens: Array(appSelectionStore.selection.applicationTokens),
                        categoryTokens: Array(appSelectionStore.selection.categoryTokens),
                        hasSelection: hasAppSelection
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(isRequestingScreenTimePermission)
            }
        case 9:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "timer",
                    title: "Set your first \(studyGoal.isEmpty ? "study" : studyGoal.lowercased()) goal",
                    message: "Start with a short session. Twenty minutes is selected by default."
                )

                StudyTimeDisplay(
                    selectedSeconds: $focusDurationSeconds,
                    remainingSeconds: focusDurationSeconds,
                    isSelecting: true
                )

                HStack(spacing: 8) {
                    ForEach([20 * 60, 30 * 60, 45 * 60, 60 * 60], id: \.self) { seconds in
                        Button(presetTitle(for: seconds)) {
                            focusDurationSeconds = seconds
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .font(.footnote)
                    }
                }
            }
        case 10:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "calendar.badge.clock",
                    title: "Add automatic study blocks",
                    message: "Pick recurring times when blocking should turn on automatically. You can change these later."
                )

                ScheduleSelectionView()
            }
        case 11:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "sparkles.rectangle.stack",
                    title: "Unlock Focus Pro",
                    message: "Focus Pro gives \(displayName) proof-based unblocking, unlimited sessions, app and category blocking, and restore support."
                )

                if purchaseManager.isSubscribed {
                    Label("Subscription active", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    Button("View Subscription") {
                        showingPaywall = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                Button("Restore Purchases") {
                    Task { await purchaseManager.restore() }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(purchaseManager.isPurchasing)
            }
        default:
            VStack(spacing: 18) {
                OnboardingMessageView(
                    systemImage: "checkmark.circle.fill",
                    title: "Ready for your first session",
                    message: "Your apps, timer, and proof flow are set up."
                )

                VStack(alignment: .leading, spacing: 10) {
                    SetupSummaryRow(isComplete: !trimmedFirstName.isEmpty, text: trimmedFirstName.isEmpty ? "Name skipped" : "Name saved")
                    SetupSummaryRow(isComplete: !studyGoal.isEmpty, text: studyGoal.isEmpty ? "Study goal skipped" : studyGoal)
                    SetupSummaryRow(isComplete: !biggestDistraction.isEmpty, text: biggestDistraction.isEmpty ? "Distraction skipped" : biggestDistraction)
                    SetupSummaryRow(isComplete: committedToFocus, text: "Focus commitment")
                    SetupSummaryRow(isComplete: blockingManager.isAuthorized, text: "Screen Time enabled")
                    SetupSummaryRow(isComplete: hasAppSelection, text: "Apps selected")
                    SetupSummaryRow(isComplete: focusDurationSeconds > 0, text: "Timer set")
                    SetupSummaryRow(isComplete: true, text: studyScheduleManager.hasSelectedSchedules ? "Automatic blocks selected" : "No automatic blocks selected")
                    SetupSummaryRow(isComplete: purchaseManager.isSubscribed, text: "Subscription active")
                }
            }
        }
    }

    private var primaryControls: some View {
        VStack(spacing: 10) {
            Button(primaryButtonTitle) {
                Task { await handlePrimaryAction() }
            }
            .buttonStyle(OnboardingPrimaryButtonStyle())
            .disabled(isPrimaryButtonDisabled)
            .frame(maxWidth: .infinity)

            if step > 0 && step < stepCount - 1 {
                Button("Back") {
                    advanceToStep(step - 1)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private var primaryButtonTitle: String {
        switch step {
        case 1:
            return trimmedFirstName.isEmpty ? "Continue" : "Continue as \(trimmedFirstName)"
        case 2:
            return studyGoal.isEmpty ? "Choose a Goal" : "Continue"
        case 3:
            return biggestDistraction.isEmpty ? "Choose a Distraction" : "Continue"
        case 4:
            return committedToFocus ? "Continue" : "Tap the Commitment"
        case 7:
            return blockingManager.isAuthorized ? "Continue" : "Enable Screen Time Blocking"
        case 8:
            return hasAppSelection ? "Continue" : "Choose Apps"
        case 9:
            return "Continue"
        case 10:
            return "Continue"
        case 11:
            return purchaseManager.isSubscribed ? "Continue" : "Subscribe to Continue"
        case 12:
            return "Start First Session"
        default:
            return "Continue"
        }
    }

    private var isPrimaryButtonDisabled: Bool {
        isRequestingScreenTimePermission ||
        purchaseManager.isPurchasing ||
        (step == 2 && studyGoal.isEmpty) ||
        (step == 3 && biggestDistraction.isEmpty) ||
        (step == 4 && !committedToFocus) ||
        (step == 9 && focusDurationSeconds == 0)
    }

    private func handlePrimaryAction() async {
        switch step {
        case 7:
            guard await requestScreenTimePermission() else { return }
            advanceToStep(step + 1)
        case 8:
            if hasAppSelection {
                advanceToStep(step + 1)
            } else {
                await showAppPickerIfAuthorized()
            }
        case 10:
            advanceToStep(step + 1)
        case 11:
            if purchaseManager.isSubscribed {
                advanceToStep(step + 1)
            } else {
                showingPaywall = true
            }
        case 12:
            hasCompletedOnboarding = true
        default:
            advanceToStep(step + 1)
        }
    }

    private func advanceToStep(_ nextStep: Int) {
        isStepVisible = false

        withAnimation(.easeInOut(duration: 0.2)) {
            step = min(max(nextStep, 0), stepCount - 1)
        }
    }

    private func showCurrentStep() {
        isStepVisible = false

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            isStepVisible = true
        }
    }

    private func requestScreenTimePermission() async -> Bool {
        blockingManager.refreshAuthorizationStatus()

        guard !blockingManager.isAuthorized else { return true }
        guard !isRequestingScreenTimePermission else { return false }

        isRequestingScreenTimePermission = true
        let isAuthorized = await blockingManager.requestAuthorization()
        isRequestingScreenTimePermission = false
        return isAuthorized
    }

    private func showAppPickerIfAuthorized() async {
        guard await requestScreenTimePermission() else { return }
        showingAppPicker = true
    }

    private func presetTitle(for seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes >= 60 ? "\(minutes / 60)h" : "\(minutes)m"
    }
}

private struct OnboardingMessageView: View {
    let systemImage: String
    let title: String
    let message: String
    @State private var isVisible = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: systemImage)
                .font(.system(size: 58, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse, value: isVisible)
                .scaleEffect(isVisible ? 1 : 0.94)
                .opacity(isVisible ? 1 : 0)

            Text(title)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .bold()
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.78)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible ? 0 : 8)

            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible ? 0 : 10)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) {
                isVisible = true
            }
        }
    }
}

private struct OptionGrid: View {
    let options: [String]
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(options, id: \.self) { option in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        selection = option
                    }
                } label: {
                    Text(option)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .padding(.horizontal, 8)
                        .background(selection == option ? Color.accentColor : Color.secondary.opacity(0.14))
                        .foregroundStyle(selection == option ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct OnboardingPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.78 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct OnboardingStepRow: View {
    let number: Int
    let text: String
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.accentColor)
                .clipShape(Circle())

            Text(text)
                .font(.subheadline)

            Spacer()
        }
        .opacity(isVisible ? 1 : 0)
        .offset(x: isVisible ? 0 : -8)
        .onAppear {
            withAnimation(.easeOut(duration: 0.35).delay(Double(number) * 0.06)) {
                isVisible = true
            }
        }
    }
}

private struct PermissionStatusPill: View {
    let isAuthorized: Bool

    var body: some View {
        Label(isAuthorized ? "Screen Time enabled" : "Screen Time not enabled yet", systemImage: isAuthorized ? "checkmark.circle.fill" : "exclamationmark.circle")
            .font(.footnote)
            .foregroundStyle(isAuthorized ? .green : .secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.thinMaterial)
            .clipShape(Capsule())
    }
}

private struct SetupSummaryRow: View {
    let isComplete: Bool
    let text: String
    @State private var isVisible = false

    var body: some View {
        Label(text, systemImage: isComplete ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isComplete ? .primary : .secondary)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 6)
            .onAppear {
                withAnimation(.easeOut(duration: 0.3)) {
                    isVisible = true
                }
            }
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppSelectionStore())
        .environmentObject(BlockingManager())
        .environmentObject(PurchaseManager())
        .environmentObject(StudyScheduleManager())
}
