import FirebaseAuth
import FirebaseFirestore
import SwiftUI

final class SubscriptionManager: ObservableObject {
  @Published private(set) var currentSubscription: Subscription?
  @Published private(set) var tripLimitInfo: TripLimitInfo?
  @Published var errorMessage: String?
  @Published var isLoading = false
  private var refresh: Timer?
  private var listener: ListenerRegistration?
  private var authListener: AuthStateDidChangeListenerHandle?

  init() {
    authListener = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
      self?.loadSubscription()
    }
  }

  deinit {
    refresh?.invalidate()
    listener?.remove()
    if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
  }

  func loadSubscription() {
    refresh?.invalidate()
    listener?.remove()
    guard let uid = Auth.auth().currentUser?.uid else {
      currentSubscription = nil
      tripLimitInfo = nil
      return
    }
    if currentSubscription?.userId != uid {
      currentSubscription = nil
      tripLimitInfo = nil
    }
    let ref = Firestore.firestore().collection("Users").document(uid).collection("Subscription")
      .document("current")
    listener = ref.addSnapshotListener { [weak self] document, error in
      guard let self, Auth.auth().currentUser?.uid == uid else { return }
      guard let document, error == nil else {
        self.errorMessage = "Could not check your trip allowance."
        return
      }
      let free = Subscription(
        userId: uid, subscriptionType: .free, startDate: Date(),
        expiryDate: nil, freeTripsUsed: 0, lastFreeTripDate: nil, totalTripsCompleted: 0,
        lightPackTripsRemaining: 0, lightPackPurchaseDate: nil, monthlyTripsUsed: 0,
        monthlyTripsResetDate: nil, overageCharges: 0)
      do {
        var sub = document.exists ? try document.data(as: Subscription.self) : free
        if sub.subscriptionType != .free && sub.subscriptionType != .admin {
          guard let source = sub.verifiedBy,
            ["apple", "stripe", "migration", "grant"].contains(source)
          else {
            throw URLError(.userAuthenticationRequired)
          }
          if !sub.isActive { sub.subscriptionType = .free }
        }
        self.currentSubscription = sub
        self.errorMessage = nil
        self.updateTripLimitInfo()
        self.refresh?.invalidate()
        let dates = [sub.expiryDate, self.tripLimitInfo?.nextResetDate].compactMap { $0 }.filter {
          $0 > Date()
        }
        if let next = dates.min() {
          self.refresh = Timer.scheduledTimer(
            withTimeInterval: max(1, next.timeIntervalSinceNow + 1), repeats: false
          ) { [weak self] _ in
            self?.loadSubscription()
          }
        }
      } catch {
        self.currentSubscription = nil
        self.tripLimitInfo = nil
        self.errorMessage = "Unable to read your plan. Please restore purchases."
      }
    }
  }

  func canMakeTrip() -> Bool {
    guard let sub = currentSubscription, sub.userId == Auth.auth().currentUser?.uid else {
      return false
    }
    return sub.canMakeTrip
  }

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
      let monthlyLimit = 30
      let remainingTrips = max(0, monthlyLimit - subscription.monthlyUsage)
      let isOverLimit = subscription.monthlyUsage >= monthlyLimit

      tripLimitInfo = TripLimitInfo(
        canMakeTrip: subscription.canMakeTrip,
        remainingTrips: remainingTrips,
        limitType: isOverLimit ? .overage : .monthlyLimit,
        nextResetDate: getNextMonthlyReset(),
        message: isOverLimit
          ? "Monthly trip limit reached"
          : "\(remainingTrips) trips remaining this month",
        canPurchaseLightPack: false,  // Can't buy light pack with active subscription
        overageCharge: nil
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
    let calendar = subscription.allowanceCalendar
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

  func fetchGeneratedAccessCodes() async throws -> [PremiumAccessCode] {
    let result = try await Firestore.firestore().collection("PremiumAccessCodes").getDocuments()
    return try result.documents.map { try $0.data(as: PremiumAccessCode.self) }
  }
}
