import Foundation
import Combine
import StoreKit
import UIKit

struct PurchaseEntitlementCandidate {
    let productID: String
    let expirationDate: Date?
    let revocationDate: Date?
}

struct PurchaseEntitlementPolicy {
    static func isActive(
        _ candidate: PurchaseEntitlementCandidate,
        knownProductIDs: Set<String>,
        now: Date = .init()
    ) -> Bool {
        guard knownProductIDs.contains(candidate.productID) else { return false }
        guard candidate.revocationDate == nil else { return false }

        if let expirationDate = candidate.expirationDate, expirationDate <= now {
            return false
        }

        return true
    }
}

@MainActor
final class PurchaseManager: ObservableObject {
    @Published var products: [Product] = []
    @Published var isSubscribed: Bool = false
    @Published var loadingErrorMessage: String?
    @Published var requestedProductIDs: [String] = []
    @Published var isPurchasing: Bool = false
    @Published var purchaseStatusMessage: String?
    @Published var activeProductID: String?
    @Published var purchasingProductID: String?

    static let subscriptionProductIDs = ["annual_tier_plan_id", "weekly_tier_plan_id"]

    var activePlanName: String {
        guard let activeProductID else { return "your current" }
        return products.first(where: { $0.id == activeProductID })?.displayName ?? activeProductID
    }

    private var knownProductIDs: Set<String> {
        Set(products.map(\.id) + requestedProductIDs + Self.subscriptionProductIDs)
    }

    private var transactionUpdatesTask: Task<Void, Never>?

    deinit {
        transactionUpdatesTask?.cancel()
    }

    func startTransactionListener() {
        guard transactionUpdatesTask == nil else {
            debugLog("Transaction listener already running")
            return
        }

        debugLog("Starting transaction listener")

        transactionUpdatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await MainActor.run {
                    self?.debugLog("Received transaction update")
                }

                do {
                    let transaction = try await MainActor.run {
                        try self?.verified(result)
                    }

                    guard let transaction else { continue }
                    await MainActor.run {
                        self?.debugLog("Verified transaction update: \(transaction.debugSummary)")
                    }
                    await transaction.finish()
                    self?.applyActiveEntitlement(from: transaction)
                    await self?.refreshEntitlements()
                } catch {
                    #if DEBUG
                    print("StoreKit transaction update failed verification: \(error)")
                    #endif
                }
            }
        }
    }

    /// Loads products from App Store Connect by identifiers.
    func load(productIDs: [String]) async {
        debugLog("Loading products: \(productIDs)")
        requestedProductIDs = productIDs
        loadingErrorMessage = nil

        do {
            let loadedProducts = try await Product.products(for: productIDs)
            products = loadedProducts

            if loadedProducts.isEmpty {
                loadingErrorMessage = "StoreKit returned 0 products for \(productIDs.joined(separator: ", ")). Check the active scheme's StoreKit configuration or App Store Connect product status."
            }

            #if DEBUG
            debugLog("Loaded products: \(loadedProducts.map { $0.id })")
            let bundleID = Bundle.main.bundleIdentifier ?? "(nil bundle id)"
            debugLog("Bundle ID: \(bundleID)")
            debugLog("Requested product IDs: \(productIDs)")
            if let loadingErrorMessage {
                debugLog("Load warning: \(loadingErrorMessage)")
            }
            #endif
            await refreshEntitlements()
        } catch {
            products = []
            loadingErrorMessage = "StoreKit failed to load products: \(error.localizedDescription)"

            #if DEBUG
            debugLog("Load error: \(error)")
            #endif
        }
    }

    /// Attempts to purchase a product.
    func purchase(_ product: Product) async {
        guard !isPurchasing else {
            debugLog("Purchase ignored because another purchase is already in progress")
            return
        }

        debugLog("Starting purchase for productID=\(product.id), displayName=\(product.displayName)")
        isPurchasing = true
        purchasingProductID = product.id
        purchaseStatusMessage = nil

        defer {
            isPurchasing = false
            purchasingProductID = nil
        }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                let transaction = try verified(verification)
                debugLog("Purchase success verified transaction: \(transaction.debugSummary)")
                await transaction.finish()
                applyActiveEntitlement(from: transaction)
                await refreshEntitlements()
                if !isSubscribed {
                    debugLog("Refresh did not mark subscribed after purchase; applying purchased transaction directly")
                    applyActiveEntitlement(from: transaction)
                }
                debugLog("Purchase finished. isSubscribed=\(isSubscribed), activeProductID=\(activeProductID ?? "nil")")
                purchaseStatusMessage = "Subscription active."
            case .userCancelled:
                debugLog("Purchase cancelled by user")
                purchaseStatusMessage = "Purchase cancelled."
            case .pending:
                debugLog("Purchase pending approval")
                purchaseStatusMessage = "Purchase pending approval."
            @unknown default:
                debugLog("Purchase ended with unknown result")
                purchaseStatusMessage = "Purchase ended with an unknown result."
            }
        } catch {
            purchaseStatusMessage = "Purchase failed: \(error.localizedDescription)"

            #if DEBUG
            debugLog("Purchase error: \(error)")
            #endif
        }
    }

    private func applyActiveEntitlement(from transaction: Transaction) {
        debugLog("Applying entitlement candidate: \(transaction.debugSummary)")

        let candidate = PurchaseEntitlementCandidate(
            productID: transaction.productID,
            expirationDate: transaction.expirationDate,
            revocationDate: transaction.revocationDate
        )

        guard PurchaseEntitlementPolicy.isActive(candidate, knownProductIDs: knownProductIDs) else {
            debugLog("Ignoring transaction because it is not an active known entitlement: \(transaction.debugSummary), knownProductIDs=\(Array(knownProductIDs))")
            return
        }

        isSubscribed = true
        activeProductID = transaction.productID
        debugLog("Subscription marked active from productID=\(transaction.productID)")
    }

    private func verified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified(_, let error):
            throw error
        }
    }

    /// Restores purchases.
    func restore() async {
        debugLog("Starting AppStore.sync restore")
        do {
            try await AppStore.sync()
            debugLog("AppStore.sync completed")
        } catch {
            debugLog("AppStore.sync failed: \(error)")
        }
        await refreshEntitlements()
    }

    func resetLocalPurchaseStateForDebug() {
        isSubscribed = false
        isPurchasing = false
        purchasingProductID = nil
        purchaseStatusMessage = nil
        activeProductID = nil
        loadingErrorMessage = nil
        debugLog("Reset local purchase state. Active App Store entitlements may reappear on the next refresh.")
    }

    /// Refreshes entitlement status based on current transactions.
    func refreshEntitlements() async {
        debugLog("Refreshing entitlements")
        var active = false
        var activeProductID: String?
        var checkedCount = 0

        for await result in Transaction.currentEntitlements {
            checkedCount += 1

            switch result {
            case .verified(let transaction):
                debugLog("Current entitlement verified: \(transaction.debugSummary)")

                let candidate = PurchaseEntitlementCandidate(
                    productID: transaction.productID,
                    expirationDate: transaction.expirationDate,
                    revocationDate: transaction.revocationDate
                )

                guard PurchaseEntitlementPolicy.isActive(candidate, knownProductIDs: knownProductIDs) else {
                    debugLog("Skipping current entitlement because it is not an active known subscription")
                    continue
                }

                active = true
                activeProductID = transaction.productID
                break
            case .unverified(let transaction, let error):
                debugLog("Current entitlement unverified: \(transaction.debugSummary), error=\(error)")
            }
        }

        isSubscribed = active
        self.activeProductID = activeProductID
        debugLog("Entitlement refresh finished. checkedCount=\(checkedCount), isSubscribed=\(isSubscribed), activeProductID=\(activeProductID ?? "nil")")

        if !active {
            await refreshSubscriptionStatusFromLoadedProducts()
        }
    }

    private func refreshSubscriptionStatusFromLoadedProducts() async {
        guard !products.isEmpty else {
            debugLog("Skipping subscription status fallback because no products are loaded")
            return
        }

        debugLog("Checking subscription status fallback for loaded products")

        for product in products {
            guard let subscription = product.subscription else {
                debugLog("Product \(product.id) has no subscription info")
                continue
            }

            do {
                let statuses = try await subscription.status
                debugLog("Subscription status fallback for productID=\(product.id) returned \(statuses.count) statuses")

                for status in statuses {
                    debugLog("Subscription status state=\(status.state) for productID=\(product.id)")

                    guard status.state == .subscribed || status.state == .inGracePeriod else {
                        continue
                    }

                    let transaction = try verified(status.transaction)
                    debugLog("Subscription status fallback verified transaction: \(transaction.debugSummary)")
                    applyActiveEntitlement(from: transaction)

                    if isSubscribed {
                        debugLog("Subscription marked active from subscription status fallback")
                        return
                    }
                }
            } catch {
                debugLog("Subscription status fallback failed for productID=\(product.id): \(error)")
            }
        }

        debugLog("Subscription status fallback finished without finding an active subscription")
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[PurchaseManager] \(message)")
        #endif
    }
}

private extension Transaction {
    var debugSummary: String {
        "id=\(id), productID=\(productID), purchaseDate=\(purchaseDate), expirationDate=\(expirationDate?.description ?? "nil"), revocationDate=\(revocationDate?.description ?? "nil"), ownershipType=\(ownershipType)"
    }
}
