//
//  Subscription.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import Foundation

// MARK: - Subscription Model
struct Subscription: Codable {
    let id = UUID()
    let userId: String
    var subscriptionType: SubscriptionType
    let startDate: Date
    let expiryDate: Date?
    let freeTripsUsed: Int
    let lastFreeTripDate: Date?
    let totalTripsCompleted: Int
    let lightPackTripsRemaining: Int
    let lightPackPurchaseDate: Date?
    let monthlyTripsUsed: Int
    let monthlyTripsResetDate: Date?
    let overageCharges: Int  // Number of overage trips charged

    var timeZone: String?
    var verifiedBy: String?

    var allowanceCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        if let timeZone, let zone = TimeZone(identifier: timeZone) { calendar.timeZone = zone }
        return calendar
    }

    var monthlyUsage: Int {
        if let reset = monthlyTripsResetDate, reset <= Date() { return 0 }
        return monthlyTripsUsed
    }

    var isActive: Bool {
        switch subscriptionType {
        case .free, .lightPack, .admin:
            return true  // Free, light pack, and admin are always "active"
        case .commuterMonthly, .commuterAnnual, .workWarriorMonthly, .workWarriorAnnual:
            guard let expiry = expiryDate else { return false }
            return Date() < expiry
        }
    }

    var canMakeTrip: Bool {
        switch subscriptionType {
        case .free:
            return canHaveDailyFreeTrip  // 1 trip per day, renews at midnight
        case .lightPack:
            return lightPackTripsRemaining > 0
        case .commuterMonthly, .commuterAnnual:
            return isActive && monthlyUsage < getMonthlyTripLimit()
        case .workWarriorMonthly, .workWarriorAnnual, .admin:
            return isActive  // Unlimited trips
        }
    }

    /// Free tier: 1 trip per day, renews at midnight. Max 1 unused (no stacking).
    var canHaveDailyFreeTrip: Bool {
        guard subscriptionType == .free else { return false }
        guard let lastFreeTrip = lastFreeTripDate else { return true }  // First time user has 1 trip

        let calendar = allowanceCalendar
        let now = Date()
        return !calendar.isDate(lastFreeTrip, inSameDayAs: now)  // Has trip if not used today
    }

    var remainingTrips: Int {
        switch subscriptionType {
        case .free:
            return canHaveDailyFreeTrip ? 1 : 0  // Max 1 per day
        case .lightPack:
            return lightPackTripsRemaining
        case .commuterMonthly, .commuterAnnual:
            return max(0, getMonthlyTripLimit() - monthlyUsage)
        case .workWarriorMonthly, .workWarriorAnnual, .admin:
            return Int.max  // Unlimited
        }
    }

    /// Hours until next free trip (next midnight when user has used today's trip).
    var hoursUntilNextFreeTrip: Double? {
        guard subscriptionType == .free, !canHaveDailyFreeTrip else { return nil }
        guard let nextMidnight = nextMidnight() else { return 0 }
        return nextMidnight.timeIntervalSince(Date()) / 3600
    }

    /// Start of the next calendar day (midnight) in user's local timezone.
    private func nextMidnight() -> Date? {
        let calendar = allowanceCalendar
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))
    }

    private func getMonthlyTripLimit() -> Int {
        switch subscriptionType {
        case .commuterMonthly:
            return 30
        case .commuterAnnual:
            return 360 / 12  // 30 trips per month average
        default:
            return 0
        }
    }

    var canPurchaseLightPack: Bool {
        // Users can only buy light pack if they don't have an active subscription
        switch subscriptionType {
        case .free, .lightPack:
            return lightPackTripsRemaining == 0  // Only if they've used up their current pack
        case .commuterMonthly, .commuterAnnual, .workWarriorMonthly, .workWarriorAnnual:
            return !isActive  // Only if subscription is expired
        case .admin:
            return false  // Admin accounts don't need to purchase light packs
        }
    }
}

// MARK: - Subscription Types
enum SubscriptionType: String, Codable, CaseIterable {
    case free = "free"
    case lightPack = "lightPack"
    case commuterMonthly = "commuterMonthly"
    case commuterAnnual = "commuterAnnual"
    case workWarriorMonthly = "workWarriorMonthly"
    case workWarriorAnnual = "workWarriorAnnual"
    case admin = "admin"

    var displayName: String {
        switch self {
        case .free:
            return "Free"
        case .lightPack:
            return "Light Pack"
        case .commuterMonthly:
            return "Commuter (Monthly)"
        case .commuterAnnual:
            return "Commuter (Annual)"
        case .workWarriorMonthly:
            return "Work Warrior (Monthly)"
        case .workWarriorAnnual:
            return "Work Warrior (Annual)"
        case .admin:
            return "Admin"
        }
    }

    var price: Double {
        switch self {
        case .free:
            return 0.0
        case .lightPack:
            return 2.0
        case .commuterMonthly:
            return 2.99
        case .commuterAnnual:
            return 29.99
        case .workWarriorMonthly:
            return 3.99
        case .workWarriorAnnual:
            return 39.99
        case .admin:
            return 0.0
        }
    }

    var priceFormatted: String {
        return String(format: "$%.2f", price)
    }

    var description: String {
        switch self {
        case .free:
            return "1 trip per day, resets at midnight"
        case .lightPack:
            return "20 trips for $2 (one-time purchase)"
        case .commuterMonthly:
            return "30 trips/month"
        case .commuterAnnual:
            return "360 trips/year (30/month average)"
        case .workWarriorMonthly:
            return "Unlimited trips/month"
        case .workWarriorAnnual:
            return "Unlimited trips/year"
        case .admin:
            return "Unlimited trips - Admin Account"
        }
    }

    var tripLimit: Int? {
        switch self {
        case .free:
            return 1  // 1 trip per day
        case .lightPack:
            return 20
        case .commuterMonthly:
            return 30
        case .commuterAnnual:
            return 360  // Per year
        case .workWarriorMonthly, .workWarriorAnnual, .admin:
            return nil  // Unlimited
        }
    }

    var isOneTimePurchase: Bool {
        switch self {
        case .free, .lightPack, .admin:
            return true
        case .commuterMonthly, .commuterAnnual, .workWarriorMonthly, .workWarriorAnnual:
            return false
        }
    }

    var isRecurring: Bool {
        return !isOneTimePurchase
    }

    var costPerTrip: Double {
        guard let limit = tripLimit, limit > 0 else { return 0.0 }
        return price / Double(limit)
    }

    var costPerTripFormatted: String {
        if costPerTrip == 0.0 {
            return "Unlimited"
        }
        return String(format: "$%.3f/trip", costPerTrip)
    }
}

// MARK: - Subscription Status
enum SubscriptionStatus {
    case free
    case lightPack
    case commuter
    case workWarrior
    case expired
    case unknown

    var canMakeTrip: Bool {
        switch self {
        case .free, .lightPack, .commuter, .workWarrior:
            return true
        case .expired, .unknown:
            return false
        }
    }
}

// MARK: - Trip Limit Information
struct TripLimitInfo {
    let canMakeTrip: Bool
    let remainingTrips: Int
    let limitType: LimitType
    let nextResetDate: Date?
    let message: String
    let canPurchaseLightPack: Bool
    let overageCharge: Double?

    enum LimitType {
        case freeTrips
        case dailyLimit
        case lightPack
        case monthlyLimit
        case unlimited
        case overage
    }
}

// MARK: - Overage Charge Information
struct OverageInfo {
    let chargePerTrip: Double = 0.02  // $0.02 per trip
    let tripsOverLimit: Int
    let totalCharge: Double

    var chargeFormatted: String {
        return String(format: "$%.2f", totalCharge)
    }
}

// MARK: - Subscription Plans
enum SubscriptionPlan: CaseIterable {
    case monthly
    case annual

    var displayName: String {
        switch self {
        case .monthly: return "Monthly"
        case .annual: return "Annual"
        }
    }

    var price: Double {
        switch self {
        case .monthly: return 3.99  // Premium monthly
        case .annual: return 39.99  // Premium annual (optional; adjust to match Stripe)
        }
    }

    var priceFormatted: String {
        return String(format: "$%.2f", price)
    }

    var monthlyEquivalent: Double {
        switch self {
        case .monthly: return price
        case .annual: return price / 12
        }
    }

    var savings: String? {
        switch self {
        case .monthly: return nil
        case .annual:
            let monthlyCost = SubscriptionPlan.monthly.price
            let annualMonthlyCost = monthlyEquivalent
            let savings = monthlyCost - annualMonthlyCost
            return String(format: "Save $%.2f/month", savings)
        }
    }

    var description: String {
        switch self {
        case .monthly: return "Billed monthly"
        case .annual: return "Billed annually"
        }
    }
}

// MARK: - StoreKit Product IDs
enum ProductID {
    // Light Pack (One-time purchase)
    static let lightPack = "com.swftstudios.snoozelane.lightpack"

    // Commuter Plans
    static let commuterMonthly = "com.swftstudios.snoozelane.commuter.monthly"
    static let commuterAnnual = "com.swftstudios.snoozelane.commuter.annual"

    // Work Warrior Plans
    static let workWarriorMonthly = "com.swftstudios.snoozelane.workwarrior.monthly"
    static let workWarriorAnnual = "com.swftstudios.snoozelane.workwarrior.annual"

    // Legacy (for backward compatibility)
    static let premiumMonthly = "com.swftstudios.snoozelane.premium.monthly"
    static let premiumYearly = "com.swftstudios.snoozelane.premium.yearly"
}
