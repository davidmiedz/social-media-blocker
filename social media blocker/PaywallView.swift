import SwiftUI
import StoreKit

struct PaywallView: View {
    @EnvironmentObject var purchaseManager: PurchaseManager
    @Environment(\.dismiss) private var dismiss

    @State private var showingCancellationRetention = false
    @State private var showingManageSubscriptions = false

    private let privacyPolicyURL = URL(string: "https://sites.google.com/view/miedz-studios-privacy-policy/home")!
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        VStack(spacing: 18) {
            Text("Unlock Focus Pro")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)

            Text("Block distractions, run unlimited focus sessions, and unlock selected apps with study proof.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if purchaseManager.isSubscribed {
                subscribedContent
            } else if purchaseManager.products.isEmpty {
                loadingContent
            } else {
                productContent
            }

            restoreButton

            HStack(spacing: 12) {
                Link("Privacy Policy", destination: privacyPolicyURL)

                Text("-")
                    .foregroundStyle(.secondary)

                Link("Terms of Use", destination: termsOfUseURL)
            }
            .font(.footnote)

            Spacer()
        }
        .padding()
        .task {
            guard purchaseManager.products.isEmpty else { return }
            await purchaseManager.load(productIDs: PurchaseManager.subscriptionProductIDs)
        }
        .sheet(isPresented: $showingCancellationRetention) {
            cancellationRetentionView
        }
        .manageSubscriptionsSheet(isPresented: $showingManageSubscriptions)
        .onChange(of: purchaseManager.isSubscribed) { _, isSubscribed in
            if isSubscribed && !showingCancellationRetention && !showingManageSubscriptions {
                dismiss()
            }
        }
    }

    private var subscribedContent: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 44))
                .foregroundStyle(.green)

            Text("You are subscribed to \(purchaseManager.activePlanName) plan")
                .font(.headline)
                .multilineTextAlignment(.center)

            Text("Your Focus Pro features are active.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Manage Subscription") {
                showingCancellationRetention = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint("Opens options to change or cancel your Focus Pro subscription.")

            Button("Done") {
                dismiss()
            }
            .buttonStyle(.bordered)
        }
    }

    private var cancellationRetentionView: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "hourglass")
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(.tint)

                Text("Before you manage your plan")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text("Focus Pro keeps proof unlocks, automatic blocks, and unlimited sessions active when study pressure picks up.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 12) {
                    RetentionReasonRow(systemImage: "calendar.badge.clock", text: "Keep automatic study blocks ready for recurring routines.")
                    RetentionReasonRow(systemImage: "checkmark.seal", text: "Keep proof-based unblocking for stronger follow-through.")
                    RetentionReasonRow(systemImage: "arrow.triangle.2.circlepath", text: "You can switch plans, restore, or cancel in the App Store sheet.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                Spacer()

                Button("Keep Focus Pro") {
                    showingCancellationRetention = false
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Continue to App Store") {
                    openManageSubscriptionsAfterRetention()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .accessibilityHint("Opens Apple's subscription management sheet.")
            }
            .padding()
            .navigationTitle("Manage Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        showingCancellationRetention = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var loadingContent: some View {
        VStack(spacing: 12) {
            ProgressView("Loading subscription...")

            if let message = purchaseManager.loadingErrorMessage {
                Text(customerSafeLoadingMessage(for: message))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Try Again") {
                Task { await purchaseManager.load(productIDs: PurchaseManager.subscriptionProductIDs) }
            }
            .buttonStyle(.bordered)
            .disabled(purchaseManager.isPurchasing)
        }
    }

    private var productContent: some View {
        VStack(spacing: 14) {
            ForEach(purchaseManager.products, id: \.id) { product in
                VStack(spacing: 10) {
                    Text(product.displayName)
                        .font(.headline)
                        .multilineTextAlignment(.center)

                    Text(priceLine(for: product))
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)

                    Text(renewalLine(for: product))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    let isPurchasingThisProduct = purchaseManager.purchasingProductID == product.id

                    Button(action: { Task { await purchaseManager.purchase(product) } }) {
                        HStack {
                            if isPurchasingThisProduct {
                                ProgressView()
                            }
                            Text(isPurchasingThisProduct ? "Purchasing..." : "Subscribe")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(purchaseManager.isPurchasing)
                }
                .padding()
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Text("Payment is charged to your Apple ID. Subscription renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel in App Store account settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var restoreButton: some View {
        Button("Restore Purchases") {
            Task { await purchaseManager.restore() }
        }
        .buttonStyle(.bordered)
        .disabled(purchaseManager.isPurchasing)
        .accessibilityHint("Restores an existing Focus Pro subscription purchased with this Apple ID.")
    }

    private func priceLine(for product: Product) -> String {
        if let period = product.subscription?.subscriptionPeriod {
            return "\(product.displayPrice) / \(period.shortDisplayName)"
        }

        return product.displayPrice
    }

    private func renewalLine(for product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return "One-time purchase."
        }

        return "Renews automatically every \(period.displayName) until cancelled."
    }

    private func customerSafeLoadingMessage(for message: String) -> String {
        if message.isEmpty { return "Subscription details are unavailable right now. Please try again." }
        return "Subscription details are unavailable right now. Please try again."
    }

    private func openManageSubscriptionsAfterRetention() {
        showingCancellationRetention = false

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            showingManageSubscriptions = true
        }
    }
}

private struct RetentionReasonRow: View {
    let systemImage: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 24)

            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension Product.SubscriptionPeriod {
    var displayName: String {
        let unitName: String

        switch unit {
        case .day:
            unitName = value == 1 ? "day" : "days"
        case .week:
            unitName = value == 1 ? "week" : "weeks"
        case .month:
            unitName = value == 1 ? "month" : "months"
        case .year:
            unitName = value == 1 ? "year" : "years"
        @unknown default:
            unitName = "period"
        }

        return value == 1 ? unitName : "\(value) \(unitName)"
    }

    var shortDisplayName: String {
        switch unit {
        case .day:
            return value == 1 ? "day" : "\(value) days"
        case .week:
            return value == 1 ? "week" : "\(value) weeks"
        case .month:
            return value == 1 ? "month" : "\(value) months"
        case .year:
            return value == 1 ? "year" : "\(value) years"
        @unknown default:
            return "period"
        }
    }
}

#Preview {
    PaywallView()
        .environmentObject(PurchaseManager())
}
