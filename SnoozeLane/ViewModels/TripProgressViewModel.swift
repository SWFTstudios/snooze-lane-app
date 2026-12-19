//
//  ProgressViewModel.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

import AVFoundation
import AudioToolbox
import Combine
import CoreLocation
import Firebase
import FirebaseAppCheck
import FirebaseAuth
import FirebaseFunctions
import Foundation
import UIKit
import UserNotifications

final class TripProgressViewModel: NSObject, ObservableObject {

  // MARK: - Properties
  @Published var isStarted = false
  @Published var hasReachedDestination = false
  @Published var callMade = false
  @Published var completedTripsCount: Int = 0
  @Published var selectedSound: Sound?
  @Published var currentLocation: CLLocation?
  @Published var initialLocation: CLLocation?
  @Published var estimatedRestTime: TimeInterval?
  @Published var isFinished = false
  @Published var progress: Double = 0.0
  @Published var distance: Double = 0.0
  @Published var tripCompleted: Bool = false
  private var alarm: ArrivalAlarm?
  @Published private(set) var callFailed = false
  @Published private(set) var notificationFailed = false
  @Published var actualTripDistance: Double = 0.0  // Total distance traveled during trip
  private var lastValidLocation: CLLocation?

  // Use the same alarm distance that's used for the alarm setup
  @Published var alarmDistanceThreshold: Double = 1000.0  // Will be updated from alarm setup

  // Computed properties for trip statistics
  var totalDistance: Double {
    return distance
  }

  var totalDuration: TimeInterval {
    return 0  // This will be calculated when trips are completed
  }

  var totalCalls: Int {
    return completedTripsCount
  }

  private var destination: CLLocation?
  private var locationViewModel: LocationSearchViewModel
  private var tripStartTime: Date?
  private var tripOrigin: CLLocation?
  private var transportationMode: String = "car"  // Default transportation mode
  private let locationManager = LocationManager.shared

  let subscriptionManager = SubscriptionManager()

  private var cancellables = Set<AnyCancellable>()

  init(locationViewModel: LocationSearchViewModel) {
    self.locationViewModel = locationViewModel

    // Initialize with default values from UserDefaults
    let savedRadius = UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters")
    if savedRadius > 0 {
      self.alarmDistanceThreshold = savedRadius
      print("🚀 TripProgressViewModel initialized - Alarm radius loaded: \(savedRadius)m")
    } else {
      self.alarmDistanceThreshold = 500  // Default to 500m if not set
      print("🚀 TripProgressViewModel initialized - Alarm radius set to default: 500m")
    }

    super.init()

    self.setupLocationUpdates()

    // Load completed trips count from UserDefaults after super.init()
    self.completedTripsCount = UserDefaults.standard.integer(forKey: "completedTripsCount")
    print("🚀 TripProgressViewModel initialized - Completed trips count: \(completedTripsCount)")

  }

  func getDestination() -> CLLocation? {
    return destination
  }

  func setDestination(_ destination: CLLocation, transportationMode: String = "car") {
    self.destination = destination
    self.transportationMode = transportationMode
    print(
      "🎯 Destination set in TripProgressViewModel: \(destination.coordinate.latitude), \(destination.coordinate.longitude)"
    )
    print("🚗 Transportation mode set to: \(transportationMode)")
  }

  private func setupLocationUpdates() {
    locationManager.fixes.sink { [weak self] in self?.process($0) }
      .store(in: &cancellables)
    locationManager.entries.sink { [weak self] identifier in
      guard let self, self.isStarted,
        self.alarm?.enter(regionID: identifier) == true
      else { return }
      self.arrive()
    }.store(in: &cancellables)
  }

  private func process(_ fix: CLLocation) {
    guard isStarted, !hasReachedDestination, let destination,
      alarm?.accepts(
        accuracy: fix.horizontalAccuracy,
        age: -fix.timestamp.timeIntervalSinceNow) == true,
      fix.timestamp > (currentLocation?.timestamp ?? .distantPast)
    else { return }
    currentLocation = fix
    if tripOrigin == nil {
      tripOrigin = fix
      initialLocation = fix
    }
    trackLocationForDistance(fix)
    let meters = fix.distance(from: destination)
    distance = alarm?.remaining(from: meters) ?? 0
    let start = max(
      0, (initialLocation?.distance(from: destination) ?? meters) - alarmDistanceThreshold)
    progress = start > 0 ? max(0, 1 - distance / start) : 1
    if alarm?.receive(distance: meters) == true { arrive() }
  }

  private func trackLocationForDistance(_ location: CLLocation) {
    if let previous = lastValidLocation {
      let meters = location.distance(from: previous)
      guard meters >= 10 else { return }
      actualTripDistance += meters
    }
    lastValidLocation = location
  }

  func canStartTrip() async -> Bool {
    // Check subscription limits
    guard subscriptionManager.canMakeTrip() else {
      print("❌ Cannot start trip: Subscription limit reached")
      return false
    }
    return true
  }

  @discardableResult
  func startTrip() -> Bool {
    guard !isStarted, let destination, locationManager.canTrack,
      alarmDistanceThreshold.isFinite, alarmDistanceThreshold > 0
    else { return false }
    let session = ArrivalAlarm(radius: alarmDistanceThreshold)
    alarm = session
    callFailed = false
    notificationFailed = false
    actualTripDistance = 0
    lastValidLocation = nil
    tripStartTime = Date()
    isStarted = true
    locationManager.startMonitoring(destination, alarm: session)
    if let fix = locationManager.location { process(fix) }
    return true
  }

  private func arrive() {
    guard let alarm, alarm.fired, !hasReachedDestination else { return }
    hasReachedDestination = true
    distance = 0
    progress = 1
    // Keep the phone request alive briefly after background GPS shuts down.
    let delivery = BackgroundDelivery()
    locationManager.stopMonitoring()

    let content = UNMutableNotificationContent()
    content.title = "Time to wake up"
    content.body = "You’re inside your alarm radius. Get ready for your stop."
    content.sound = UNNotificationSound(named: UNNotificationSoundName("Arrival.wav"))
    content.interruptionLevel = .timeSensitive
    let request = UNNotificationRequest(
      identifier: alarm.id.uuidString, content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request) { [weak self] error in
      if error != nil {
        DispatchQueue.main.async {
          guard self?.alarm?.id == alarm.id else { return }
          self?.notificationFailed = true
        }
      }
    }
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    completedTripsCount += 1
    UserDefaults.standard.set(completedTripsCount, forKey: "completedTripsCount")
    NotificationCenter.default.post(
      name: .tripCompleted, object: nil,
      userInfo: ["count": completedTripsCount])
    Task { @MainActor in
      await subscriptionManager.recordTrip()
      NotificationCenter.default.post(name: .subscriptionUpdated, object: nil)
    }

    // Snapshot the trip before dismissal. A late response must never affect the next trip.
    let end = Date()
    let userID = Auth.auth().currentUser?.uid
    Task {
      @MainActor [
        tripStartTime, tripOrigin, destination, transportationMode,
        actualTripDistance, estimatedRestTime,
        title = locationViewModel.selectedSnoozeLaneLocation?.title
      ] in
      defer { delivery.finish() }
      var called = false
      do {
        let function = Functions.functions().httpsCallable("makeCallOnTrigger")
        function.timeoutInterval = 20
        _ = try await function.call(["tripID": alarm.id.uuidString])
        called = true
      } catch {
        print("Wake-up call unavailable: \(error.localizedDescription)")
      }
      if self.alarm?.id == alarm.id {
        self.callMade = called
        self.callFailed = !called
      }
      guard let userID, Auth.auth().currentUser?.uid == userID else { return }
      if called { Task { await self.incrementCallCount(userID: userID) } }
      guard let tripOrigin, let destination, let tripStartTime else { return }
      let origin = await LocationGeocodingManager.shared.getAddress(from: tripOrigin)
      let address = await LocationGeocodingManager.shared.getAddress(from: destination)
      let route = await DistanceCalculator.shared.calculateValidatedDistance(
        from: tripOrigin, to: destination, transportationMode: transportationMode)
      guard Auth.auth().currentUser?.uid == userID else { return }
      let trip = Trip(
        startTime: tripStartTime, endTime: end,
        origin: TripLocation(coordinate: tripOrigin.coordinate, name: origin),
        destination: TripLocation(coordinate: destination.coordinate, name: title ?? address),
        distance: max(actualTripDistance, route), duration: end.timeIntervalSince(tripStartTime),
        alarmRadius: alarm.radius, callMade: called, transportationMode: transportationMode,
        estimatedRestTime: estimatedRestTime)
      if FeatureFlags.shared.tripLogsDataSource == .firestore {
        do { try await TripLogRepository.shared.saveTrip(trip) } catch {
          print("Trip log failed: \(error.localizedDescription)")
        }
      } else {
        TripHistoryManager.shared.addTrip(trip)
      }
    }
  }

  @MainActor
  private func incrementCallCount(userID: String) async {
    let user = Firestore.firestore().collection("Users").document(userID)
    do {
      try await user.updateData(["CallCount": FieldValue.increment(Int64(1))])
      let snapshot = try await user.getDocument()
      guard Auth.auth().currentUser?.uid == userID,
        let count = snapshot.data()?["CallCount"] as? Int
      else { return }
      NotificationCenter.default.post(
        name: .callCountUpdated, object: nil,
        userInfo: ["count": count])
    } catch {
      print("Could not update call count: \(error.localizedDescription)")
    }
  }

  func stopTrip() {
    locationManager.stopMonitoring()
    alarm = nil
    isStarted = false
    callMade = false
    hasReachedDestination = false
    progress = 0
    distance = 0
    currentLocation = nil
    destination = nil
    initialLocation = nil
    tripCompleted = false
    tripStartTime = nil
    tripOrigin = nil
    NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
  }
}

private final class BackgroundDelivery {
  private var identifier = UIBackgroundTaskIdentifier.invalid

  init() {
    identifier = UIApplication.shared.beginBackgroundTask(withName: "Arrival") { [weak self] in
      self?.finish()
    }
  }

  func finish() {
    guard identifier != .invalid else { return }
    UIApplication.shared.endBackgroundTask(identifier)
    identifier = .invalid
  }
}
