//
//  SubscriptionManager.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import Combine
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import Foundation
import StoreKit
import SwiftUI

class SubscriptionManager: ObservableObject {

    // MARK: - Published Properties
    @Published var currentSubscription: Subscription?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var tripLimitInfo: TripLimitInfo?
    @Published var showPaymentSuccessAlert = false
    @Published var showPaymentCancelAlert = false

    // MARK: - Private Properties
    private let db = Firestore.firestore()
    @MainActor private let storeKitManager = StoreKitManager.shared
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Constants
    // Free tier: 1 trip per day, resets at midnight (no maxFreeTrips / freeTripResetHours)
    private let lightPackTrips = 20
    private let commuterMonthlyTrips = 30
    private let commuterAnnualTrips = 360
    private let overageChargePerTrip = 0.02  // $0.02 per trip

    init() {
        setupAuthListener()
        setupSubscriptionUpdateListener()
    }

    // MARK: - Subscription Update Listener
    private func setupSubscriptionUpdateListener() {
        NotificationCenter.default.publisher(for: .subscriptionUpdated)
            .sink { [weak self] _ in
                // Refresh subscription when updated
                self?.loadSubscription()
            }
            .store(in: &cancellables)

        // Admin simulation listener
        NotificationCenter.default.publisher(for: Notification.Name("adminSimulateUserType"))
            .sink { [weak self] notification in
                if let userType = notification.userInfo?["userType"] as? String {
                    self?.simulateUserType(userType)
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Admin Simulation
    func simulateUserType(_ userType: String) {
        guard let userId = Auth.auth().currentUser?.uid else { return }

        let simulatedSubscription: Subscription

        switch userType {
        case "free":
            simulatedSubscription = Subscription(
                userId: userId,
                subscriptionType: .free,
                startDate: Date(),
                expiryDate: nil,
                freeTripsUsed: 0,
                lastFreeTripDate: nil,
                totalTripsCompleted: 0,
                lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil,
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: nil,
                overageCharges: 0
            )
        case "premium":
            simulatedSubscription = Subscription(
                userId: userId,
                subscriptionType: .workWarriorMonthly,
                startDate: Date(),
                expiryDate: Calendar.current.date(byAdding: .month, value: 1, to: Date()),
                freeTripsUsed: 0,
                lastFreeTripDate: nil,
                totalTripsCompleted: 0,
                lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil,
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: nil,
                overageCharges: 0
            )
        default:  // "admin"
            simulatedSubscription = Subscription(
                userId: userId,
                subscriptionType: .admin,
                startDate: Date(),
                expiryDate: nil,
                freeTripsUsed: 0,
                lastFreeTripDate: nil,
                totalTripsCompleted: 0,
                lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil,
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: nil,
                overageCharges: 0
            )
        }

        currentSubscription = simulatedSubscription
        updateTripLimitInfo()
        print(
            "🎭 Simulated subscription type: \(simulatedSubscription.subscriptionType.displayName)")
    }

    // MARK: - Authentication Listener
    private func setupAuthListener() {
        // Check if Firebase is configured before accessing Auth
        guard FirebaseApp.app() != nil else {
            print("⚠️ Firebase not configured yet, will retry auth listener setup")
            // Retry after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.setupAuthListener()
            }
            return
        }

        print("🔐 Setting up Firebase Auth listener...")
        _ = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                if let user = user {
                    print("👤 User authenticated: \(user.uid)")
                    await self?.loadSubscriptionForUser(userId: user.uid)
                } else {
                    print("👤 No user authenticated - creating anonymous test subscription")
                    // For testing purposes, create a default free subscription
                    let testSubscription = Subscription(
                        userId: "test-user",
                        subscriptionType: .free,
                        startDate: Date(),
                        expiryDate: nil,
                        freeTripsUsed: 0,
                        lastFreeTripDate: nil,
                        totalTripsCompleted: 0,
                        lightPackTripsRemaining: 0,
                        lightPackPurchaseDate: nil,
                        monthlyTripsUsed: 0,
                        monthlyTripsResetDate: nil,
                        overageCharges: 0
                    )
                    self?.currentSubscription = testSubscription
                    self?.updateTripLimitInfo()
                }
            }
        }
    }

    // MARK: - Create Default Subscription
    private func createDefaultSubscription(userId: String) async {
        let defaultSubscription = Subscription(
            userId: userId,
            subscriptionType: .free,
            startDate: Date(),
            expiryDate: nil,
            freeTripsUsed: 0,
            lastFreeTripDate: nil,
            totalTripsCompleted: 0,
            lightPackTripsRemaining: 0,
            lightPackPurchaseDate: nil,
            monthlyTripsUsed: 0,
            monthlyTripsResetDate: nil,
            overageCharges: 0
        )

        do {
            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: defaultSubscription)
            await MainActor.run {
                currentSubscription = defaultSubscription
                updateTripLimitInfo()
            }
        } catch {
            await MainActor.run {
                errorMessage = "Failed to create subscription: \(error.localizedDescription)"
            }
            print("❌ Error creating subscription: \(error)")
        }
    }

    // MARK: - Trip Management
    func canMakeTrip() -> Bool {
        guard let subscription = currentSubscription else { return false }
        return subscription.canMakeTrip
    }

    func recordTrip() async {
        guard let userId = Auth.auth().currentUser?.uid,
            var subscription = currentSubscription
        else {
            print("❌ Cannot record trip: User not authenticated or no subscription")
            return
        }

        let now = Date()

        switch subscription.subscriptionType {
        case .free:
            // Free users: 1 trip per day; record usage (lastFreeTripDate = now)
            subscription = Subscription(
                userId: subscription.userId,
                subscriptionType: subscription.subscriptionType,
                startDate: subscription.startDate,
                expiryDate: subscription.expiryDate,
                freeTripsUsed: 1,  // Used today's trip
                lastFreeTripDate: now,
                totalTripsCompleted: subscription.totalTripsCompleted + 1,
                lightPackTripsRemaining: subscription.lightPackTripsRemaining,
                lightPackPurchaseDate: subscription.lightPackPurchaseDate,
                monthlyTripsUsed: subscription.monthlyTripsUsed,
                monthlyTripsResetDate: subscription.monthlyTripsResetDate,
                overageCharges: subscription.overageCharges
            )

        case .lightPack:
            // Light pack users - decrement remaining trips
            let newLightPackTripsRemaining = max(0, subscription.lightPackTripsRemaining - 1)

            subscription = Subscription(
                userId: subscription.userId,
                subscriptionType: subscription.subscriptionType,
                startDate: subscription.startDate,
                expiryDate: subscription.expiryDate,
                freeTripsUsed: subscription.freeTripsUsed,
                lastFreeTripDate: subscription.lastFreeTripDate,
                totalTripsCompleted: subscription.totalTripsCompleted + 1,
                lightPackTripsRemaining: newLightPackTripsRemaining,
                lightPackPurchaseDate: subscription.lightPackPurchaseDate,
                monthlyTripsUsed: subscription.monthlyTripsUsed,
                monthlyTripsResetDate: subscription.monthlyTripsResetDate,
                overageCharges: subscription.overageCharges
            )

        case .commuterMonthly, .commuterAnnual:
            // Commuter users - check for overage
            let monthlyLimit = subscription.subscriptionType == .commuterMonthly ? 30 : 30  // 30 per month average for annual
            let newMonthlyTripsUsed = subscription.monthlyTripsUsed + 1
            let newOverageCharges =
                newMonthlyTripsUsed > monthlyLimit
                ? subscription.overageCharges + 1 : subscription.overageCharges

            subscription = Subscription(
                userId: subscription.userId,
                subscriptionType: subscription.subscriptionType,
                startDate: subscription.startDate,
                expiryDate: subscription.expiryDate,
                freeTripsUsed: subscription.freeTripsUsed,
                lastFreeTripDate: subscription.lastFreeTripDate,
                totalTripsCompleted: subscription.totalTripsCompleted + 1,
                lightPackTripsRemaining: subscription.lightPackTripsRemaining,
                lightPackPurchaseDate: subscription.lightPackPurchaseDate,
                monthlyTripsUsed: newMonthlyTripsUsed,
                monthlyTripsResetDate: subscription.monthlyTripsResetDate,
                overageCharges: newOverageCharges
            )

        case .workWarriorMonthly, .workWarriorAnnual:
            // Work Warrior users - unlimited trips
            subscription = Subscription(
                userId: subscription.userId,
                subscriptionType: subscription.subscriptionType,
                startDate: subscription.startDate,
                expiryDate: subscription.expiryDate,
                freeTripsUsed: subscription.freeTripsUsed,
                lastFreeTripDate: subscription.lastFreeTripDate,
                totalTripsCompleted: subscription.totalTripsCompleted + 1,
                lightPackTripsRemaining: subscription.lightPackTripsRemaining,
                lightPackPurchaseDate: subscription.lightPackPurchaseDate,
                monthlyTripsUsed: subscription.monthlyTripsUsed,
                monthlyTripsResetDate: subscription.monthlyTripsResetDate,
                overageCharges: subscription.overageCharges
            )

        case .admin:
            // Admin users - unlimited trips
            subscription = Subscription(
                userId: subscription.userId,
                subscriptionType: subscription.subscriptionType,
                startDate: subscription.startDate,
                expiryDate: subscription.expiryDate,
                freeTripsUsed: subscription.freeTripsUsed,
                lastFreeTripDate: subscription.lastFreeTripDate,
                totalTripsCompleted: subscription.totalTripsCompleted + 1,
                lightPackTripsRemaining: subscription.lightPackTripsRemaining,
                lightPackPurchaseDate: subscription.lightPackPurchaseDate,
                monthlyTripsUsed: subscription.monthlyTripsUsed,
                monthlyTripsResetDate: subscription.monthlyTripsResetDate,
                overageCharges: subscription.overageCharges
            )
        }

        // Save to Firestore
        do {
            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: subscription)
            let subscriptionCopy = subscription
            await MainActor.run {
                currentSubscription = subscriptionCopy
                updateTripLimitInfo()
            }
        } catch {
            await MainActor.run {
                errorMessage = "Failed to update subscription: \(error.localizedDescription)"
            }
            print("❌ Error updating subscription: \(error)")
        }
    }

    // MARK: - Light Pack Purchase
    func purchaseLightPack() async {
        guard let userId = Auth.auth().currentUser?.uid else {
            await MainActor.run {
                errorMessage = "User not authenticated"
            }
            return
        }

        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }

        do {
            // Purchase through StoreKit
            let _ = try await storeKitManager.purchaseLightPack()

            // Update subscription in Firestore
            let lightPackSubscription = Subscription(
                userId: userId,
                subscriptionType: .lightPack,
                startDate: Date(),
                expiryDate: nil,  // One-time purchase
                freeTripsUsed: currentSubscription?.freeTripsUsed ?? 0,
                lastFreeTripDate: currentSubscription?.lastFreeTripDate,
                totalTripsCompleted: currentSubscription?.totalTripsCompleted ?? 0,
                lightPackTripsRemaining: lightPackTrips,
                lightPackPurchaseDate: Date(),
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: nil,
                overageCharges: 0
            )

            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: lightPackSubscription)

            await MainActor.run {
                currentSubscription = lightPackSubscription
                updateTripLimitInfo()
                showPaymentSuccessAlert = true
            }

            print("✅ Successfully purchased Light Pack!")
        } catch {
            await MainActor.run {
                if let storeKitError = error as? StoreKitError {
                    switch storeKitError {
                    case .userCancelled:
                        showPaymentCancelAlert = true
                    default:
                        errorMessage =
                            "Failed to purchase Light Pack: \(storeKitError.localizedDescription)"
                    }
                } else {
                    errorMessage = "Failed to purchase Light Pack: \(error.localizedDescription)"
                }
            }
            print("❌ Error purchasing Light Pack: \(error)")
        }

        await MainActor.run {
            isLoading = false
        }
    }

    // MARK: - Subscription Upgrades
    func upgradeToCommuter(plan: SubscriptionPlan) async {
        guard let userId = Auth.auth().currentUser?.uid else {
            await MainActor.run {
                errorMessage = "User not authenticated"
            }
            return
        }

        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }

        do {
            let subscriptionType: SubscriptionType =
                plan == .monthly ? .commuterMonthly : .commuterAnnual
            let expiryDate =
                plan == .monthly
                ? Calendar.current.date(byAdding: .month, value: 1, to: Date())
                : Calendar.current.date(byAdding: .year, value: 1, to: Date())

            let commuterSubscription = Subscription(
                userId: userId,
                subscriptionType: subscriptionType,
                startDate: Date(),
                expiryDate: expiryDate,
                freeTripsUsed: currentSubscription?.freeTripsUsed ?? 0,
                lastFreeTripDate: currentSubscription?.lastFreeTripDate,
                totalTripsCompleted: currentSubscription?.totalTripsCompleted ?? 0,
                lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil,
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: Date(),
                overageCharges: 0
            )

            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: commuterSubscription)
            await MainActor.run {
                currentSubscription = commuterSubscription
                updateTripLimitInfo()
            }

            print("✅ Successfully upgraded to Commuter \(plan.displayName)!")
        } catch {
            await MainActor.run {
                errorMessage = "Failed to upgrade to Commuter: \(error.localizedDescription)"
            }
            print("❌ Error upgrading to Commuter: \(error)")
        }

        await MainActor.run {
            isLoading = false
        }
    }

    func upgradeToWorkWarrior(plan: SubscriptionPlan) async {
        guard let userId = Auth.auth().currentUser?.uid else {
            await MainActor.run {
                errorMessage = "User not authenticated"
            }
            return
        }

        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }

        do {
            let subscriptionType: SubscriptionType =
                plan == .monthly ? .workWarriorMonthly : .workWarriorAnnual
            let expiryDate =
                plan == .monthly
                ? Calendar.current.date(byAdding: .month, value: 1, to: Date())
                : Calendar.current.date(byAdding: .year, value: 1, to: Date())

            let workWarriorSubscription = Subscription(
                userId: userId,
                subscriptionType: subscriptionType,
                startDate: Date(),
                expiryDate: expiryDate,
                freeTripsUsed: currentSubscription?.freeTripsUsed ?? 0,
                lastFreeTripDate: currentSubscription?.lastFreeTripDate,
                totalTripsCompleted: currentSubscription?.totalTripsCompleted ?? 0,
                lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil,
                monthlyTripsUsed: 0,
                monthlyTripsResetDate: Date(),
                overageCharges: 0
            )

            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: workWarriorSubscription)
            await MainActor.run {
                currentSubscription = workWarriorSubscription
                updateTripLimitInfo()
            }

            print("✅ Successfully upgraded to Work Warrior \(plan.displayName)!")
        } catch {
            await MainActor.run {
                errorMessage = "Failed to upgrade to Work Warrior: \(error.localizedDescription)"
            }
            print("❌ Error upgrading to Work Warrior: \(error)")
        }

        await MainActor.run {
            isLoading = false
        }
    }

    // MARK: - Trip Limit Info
    private func updateTripLimitInfo() {
        guard let subscription = currentSubscription else {
            tripLimitInfo = nil
            return
        }

        switch subscription.subscriptionType {
        case .free:
            let remainingFreeTrips = subscription.remainingTrips
            if remainingFreeTrips > 0 {
                tripLimitInfo = TripLimitInfo(
                    canMakeTrip: true,
                    remainingTrips: remainingFreeTrips,
                    limitType: .freeTrips,
                    nextResetDate: nil,
                    message: "1 free trip per day",
                    canPurchaseLightPack: subscription.canPurchaseLightPack,
                    overageCharge: nil
                )
            } else {
                let nextReset = getNextFreeTripTime()
                tripLimitInfo = TripLimitInfo(
                    canMakeTrip: false,
                    remainingTrips: 0,
                    limitType: .dailyLimit,
                    nextResetDate: nextReset,
                    message: "Next free trip at midnight",
                    canPurchaseLightPack: subscription.canPurchaseLightPack,
                    overageCharge: nil
                )
            }

        case .lightPack:
            let remainingTrips = subscription.lightPackTripsRemaining
            tripLimitInfo = TripLimitInfo(
                canMakeTrip: remainingTrips > 0,
                remainingTrips: remainingTrips,
                limitType: .lightPack,
                nextResetDate: nil,
                message: remainingTrips == 1
                    ? "1 trip remaining in Light Pack"
                    : "\(remainingTrips) trips remaining in Light Pack",
                canPurchaseLightPack: subscription.canPurchaseLightPack,
                overageCharge: nil
            )

        case .commuterMonthly, .commuterAnnual:
            let monthlyLimit = subscription.subscriptionType == .commuterMonthly ? 30 : 30
            let remainingTrips = max(0, monthlyLimit - subscription.monthlyTripsUsed)
            let isOverLimit = subscription.monthlyTripsUsed >= monthlyLimit

            tripLimitInfo = TripLimitInfo(
                canMakeTrip: true,  // Can always make trips, but may charge overage
                remainingTrips: remainingTrips,
                limitType: isOverLimit ? .overage : .monthlyLimit,
                nextResetDate: getNextMonthlyReset(),
                message: isOverLimit
                    ? "Over limit - $0.02 per trip"
                    : "\(remainingTrips) trips remaining this month",
                canPurchaseLightPack: false,  // Can't buy light pack with active subscription
                overageCharge: isOverLimit ? overageChargePerTrip : nil
            )

        case .workWarriorMonthly, .workWarriorAnnual:
            tripLimitInfo = TripLimitInfo(
                canMakeTrip: true,
                remainingTrips: Int.max,
                limitType: .unlimited,
                nextResetDate: nil,
                message: "Unlimited trips with Work Warrior",
                canPurchaseLightPack: false,  // Can't buy light pack with active subscription
                overageCharge: nil
            )

        case .admin:
            tripLimitInfo = TripLimitInfo(
                canMakeTrip: true,
                remainingTrips: Int.max,
                limitType: .unlimited,
                nextResetDate: nil,
                message: "Unlimited trips - Admin Account",
                canPurchaseLightPack: false,  // Admin doesn't need light packs
                overageCharge: nil
            )
        }
    }

    /// For free tier: returns start of next calendar day (midnight) when user has used today's trip.
    private func getNextFreeTripTime() -> Date? {
        guard let subscription = currentSubscription else { return nil }
        guard subscription.subscriptionType == .free, !subscription.canHaveDailyFreeTrip else {
            return nil
        }
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))
    }

    private func getNextMonthlyReset() -> Date? {
        guard let subscription = currentSubscription,
            let resetDate = subscription.monthlyTripsResetDate
        else { return nil }

        let now = Date()
        if resetDate <= now {
            // Reset date has passed, calculate next reset
            let calendar = Calendar.current
            if subscription.subscriptionType == .commuterMonthly {
                return calendar.date(byAdding: .month, value: 1, to: now)
            } else {
                // For annual, reset monthly
                return calendar.date(byAdding: .month, value: 1, to: now)
            }
        }
        return resetDate
    }

    // MARK: - Premium Access Code
    func grantPremiumAccess(code: String) async {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("❌ Cannot grant premium access: User not authenticated")
            return
        }

        print("🎁 Granting premium access with code: \(code)")

        let premiumSubscription = Subscription(
            userId: userId,
            subscriptionType: .workWarriorAnnual,  // Premium access code grants Work Warrior Annual
            startDate: Date(),
            expiryDate: nil,  // Lifetime access
            freeTripsUsed: currentSubscription?.freeTripsUsed ?? 0,
            lastFreeTripDate: currentSubscription?.lastFreeTripDate,
            totalTripsCompleted: currentSubscription?.totalTripsCompleted ?? 0,
            lightPackTripsRemaining: 0,
            lightPackPurchaseDate: nil,
            monthlyTripsUsed: 0,
            monthlyTripsResetDate: nil,
            overageCharges: 0
        )

        do {
            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: premiumSubscription)

            await MainActor.run {
                currentSubscription = premiumSubscription
                updateTripLimitInfo()
            }

            print("✅ Premium access granted successfully with code: \(code)")
        } catch {
            await MainActor.run {
                errorMessage = "Failed to grant premium access: \(error.localizedDescription)"
            }
            print("❌ Error granting premium access: \(error)")
        }
    }

    // MARK: - Stripe Checkout (Premium subscription $3.99/m)
    /// Creates a Stripe Checkout session and returns the URL to open in Safari.
    /// Configure Stripe Price IDs in Firebase config (price_id_monthly, price_id_annual) or set below.
    func createStripeCheckoutSession(plan: SubscriptionPlan) async throws -> URL {
        guard Auth.auth().currentUser != nil else {
            throw NSError(
                domain: "SubscriptionManager", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "User not authenticated"])
        }
        let functions = Functions.functions()
        let priceId = plan == .annual ? StripeConfig.priceIdAnnual : StripeConfig.priceIdMonthly
        let successUrl = StripeConfig.successUrl
        let cancelUrl = StripeConfig.cancelUrl
        let data: [String: Any] = [
            "priceId": priceId,
            "successUrl": successUrl,
            "cancelUrl": cancelUrl,
        ]
        let result = try await functions.httpsCallable("createCheckoutSession").call(data)
        guard let dict = result.data as? [String: Any],
            let sessionUrl = dict["sessionUrl"] as? String,
            let url = URL(string: sessionUrl)
        else {
            throw NSError(
                domain: "SubscriptionManager", code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Invalid response from server"])
        }
        return url
    }

    func purchaseSubscription(plan: SubscriptionPlan) async {
        guard Auth.auth().currentUser != nil else {
            await MainActor.run { errorMessage = "User not authenticated" }
            return
        }
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        do {
            let url = try await createStripeCheckoutSession(plan: plan)
            await MainActor.run {
                UIApplication.shared.open(url, options: [:]) { opened in
                    if !opened {
                        self.errorMessage = "Could not open payment page"
                    }
                }
            }
        } catch {
            await MainActor.run {
                errorMessage = "Failed to start checkout: \(error.localizedDescription)"
            }
            print("❌ Error creating Stripe checkout: \(error)")
        }
        await MainActor.run { isLoading = false }
    }

    // MARK: - Restore Purchases

    func restorePurchases() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }

        do {
            try await storeKitManager.restorePurchases()

            // Check for any active subscriptions and update local state
            await checkAndUpdateSubscriptionFromStoreKit()

            await MainActor.run {
                showPaymentSuccessAlert = true
            }

            print("✅ Purchases restored successfully")
        } catch {
            await MainActor.run {
                errorMessage = "Failed to restore purchases: \(error.localizedDescription)"
            }
            print("❌ Error restoring purchases: \(error)")
        }

        await MainActor.run {
            isLoading = false
        }
    }

    private func checkAndUpdateSubscriptionFromStoreKit() async {
        guard let userId = Auth.auth().currentUser?.uid else { return }

        // Check StoreKit for active subscriptions
        let subscriptionStatus = await storeKitManager.checkSubscriptionStatus()

        if let status = subscriptionStatus, status.isActive,
            let transaction = status.transaction
        {

            // Determine subscription type from product ID
            let productId = transaction.productID
            let subscriptionType = await MainActor.run {
                storeKitManager.getSubscriptionType(for: productId)
            }

            if let type = subscriptionType {
                // Update subscription in Firestore
                let subscription = Subscription(
                    userId: userId,
                    subscriptionType: type,
                    startDate: transaction.purchaseDate,
                    expiryDate: transaction.expirationDate,
                    freeTripsUsed: currentSubscription?.freeTripsUsed ?? 0,
                    lastFreeTripDate: currentSubscription?.lastFreeTripDate,
                    totalTripsCompleted: currentSubscription?.totalTripsCompleted ?? 0,
                    lightPackTripsRemaining: currentSubscription?.lightPackTripsRemaining ?? 0,
                    lightPackPurchaseDate: currentSubscription?.lightPackPurchaseDate,
                    monthlyTripsUsed: currentSubscription?.monthlyTripsUsed ?? 0,
                    monthlyTripsResetDate: currentSubscription?.monthlyTripsResetDate,
                    overageCharges: currentSubscription?.overageCharges ?? 0
                )

                let docRef = db.collection("Users").document(userId).collection("Subscription")
                    .document("current")
                try? docRef.setData(from: subscription)

                await MainActor.run {
                    currentSubscription = subscription
                    updateTripLimitInfo()
                }
            }
        }
    }

    // MARK: - Load Subscription (Public Method)
    func loadSubscription() {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("⚠️ No authenticated user found for subscription loading")
            return
        }
        Task {
            await loadSubscriptionForUser(userId: userId)
        }
    }

    // MARK: - Private Subscription Loading

    private func loadSubscriptionForUser(userId: String) async {
        do {
            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")

            let document = try await docRef.getDocument()

            if document.exists {
                let subscription = try document.data(as: Subscription.self)
                await MainActor.run {
                    currentSubscription = subscription
                    updateTripLimitInfo()
                }
                print("✅ Subscription loaded successfully")
            } else {
                // Create default free subscription
                let freeSubscription = Subscription(
                    userId: userId,
                    subscriptionType: .free,
                    startDate: Date(),
                    expiryDate: nil,
                    freeTripsUsed: 0,
                    lastFreeTripDate: nil,
                    totalTripsCompleted: 0,
                    lightPackTripsRemaining: 0,
                    lightPackPurchaseDate: nil,
                    monthlyTripsUsed: 0,
                    monthlyTripsResetDate: nil,
                    overageCharges: 0
                )

                try docRef.setData(from: freeSubscription)
                await MainActor.run {
                    currentSubscription = freeSubscription
                    updateTripLimitInfo()
                }
                print("✅ Created default free subscription")
            }
        } catch {
            print("❌ Error loading subscription: \(error)")
            await MainActor.run {
                errorMessage = "Failed to load subscription: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Daily Reset Check
    func checkDailyReset() {
        guard let subscription = currentSubscription else { return }

        let calendar = Calendar.current
        let today = Date()

        // Check for monthly reset for commuter plans
        if subscription.subscriptionType == .commuterMonthly
            || subscription.subscriptionType == .commuterAnnual
        {
            if let resetDate = subscription.monthlyTripsResetDate,
                calendar.startOfDay(for: resetDate) < calendar.startOfDay(for: today)
            {
                Task {
                    await loadSubscriptionForUser(userId: subscription.userId)
                }
            }
        }

        // Check for daily reset for free users
        if subscription.subscriptionType == .free,
            let lastFreeTrip = subscription.lastFreeTripDate
        {
            let lastTripDay = calendar.startOfDay(for: lastFreeTrip)
            let todayStart = calendar.startOfDay(for: today)

            // If it's a new day, update the subscription
            if lastTripDay < todayStart {
                Task {
                    await loadSubscriptionForUser(userId: subscription.userId)
                }
            }
        }
    }

    // MARK: - Helper Methods
    enum SubscriptionStatus {
        case free
        case premium
        case expired
        case unknown
        case workWarrior
    }

    func getSubscriptionStatus() -> SubscriptionStatus {
        guard let subscription = currentSubscription else { return .unknown }

        switch subscription.subscriptionType {
        case .free, .lightPack:
            return .free
        case .commuterMonthly, .commuterAnnual, .workWarriorMonthly, .workWarriorAnnual:
            return subscription.isActive ? .premium : .expired
        case .admin:
            return .workWarrior
        }
    }

    func getUpgradeMessage() -> String {
        guard let subscription = currentSubscription else {
            return "Upgrade to get unlimited trips!"
        }

        switch subscription.subscriptionType {
        case .free, .lightPack:
            return "Upgrade to get unlimited trips!"
        case .commuterMonthly, .commuterAnnual:
            return "Upgrade to Work Warrior for unlimited trips!"
        case .workWarriorMonthly, .workWarriorAnnual:
            return "You already have unlimited trips!"
        case .admin:
            return "You have admin privileges!"
        }
    }

    // MARK: - Premium Access Code Functions

    func generatePremiumAccessCode(duration: Int = 365, description: String = "Premium access code")
        async throws -> String
    {
        guard let userId = Auth.auth().currentUser?.uid else {
            throw SubscriptionError.notAuthenticated
        }

        print(
            "🔧 generatePremiumAccessCode called with duration: \(duration), description: \(description)"
        )

        // Generate code locally since we're no longer using Firebase Functions for Stripe payments
        return try await generatePremiumAccessCodeLocally(
            duration: duration, description: description, createdBy: userId)
    }

    private func generatePremiumAccessCodeLocally(
        duration: Int, description: String, createdBy: String
    ) async throws -> String {
        // Generate a random 8-character suffix
        let characters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        let suffix = String((0..<8).map { _ in characters.randomElement()! })
        let accessCode = "SNOOZE-\(suffix)"

        // Validate and clamp duration to reasonable range (1-3650 days = 1 day to 10 years)
        let clampedDuration = max(1, min(duration, 3650))
        print("🔧 Duration: \(duration) -> Clamped to: \(clampedDuration) days")

        // Create the access code document
        let now = Date()
        let expiresAt =
            Calendar.current.date(byAdding: .day, value: clampedDuration, to: now)
            ?? now.addingTimeInterval(TimeInterval(clampedDuration * 24 * 60 * 60))

        var accessCodeData: [String: Any] = [
            "code": accessCode,
            "subscriptionDuration": clampedDuration,
            "description": description,
            "createdAt": now,
            "expiresAt": expiresAt,
            "isUsed": false,
            "createdBy": createdBy,
            "subscriptionType": "premium",
        ]

        // Add optional fields as NSNull for Firebase compatibility
        accessCodeData["usedAt"] = NSNull()
        accessCodeData["usedBy"] = NSNull()

        do {
            // Save to Firebase
            try await db.collection("PremiumAccessCodes").document(accessCode).setData(
                accessCodeData)
            print("✅ Premium access code generated locally: \(accessCode)")
            return accessCode
        } catch {
            print("❌ Error saving access code to Firebase: \(error)")
            throw error
        }
    }

    func validatePremiumAccessCode(_ accessCode: String) async throws -> Bool {
        guard let userId = Auth.auth().currentUser?.uid else {
            throw SubscriptionError.notAuthenticated
        }

        // Validate access code locally since we're no longer using Firebase Functions for Stripe payments
        return try await validatePremiumAccessCodeLocally(accessCode, userId: userId)
    }

    private func validatePremiumAccessCodeLocally(_ accessCode: String, userId: String) async throws
        -> Bool
    {
        do {
            let docRef = db.collection("PremiumAccessCodes").document(accessCode)
            let document = try await docRef.getDocument()

            if !document.exists {
                throw SubscriptionError.invalidAccessCode
            }

            guard let data = document.data() else {
                throw SubscriptionError.invalidAccessCode
            }

            let isUsed = data["isUsed"] as? Bool ?? true
            let expiresAt = (data["expiresAt"] as? Timestamp)?.dateValue() ?? Date.distantPast

            if isUsed {
                throw SubscriptionError.accessCodeAlreadyUsed
            }

            if expiresAt < Date() {
                throw SubscriptionError.accessCodeExpired
            }

            // Mark as used and update the document
            try await docRef.updateData([
                "isUsed": true,
                "usedAt": FieldValue.serverTimestamp(),
                "usedBy": userId,
            ])

            // Grant premium access
            await grantPremiumAccess(code: accessCode)

            print("✅ Premium access code validated successfully: \(accessCode)")
            return true

        } catch {
            print("❌ Error validating premium access code locally: \(error)")
            throw error
        }
    }

    func fetchGeneratedAccessCodes() async throws -> [PremiumAccessCode] {
        guard let userId = Auth.auth().currentUser?.uid else {
            throw SubscriptionError.notAuthenticated
        }

        do {
            // First try the ordered query (requires composite index)
            let snapshot = try await db.collection("PremiumAccessCodes")
                .whereField("createdBy", isEqualTo: userId)
                .order(by: "createdAt", descending: true)
                .getDocuments()

            let codes = snapshot.documents.compactMap { document -> PremiumAccessCode? in
                do {
                    let code = try document.data(as: PremiumAccessCode.self)
                    return code
                } catch {
                    print("❌ Error decoding access code: \(error)")
                    return nil
                }
            }

            print("✅ Fetched \(codes.count) generated access codes")
            return codes
        } catch {
            print("❌ Error with ordered query, trying fallback: \(error)")

            // Fallback: Get all codes for user without ordering, then sort locally
            do {
                let snapshot = try await db.collection("PremiumAccessCodes")
                    .whereField("createdBy", isEqualTo: userId)
                    .getDocuments()

                let codes = snapshot.documents.compactMap { document -> PremiumAccessCode? in
                    do {
                        let code = try document.data(as: PremiumAccessCode.self)
                        return code
                    } catch {
                        print("❌ Error decoding access code: \(error)")
                        return nil
                    }
                }

                // Sort by creation date locally (most recent first)
                let sortedCodes = codes.sorted { $0.createdAt > $1.createdAt }

                print("✅ Fetched \(sortedCodes.count) generated access codes (fallback)")
                return sortedCodes
            } catch {
                print("❌ Error fetching generated access codes (fallback failed): \(error)")
                throw error
            }
        }
    }

    // MARK: - Admin Functions
    func setAdminAccount() async {
        guard let userId = Auth.auth().currentUser?.uid else {
            await MainActor.run {
                errorMessage = "User not authenticated"
            }
            return
        }

        await MainActor.run {
            isLoading = true
        }

        let adminSubscription = Subscription(
            userId: userId,
            subscriptionType: .admin,
            startDate: Date(),
            expiryDate: nil,  // Admin accounts don't expire
            freeTripsUsed: 0,
            lastFreeTripDate: nil,
            totalTripsCompleted: 0,
            lightPackTripsRemaining: 0,
            lightPackPurchaseDate: nil,
            monthlyTripsUsed: 0,
            monthlyTripsResetDate: nil,
            overageCharges: 0
        )

        do {
            let docRef = db.collection("Users").document(userId).collection("Subscription")
                .document("current")
            try docRef.setData(from: adminSubscription)
            await MainActor.run {
                currentSubscription = adminSubscription
                updateTripLimitInfo()
                errorMessage = nil
            }
            print("✅ Successfully set account as admin with unlimited trips!")
        } catch {
            await MainActor.run {
                errorMessage = "Failed to set admin account: \(error.localizedDescription)"
            }
            print("❌ Error setting admin account: \(error)")
        }

        await MainActor.run {
            isLoading = false
        }
    }
}

// MARK: - Stripe Checkout Config
/// Price IDs from Info.plist (StripePriceIdMonthly, StripePriceIdAnnual). Replace with real price_xxx from Stripe Dashboard.
private enum StripeConfig {
    static var priceIdMonthly: String {
        (Bundle.main.infoDictionary?["StripePriceIdMonthly"] as? String) ?? "price_premium_monthly"
    }
    static var priceIdAnnual: String {
        (Bundle.main.infoDictionary?["StripePriceIdAnnual"] as? String) ?? "price_premium_annual"
    }
    static let successUrl = "snoozelane://payment/success"
    static let cancelUrl = "snoozelane://payment/cancel"
}

// MARK: - Subscription Error Enum
enum SubscriptionError: Error, LocalizedError {
    case notAuthenticated
    case invalidResponse
    case accessCodeAlreadyUsed
    case accessCodeExpired
    case invalidAccessCode

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "User not authenticated"
        case .invalidResponse:
            return "Invalid response from server"
        case .accessCodeAlreadyUsed:
            return "Access code has already been used"
        case .accessCodeExpired:
            return "Access code has expired"
        case .invalidAccessCode:
            return "Invalid access code"
        }
    }
}
