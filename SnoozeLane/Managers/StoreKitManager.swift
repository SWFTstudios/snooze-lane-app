//
//  StoreKitManager.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import Foundation
import StoreKit
import SwiftUI

@MainActor
class StoreKitManager: ObservableObject {
    static let shared = StoreKitManager()

    @Published var products: [Product] = []
    @Published var purchasedProducts: Set<String> = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var transactionListener: Task<Void, Error>?

    private init() {
        // Start listening for transaction updates
        transactionListener = listenForTransactions()

        // Load products and check for existing purchases
        Task {
            await loadProducts()
            await updatePurchasedProducts()
        }
    }

    deinit {
        Task { @MainActor in
            transactionListener?.cancel()
        }
    }

    // MARK: - Product Loading

    func loadProducts() async {
        isLoading = true
        errorMessage = nil

        do {
            let productIds = ProductID.allProductIds
            products = try await Product.products(for: productIds)

            print("✅ Loaded \(products.count) products from App Store")
            for product in products {
                print("📦 Product: \(product.id) - \(product.displayName) - \(product.displayPrice)")
            }
        } catch {
            errorMessage = "Failed to load products: \(error.localizedDescription)"
            print("❌ Error loading products: \(error)")
        }

        isLoading = false
    }

    // MARK: - Purchase Methods

    func purchase(_ product: Product) async throws -> StoreKit.Transaction? {
        let result = try await product.purchase()

        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await updatePurchasedProducts()
            await transaction.finish()
            return transaction

        case .userCancelled:
            throw StoreKitError.userCancelled

        case .pending:
            throw StoreKitError.pending

        @unknown default:
            throw StoreKitError.unknown
        }
    }

    func purchaseLightPack() async throws -> StoreKit.Transaction? {
        guard let product = products.first(where: { $0.id == ProductID.lightPack }) else {
            throw StoreKitError.productNotFound
        }
        return try await purchase(product)
    }

    func purchaseCommuterSubscription(isAnnual: Bool) async throws -> StoreKit.Transaction? {
        let productId = isAnnual ? ProductID.commuterAnnual : ProductID.commuterMonthly
        guard let product = products.first(where: { $0.id == productId }) else {
            throw StoreKitError.productNotFound
        }
        return try await purchase(product)
    }

    func purchaseWorkWarriorSubscription(isAnnual: Bool) async throws -> StoreKit.Transaction? {
        let productId = isAnnual ? ProductID.workWarriorAnnual : ProductID.workWarriorMonthly
        guard let product = products.first(where: { $0.id == productId }) else {
            throw StoreKitError.productNotFound
        }
        return try await purchase(product)
    }

    // MARK: - Restore Purchases

    func restorePurchases() async throws {
        isLoading = true
        errorMessage = nil

        do {
            try await AppStore.sync()
            await updatePurchasedProducts()
            print("✅ Purchases restored successfully")
        } catch {
            errorMessage = "Failed to restore purchases: \(error.localizedDescription)"
            print("❌ Error restoring purchases: \(error)")
            throw error
        }

        isLoading = false
    }

    // MARK: - Subscription Management

    func checkSubscriptionStatus() async -> StoreKitSubscriptionStatus? {
        do {
            for await result in Transaction.currentEntitlements {
                let transaction = try checkVerified(result)

                if let subscription = transaction.subscriptionGroupID {
                    // This is a subscription transaction
                    return await getSubscriptionStatus(for: transaction)
                }
            }
        } catch {
            print("❌ Error checking subscription status: \(error)")
        }

        return nil
    }

    private func getSubscriptionStatus(for transaction: StoreKit.Transaction) async
        -> StoreKitSubscriptionStatus
    {
        // Check if subscription is still active
        if transaction.revocationDate == nil && transaction.expirationDate != nil {
            if transaction.expirationDate! > Date() {
                return .active(transaction)
            } else {
                return .expired(transaction)
            }
        } else if transaction.revocationDate != nil {
            return .revoked(transaction)
        }

        return .unknown
    }

    // MARK: - Transaction Listening

    private func listenForTransactions() -> Task<Void, Error> {
        return Task.detached {
            for await result in Transaction.updates {
                do {
                    let transaction = try await self.checkVerified(result)
                    await self.updatePurchasedProducts()
                    await transaction.finish()
                } catch {
                    print("❌ Transaction verification failed: \(error)")
                }
            }
        }
    }

    // MARK: - Helper Methods

    private func updatePurchasedProducts() async {
        var purchasedProductIds: Set<String> = []

        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                purchasedProductIds.insert(transaction.productID)
            } catch {
                print("❌ Error verifying transaction: \(error)")
            }
        }

        purchasedProducts = purchasedProductIds
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreKitError.unverifiedTransaction
        case .verified(let safe):
            return safe
        }
    }

    // MARK: - Product Helpers

    func getProduct(for productId: String) -> Product? {
        return products.first { $0.id == productId }
    }

    func isProductPurchased(_ productId: String) -> Bool {
        return purchasedProducts.contains(productId)
    }

    func getSubscriptionType(for productId: String) -> SubscriptionType? {
        switch productId {
        case ProductID.lightPack:
            return .lightPack
        case ProductID.commuterMonthly:
            return .commuterMonthly
        case ProductID.commuterAnnual:
            return .commuterAnnual
        case ProductID.workWarriorMonthly:
            return .workWarriorMonthly
        case ProductID.workWarriorAnnual:
            return .workWarriorAnnual
        default:
            return nil
        }
    }
}

// MARK: - StoreKit Errors

enum StoreKitError: LocalizedError {
    case productNotFound
    case userCancelled
    case pending
    case unknown
    case unverifiedTransaction
    case networkError
    case systemError

    var errorDescription: String? {
        switch self {
        case .productNotFound:
            return "Product not found"
        case .userCancelled:
            return "Purchase was cancelled"
        case .pending:
            return "Purchase is pending approval"
        case .unknown:
            return "Unknown error occurred"
        case .unverifiedTransaction:
            return "Transaction could not be verified"
        case .networkError:
            return "Network error occurred"
        case .systemError:
            return "System error occurred"
        }
    }
}

// MARK: - StoreKit Subscription Status

enum StoreKitSubscriptionStatus {
    case active(StoreKit.Transaction)
    case expired(StoreKit.Transaction)
    case revoked(StoreKit.Transaction)
    case unknown

    var isActive: Bool {
        switch self {
        case .active:
            return true
        default:
            return false
        }
    }

    var transaction: StoreKit.Transaction? {
        switch self {
        case .active(let transaction), .expired(let transaction), .revoked(let transaction):
            return transaction
        case .unknown:
            return nil
        }
    }
}

// MARK: - Product ID Extensions

extension ProductID {
    static var allProductIds: [String] {
        return [
            lightPack,
            commuterMonthly,
            commuterAnnual,
            workWarriorMonthly,
            workWarriorAnnual,
        ]
    }

    static var subscriptionProductIds: [String] {
        return [
            commuterMonthly,
            commuterAnnual,
            workWarriorMonthly,
            workWarriorAnnual,
        ]
    }

    static var oneTimeProductIds: [String] {
        return [lightPack]
    }
}
