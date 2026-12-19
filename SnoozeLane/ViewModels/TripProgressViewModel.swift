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
import FirebaseFirestore
import FirebaseFunctions
import Foundation
import MapKit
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
  @Published private(set) var callStatus = "Requesting wake-up call…"
  private var callListener: ListenerRegistration?
  private var rider: String?
  private var authListener: AuthStateDidChangeListenerHandle?
  private var completedKey: String {
    "completedTripsCount." + (Auth.auth().currentUser?.uid ?? "signedOut")
  }

  deinit {
    if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
    callListener?.remove()
  }

  func resetCompletedTrips() {
    completedTripsCount = 0
    UserDefaults.standard.removeObject(forKey: completedKey)
  }
  private static let tripURL = URL.applicationSupportDirectory.appending(path: "active-trip.json")
  private struct SavedTrip: Codable {
    let uid: String
    let id: UUID
    let started: Date
    let radius: Double
    let latitude: Double
    let longitude: Double
    let mode: String
    let title: String?
    var originLatitude: Double?
    var originLongitude: Double?
  }

  func restoreIfNeeded() {
    guard !isStarted, let uid = Auth.auth().currentUser?.uid,
      let data = try? Data(contentsOf: Self.tripURL),
      let saved = try? JSONDecoder().decode(SavedTrip.self, from: data)
    else { return }
    guard saved.uid == uid, (-43200...0).contains(saved.started.timeIntervalSinceNow) else {
      try? FileManager.default.removeItem(at: Self.tripURL)
      UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
        saved.id.uuidString
      ])
      locationManager.stopMonitoring()
      return
    }
    let stop = CLLocation(latitude: saved.latitude, longitude: saved.longitude)
    let session = ArrivalAlarm(radius: saved.radius, id: saved.id)
    alarm = session
    rider = uid
    destination = stop
    alarmDistanceThreshold = saved.radius
    tripStartTime = saved.started
    if let latitude = saved.originLatitude, let longitude = saved.originLongitude {
      tripOrigin = CLLocation(latitude: latitude, longitude: longitude)
      initialLocation = tripOrigin
    }
    transportationMode = saved.mode
    locationViewModel.selectedSnoozeLaneLocation = SnoozeLaneLocation(
      title: saved.title, subtitle: nil, coordinate: stop.coordinate,
      placemark: MKPlacemark(coordinate: stop.coordinate))
    isStarted = true
    locationManager.startMonitoring(stop, alarm: session)
  }

  private func saveTrip(_ session: ArrivalAlarm, destination: CLLocation, uid: String) {
    let snapshot = SavedTrip(
      uid: uid, id: session.id, started: tripStartTime ?? Date(), radius: session.radius,
      latitude: destination.coordinate.latitude, longitude: destination.coordinate.longitude,
      mode: transportationMode, title: locationViewModel.selectedSnoozeLaneLocation?.title,
      originLatitude: tripOrigin?.coordinate.latitude,
      originLongitude: tripOrigin?.coordinate.longitude)
    do {
      try FileManager.default.createDirectory(
        at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
      try JSONEncoder().encode(snapshot).write(
        to: Self.tripURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      var url = Self.tripURL
      var attributes = URLResourceValues()
      attributes.isExcludedFromBackup = true
      try url.setResourceValues(attributes)
    } catch { print("Unable to persist active trip") }
  }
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
    authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
      guard let self else { return }
      if let rider = self.rider, rider != user?.uid { self.stopTrip() }
      self.completedTripsCount = UserDefaults.standard.integer(forKey: self.completedKey)
      self.restoreIfNeeded()
    }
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
      if let alarm, let rider { saveTrip(alarm, destination: destination, uid: rider) }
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
    guard !isStarted, let uid = Auth.auth().currentUser?.uid, let destination,
      locationManager.canTrack,
      alarmDistanceThreshold.isFinite, alarmDistanceThreshold > 0
    else { return false }
    let session = ArrivalAlarm(radius: alarmDistanceThreshold)
    alarm = session
    rider = uid
    tripStartTime = Date()
    saveTrip(session, destination: destination, uid: uid)
    callStatus = "Requesting wake-up call…"
    backupUnavailable = false
    callFailed = false
    notificationFailed = false
    actualTripDistance = 0
    lastValidLocation = nil
    isStarted = true
    locationManager.startMonitoring(destination, alarm: session)
    if let fix = locationManager.location { process(fix) }
    if !hasReachedDestination, let region = locationManager.monitoredRegion {
      // A one-shot system notification can still be delivered while our process is suspended.
      let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
      let request = UNNotificationRequest(
        identifier: session.id.uuidString,
        content: arrivalContent(), trigger: trigger)
      UNUserNotificationCenter.current().add(request) { [weak self] error in
        DispatchQueue.main.async {
          if self?.alarm?.id != session.id || self?.hasReachedDestination == true {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
              session.id.uuidString
            ])
          } else if error != nil {
            self?.backupUnavailable = true
          }
        }
      }
    }
    return true
  }

  @Published private(set) var backupUnavailable = false

  private func arrivalContent() -> UNMutableNotificationContent {
    let content = UNMutableNotificationContent()
    content.title = "Time to wake up"
    content.body = "You’re inside your alarm radius. Get ready for your stop."
    content.sound = UNNotificationSound(named: UNNotificationSoundName("Arrival.wav"))
    content.interruptionLevel = .timeSensitive
    return content
  }

  private func arrive() {
    guard let alarm, alarm.fired, !hasReachedDestination else { return }
    guard rider == Auth.auth().currentUser?.uid else {
      stopTrip()
      return
    }
    try? FileManager.default.removeItem(at: Self.tripURL)
    hasReachedDestination = true
    distance = 0
    progress = 1
    // Keep the phone request alive briefly after background GPS shuts down.
    let delivery = BackgroundDelivery()
    locationManager.stopMonitoring()
    if MeditationAudioManager.shared.isPlaying { MeditationAudioManager.shared.pause() }
    let center = UNUserNotificationCenter.current()
    let identifier = alarm.id.uuidString
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
    Task { @MainActor in
      let delivered = await center.deliveredNotifications()
      guard self.alarm?.id == alarm.id,
        !delivered.contains(where: { $0.request.identifier == identifier })
      else { return }
      do {
        try await center.add(
          UNNotificationRequest(identifier: identifier, content: arrivalContent(), trigger: nil))
      } catch {
        if self.alarm?.id == alarm.id { notificationFailed = true }
      }
    }
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    completedTripsCount += 1
    UserDefaults.standard.set(completedTripsCount, forKey: completedKey)
    NotificationCenter.default.post(
      name: .tripCompleted, object: nil,
      userInfo: ["count": completedTripsCount])
    // Snapshot the trip before dismissal. A late response must never affect the next trip.
    let end = Date()
    let userID = rider
    if let userID {
      callListener = Firestore.firestore().collection("Users").document(userID)
        .collection("wakeCalls").document(alarm.id.uuidString.lowercased())
        .addSnapshotListener { [weak self] doc, _ in
          guard let self, self.alarm?.id == alarm.id,
            let state = doc?.data()?["state"] as? String
          else { return }
          switch state {
          case "requested": self.callStatus = "Wake-up call requested"
          case "completed": self.callStatus = "Call ended"
          case "missed": self.callStatus = "No answer. Check your stop."
          case "failed", "canceled", "rejected", "unknown":
            self.callStatus = "Call could not be confirmed"
          case "sending": self.callStatus = "Requesting wake-up call…"
          default: break
          }
        }
    }
    Task {
      @MainActor [
        tripStartTime, tripOrigin, destination, transportationMode,
        actualTripDistance, estimatedRestTime,
        title = locationViewModel.selectedSnoozeLaneLocation?.title
      ] in
      defer { delivery.finish() }
      guard let userID, Auth.auth().currentUser?.uid == userID else { return }
      let function = Functions.functions().httpsCallable("makeCallOnTrigger")
      function.timeoutInterval = 10
      var called = false
      for attempt in 0..<3 {
        guard self.alarm?.id == alarm.id, self.rider == userID,
          Auth.auth().currentUser?.uid == userID, -end.timeIntervalSinceNow < 40
        else { break }
        do {
          let response = try await function.call([
            "tripID": alarm.id.uuidString,
            "arrivedAt": Int64(end.timeIntervalSince1970 * 1000),
            "timeZone": TimeZone.current.identifier,
          ])
          let state = (response.data as? [String: Any])?["state"] as? String
          called = ["requested", "completed", "missed"].contains(state ?? "")
          if state != "sending" { break }
        } catch {
          let code = FunctionsErrorCode(rawValue: (error as NSError).code)
          if ![FunctionsErrorCode.unavailable, .deadlineExceeded, .internal].contains(where: {
            $0 == code
          }) {
            break
          }
        }
        if attempt < 2 { try? await Task.sleep(nanoseconds: 2_000_000_000) }
      }
      if self.alarm?.id == alarm.id {
        self.callMade = called
        self.callFailed = !called
        if !called && self.callStatus == "Requesting wake-up call…" {
          self.callStatus = "Call could not be confirmed"
        }
      }
      guard Auth.auth().currentUser?.uid == userID else { return }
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
        do { try await TripLogRepository.shared.saveTrip(trip, userId: userID) } catch {
          print("Trip log failed: \(error.localizedDescription)")
        }
      } else {
        TripHistoryManager.shared.addTrip(trip)
      }
    }
  }

  func stopTrip() {
    try? FileManager.default.removeItem(at: Self.tripURL)
    if let alarm {
      let center = UNUserNotificationCenter.current()
      center.removePendingNotificationRequests(withIdentifiers: [alarm.id.uuidString])
      center.removeDeliveredNotifications(withIdentifiers: [alarm.id.uuidString])
    }
    callListener?.remove()
    callListener = nil
    if let alarm, hasReachedDestination, rider == Auth.auth().currentUser?.uid {
      Task {
        _ = try? await Functions.functions().httpsCallable("acknowledgeWakeUp").call([
          "tripID": alarm.id.uuidString
        ])
      }
    }
    rider = nil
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
