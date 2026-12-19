import FirebaseAuth
import FirebaseFunctions
import StoreKit
import SwiftUI

/// Only finish purchases after the server accepts Apple's signed transaction.
@MainActor
final class StoreKitManager: ObservableObject {
    static let shared = StoreKitManager()
    @Published private(set) var products: [Product] = []
    @Published private(set) var busy = false
    @Published var message: String?
    private var listener: Task<Void, Never>?
    private let ids = [ProductID.workWarriorMonthly, ProductID.workWarriorAnnual]

    private init() {
        listener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                do { try await self?.deliver(result) }
                catch { self?.message = "Purchase verification pending. Try Restore Purchases." }
            }
        }
    }

    func load() async {
        do {
            products = try await Product.products(for: ids).sorted { $0.price < $1.price }
            if products.isEmpty { message = "Plans are unavailable. Please try again later." }
        } catch { message = error.localizedDescription }
    }

    private func deliver(_ result: VerificationResult<StoreKit.Transaction>) async throws {
        let payment = try result.payloadValue
        guard Auth.auth().currentUser != nil else { throw URLError(.userAuthenticationRequired) }
        let verify = Functions.functions().httpsCallable("verifyPurchase")
        _ = try await verify.call(["transaction": result.jwsRepresentation])
        await payment.finish()
        NotificationCenter.default.post(name: .subscriptionUpdated, object:nil)
    }

    func purchase(_ product: Product) async {
        guard !busy, let user = Auth.auth().currentUser else { return }
        busy = true
        defer { busy = false }
        do {
            let response = try await Functions.functions().httpsCallable("purchaseAccount").call()
            guard let token = (response.data as? [String:Any])?["token"] as? String,
                  let account = UUID(uuidString:token), Auth.auth().currentUser?.uid == user.uid else {
                throw URLError(.userAuthenticationRequired)
            }
            switch try await product.purchase(options:[.appAccountToken(account)]) {
            case .success(let result):
                try await deliver(result)
                message = "Your purchase has been verified."
            case .pending: message = "Awaiting purchase approval."
            case .userCancelled: break
            @unknown default: message = "Purchase status unavailable."
            }
        } catch { message = error.localizedDescription }
    }

    func restore(manual: Bool) async {
        guard !busy, Auth.auth().currentUser != nil else { return }
        busy = true
        defer { busy = false }
        do {
            if manual { try await AppStore.sync() }
            var found = false
            for await payment in StoreKit.Transaction.currentEntitlements {
                try await deliver(payment)
                found = true
            }
            if manual { message = found ? "Purchases restored." : "No active subscription found." }
        } catch {
            if manual { message = error.localizedDescription }
        }
    }
}
