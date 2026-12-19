import Combine
import CoreLocation
import Foundation

// MARK: - Location Manager
final class LocationManager: NSObject, ObservableObject {
  // MARK: - Properties
  @Published private(set) var location: CLLocation? = nil
  @Published var authorizationStatus: CLAuthorizationStatus? = nil
  @Published var showLocationDeniedAlert = false
  @Published var locationAccuracy: CLAccuracyAuthorization? = nil

  private let locationManager = CLLocationManager()
  private var lastProcessedLocation: CLLocation?
  private var lastProcessedTime: Date?
  private var minimumDistanceThreshold: CLLocationDistance = 30  // meters
  private var minimumTimeThreshold: TimeInterval = 60  // seconds
  private var calculatedDistance: Double = 0.0

  var userHasInteractedWithMap = false
  let fixes = PassthroughSubject<CLLocation, Never>()
  let entries = PassthroughSubject<String, Never>()
  private(set) var monitoredRegion: CLCircularRegion?
  private var trackingTrip = false

  var canTrack: Bool {
    (authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways)
      && locationAccuracy == .fullAccuracy
  }
  weak var locationSearchViewModel: LocationSearchViewModel?

  static let shared = LocationManager()

  // MARK: - Initialization
  override init() {
    super.init()
    setupLocationManager()
  }

  private func setupLocationManager() {
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyBest
    locationManager.activityType = .otherNavigation
    locationManager.allowsBackgroundLocationUpdates = false
    locationManager.pausesLocationUpdatesAutomatically = false
    locationManager.showsBackgroundLocationIndicator = true

    authorizationStatus = locationManager.authorizationStatus
    locationAccuracy = locationManager.accuracyAuthorization


  }

  // MARK: - Authorization
  func requestAuthorization() {
    if locationManager.authorizationStatus == .authorizedWhenInUse {
      locationManager.requestAlwaysAuthorization()
    } else {
      locationManager.requestWhenInUseAuthorization()
    }
  }

  // MARK: - Location Updates
  func startUpdatingLocation() {
    if locationManager.authorizationStatus == .notDetermined {
      locationManager.requestWhenInUseAuthorization()
      return
    }
    locationManager.startUpdatingLocation()
  }

  func stopUpdatingLocation() {
    locationManager.stopUpdatingLocation()
  }

  // MARK: - Distance Calculations
  private func calculateThresholds(for location: CLLocation) {
    let speed = location.speed
    if speed > 10 {  // Moving fast
      minimumDistanceThreshold = 50
      minimumTimeThreshold = 30
    } else {  // Moving slow or stationary
      minimumDistanceThreshold = 30
      minimumTimeThreshold = 60
    }
  }

  func calculateDistance(to destination: CLLocationCoordinate2D) {
    guard let currentLocation = location else { return }
    let destinationLocation = CLLocation(
      latitude: destination.latitude, longitude: destination.longitude)
    calculatedDistance = currentLocation.distance(from: destinationLocation)
  }

  func calculateDistanceToDestination(
    from location: CLLocation, to destination: CLLocationCoordinate2D
  ) {
    let destinationLocation = CLLocation(
      latitude: destination.latitude, longitude: destination.longitude)
    calculatedDistance = location.distance(from: destinationLocation)
  }

  func getCalculatedDistance() -> Double {
    return calculatedDistance
  }

  // MARK: - Region Monitoring
  func startMonitoring(_ location: CLLocation, alarm: ArrivalAlarm) {
    stopMonitoring()
    trackingTrip = true
    locationManager.allowsBackgroundLocationUpdates = true
    startUpdatingLocation()
    guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self),
      alarm.radius <= locationManager.maximumRegionMonitoringDistance
    else { return }
    let region = CLCircularRegion(
      center: location.coordinate, radius: alarm.radius,
      identifier: alarm.id.uuidString)
    region.notifyOnExit = false
    monitoredRegion = region
    locationManager.startMonitoring(for: region)
    locationManager.requestState(for: region)
  }

  func stopMonitoring() {
    trackingTrip = false
    locationManager.allowsBackgroundLocationUpdates = false
    for region in locationManager.monitoredRegions
    where region.identifier == "DestinationRegion" || UUID(uuidString: region.identifier) != nil {
      locationManager.stopMonitoring(for: region)
    }
    if let region = monitoredRegion { locationManager.stopMonitoring(for: region) }
    monitoredRegion = nil
  }

  // MARK: - Map Management
  func clearMapElements() {
    userHasInteractedWithMap = false
    NotificationCenter.default.post(name: .didClearMapElements, object: nil)
  }

  func centerOnUserLocation() {
    guard let currentLocation = location else { return }
    updateMapRegion(with: currentLocation)
  }

  func updateMapRegion(with location: CLLocation) {
    NotificationCenter.default.post(name: .didUpdateLocation, object: location)
  }

  func userInteractedWithMap() {
    userHasInteractedWithMap = true
  }
}

// MARK: - CLLocationManagerDelegate
extension LocationManager: CLLocationManagerDelegate {
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    authorizationStatus = manager.authorizationStatus
    locationAccuracy = manager.accuracyAuthorization

    switch manager.authorizationStatus {
    case .authorizedWhenInUse, .authorizedAlways:
      if manager.accuracyAuthorization == .fullAccuracy {
        locationManager.startUpdatingLocation()
      } else {
        // Handle reduced accuracy
        print("⚠️ Precise location access not granted")
        // You might want to show an alert or message to the user
      }
    case .denied, .restricted:
      showLocationDeniedAlert = true
      stopUpdatingLocation()
    case .notDetermined:
      break
    @unknown default:
      print("⚠️ Unknown authorization status")
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let location = locations.last, location.horizontalAccuracy >= 0 else { return }

    // Map redraws can be throttled. Alarm checks need every fix in the batch.
    if trackingTrip && canTrack {
      for fix in locations { fixes.send(fix) }
    }

    // Update thresholds based on movement
    calculateThresholds(for: location)

    let shouldProcessUpdate =
      lastProcessedLocation == nil
      || location.distance(from: lastProcessedLocation!) > minimumDistanceThreshold
      || Date().timeIntervalSince(lastProcessedTime!) > minimumTimeThreshold

    if shouldProcessUpdate {
      self.location = location
      self.lastProcessedLocation = location
      self.lastProcessedTime = Date()

      if !userHasInteractedWithMap {
        updateMapRegion(with: location)
      }

      // Notify that location has changed significantly to refresh polyline
      NotificationCenter.default.post(name: .userLocationChanged, object: location)
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    if let error = error as? CLError {
      switch error.code {
      case .denied:
        showLocationDeniedAlert = true
        print("🚫 Location access denied")
      case .locationUnknown:
        print("📍 Location unknown, waiting for update")
      case .promptDeclined:
        print("❌ Location prompt declined by user")
      case .rangingUnavailable:
        print("⚠️ Ranging unavailable")
      default:
        print("⚠️ Other Core Location error: \(error.localizedDescription)")
      }
    } else {
      print("❌ Other error: \(error.localizedDescription)")
    }
  }

  func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
    if state == .inside { locationManager(manager, didEnterRegion: region) }
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    guard canTrack, region.identifier == monitoredRegion?.identifier else { return }
    entries.send(region.identifier)
  }
}

// MARK: - Notification Names
extension Notification.Name {
  static let userLocationChanged = Notification.Name("userLocationChanged")
}
