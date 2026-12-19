import AudioToolbox
import MapKit
import SwiftUI
import UIKit
import UserNotifications

// MARK: - Notification Names
extension Notification.Name {
  static let showTripLimit = Notification.Name("showTripLimit")
}

// MARK: - Enums

enum TransportationMode: String, CaseIterable {
  case car = "car"
  case bus = "bus"
  case train = "tram"  // Use tram.fill for train icon

  var averageSpeed: Double {  // km/h
    switch self {
    case .car: return 60.0
    case .bus: return 25.0
    case .train: return 80.0
    }
  }

  var displayName: String {
    switch self {
    case .car: return "Car"
    case .bus: return "Bus"
    case .train: return "Train"
    }
  }
}

struct MapView: View {
  @EnvironmentObject var locationViewModel: LocationSearchViewModel
  @EnvironmentObject var locationManager: LocationManager
  @EnvironmentObject var tripProgressViewModel: TripProgressViewModel
  @Binding var mapState: MapViewState
  @Binding var alarmDistance: Double
  @Binding var showLocationSearch: Bool
  var onDestinationSelected: ((CLLocationCoordinate2D, String) -> Void)?

  @State private var mapType: MKMapType = .standard
  @AppStorage("useDarkMapStyle") private var useDarkMapStyle = true

  private var selectedDestination: CLLocationCoordinate2D? {
    locationViewModel.selectedSnoozeLaneLocation?.coordinate
  }

  // Bridge state for MapViewRepresentable (MKMapView-backed)
  @State private var selectedMapItem: MKMapItem? = nil
  @State private var showingDetails: Bool = false
  @State private var userHasInteractedWithMapBridge: Bool = false
  @State private var isFollowingUser: Bool = true
  @State private var transportationMode: TransportationMode = .car

  var body: some View {
    ZStack(alignment: .topTrailing) {
      // MKMapView-backed implementation for precise overlays (polyline, circle, pin)
      MapViewRepresentable(
        selectedMapItem: $selectedMapItem,
        showingDetails: $showingDetails,
        mapState: $mapState,
        userHasInteractedWithMap: $userHasInteractedWithMapBridge,
        alarmDistance: $alarmDistance,
        mapType: $mapType,
        isFollowingUser: $isFollowingUser,
        useDarkMapStyle: $useDarkMapStyle
      )
      .ignoresSafeArea()
      .animation(.easeInOut(duration: 0.3), value: mapState)
      .onReceive(NotificationCenter.default.publisher(for: .resetMapState)) { _ in
        if tripProgressViewModel.isStarted { tripProgressViewModel.stopTrip() }

        locationViewModel.selectedSnoozeLaneLocation = nil
        mapState = .noInput
      }

      // State-specific overlay views
      VStack {
        Spacer()

        // Location Details Card (when location is selected)
        if mapState.shouldShowLocationDetails {
          LocationDetailsCard(
            mapState: $mapState,
            title: locationViewModel.selectedSnoozeLaneLocation?.title ?? "Your stop",
            distance: calculateDistanceToDestination()
          )
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        // Alarm Settings Card (when setting alarm radius)
        if mapState.shouldShowAlarmSettings {
          AlarmSettingsCard(
            alarmDistance: $alarmDistance,
            mapState: $mapState,
            mode: $transportationMode,
            onStartTrip: {
              startTripWithProgressViewModel()
            }
          )
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        // Trip Progress Card (when trip is in progress)
        if mapState.shouldShowTripProgress {
          TripProgressCard(
            title: locationViewModel.selectedSnoozeLaneLocation?.title ?? "Your stop",
            onEndTrip: endTrip,
            tripProgressViewModel: tripProgressViewModel
          )
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.easeInOut(duration: 0.4), value: mapState)
    }
    .onChange(of: tripProgressViewModel.isStarted) { _, active in
      if active { mapState = .tripInProgress }
    }
    .onAppear {
      tripProgressViewModel.restoreIfNeeded()
      locationManager.startUpdatingLocation()
      if tripProgressViewModel.isStarted {
        alarmDistance = tripProgressViewModel.alarmDistanceThreshold
        mapState = .tripInProgress
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .mapTypeChanged)) { notif in
      if let raw = notif.userInfo?["mapType"] as? UInt, let t = MKMapType(rawValue: raw) {
        mapType = t
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .trafficToggled)) { notif in
      if let enabled = notif.userInfo?["enabled"] as? Bool {
        NotificationCenter.default.post(
          name: .updateTrafficVisibility, object: nil, userInfo: ["enabled": enabled])
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .requestLocationPermission)) { _ in
      locationManager.requestAuthorization()
    }
    .onReceive(NotificationCenter.default.publisher(for: .resetMapOverlays)) { _ in
      print("🗑️ resetMapOverlays: Received notification - clearing MKMapView overlays")
      NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
    }
    .onChange(of: locationViewModel.selectedSnoozeLaneLocation) { _, selection in
      guard !tripProgressViewModel.isStarted else { return }
      guard let selection else {
        mapState = .noInput
        return
      }
      mapState = .locationSelected
      onDestinationSelected?(selection.coordinate, selection.title ?? "Your stop")
      NotificationCenter.default.post(name: .fitMapToUserAndDestination, object: nil)
    }
  }

  private func calculateDistanceToDestination() -> Double? {
    guard let userLocation = locationManager.location,
      let destination = selectedDestination
    else { return nil }

    let destinationLocation = CLLocation(
      latitude: destination.latitude, longitude: destination.longitude)
    let distance = userLocation.distance(from: destinationLocation)

    // Ensure we return a valid distance
    return distance.isFinite ? distance : nil
  }

  private func startTripWithProgressViewModel() {
    Task { @MainActor in
      guard await tripProgressViewModel.canStartTrip() else {
        showTripLimitAlert()
        return
      }
      guard mapState == .settingAlarmRadius, let destination = selectedDestination,
        !tripProgressViewModel.isStarted
      else { return }
      let stop = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
      tripProgressViewModel.setDestination(stop, transportationMode: transportationMode.rawValue)
      tripProgressViewModel.alarmDistanceThreshold = alarmDistance
      guard tripProgressViewModel.startTrip() else { return }
      mapState = .tripInProgress
      provideHapticFeedback()
    }
  }

  private func showTripLimitAlert() {
    // Show the trip limit view as a sheet
    // This will be handled by the parent view that has access to the subscription manager
    NotificationCenter.default.post(name: .showTripLimit, object: nil)
  }

  private func endTrip() {
    tripProgressViewModel.stopTrip()
    locationViewModel.selectedSnoozeLaneLocation = nil
    mapState = .noInput
    NotificationCenter.default.post(name: .centerOnUserLocation, object: nil)
  }

  private func provideHapticFeedback() {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }
}

// MARK: - State-specific UI Components

extension View {
  fileprivate func mapPanel() -> some View {
    ViewThatFits(in: .vertical) {
      self.fixedSize(horizontal: false, vertical: true)
      ScrollView { self }
    }
    .opalCard()
    .padding()
  }
}

struct LocationDetailsCard: View {
  @Binding var mapState: MapViewState
  let title: String
  let distance: Double?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label(title, systemImage: "mappin.and.ellipse").font(.title3.bold()).lineLimit(2)
        Spacer()
        Button {
          NotificationCenter.default.post(name: .resetMapState, object: nil)
          NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title2).frame(width: 44, height: 44)
        }.accessibilityLabel("Clear destination")
      }
      if let distance {
        Text("\(DistanceFormattingManager.shared.formatDistance(distance)) away in a straight line")
          .foregroundStyle(.secondary)
      }
      Button("Set wake-up alarm") { mapState = .settingAlarmRadius }
        .buttonStyle(OpalButtonStyle())
    }
    .mapPanel()
  }
}

struct AlarmSettingsCard: View {
  @Binding var alarmDistance: Double
  @Binding var mapState: MapViewState
  @Binding var mode: TransportationMode
  let onStartTrip: () -> Void
  @EnvironmentObject private var manager: LocationManager
  @EnvironmentObject private var search: LocationSearchViewModel
  @ObservedObject private var units = DistanceFormattingManager.shared
  @Environment(\.scenePhase) private var phase
  @State private var silent = false
  @EnvironmentObject private var subscription: SubscriptionManager

  private var rest: String? {
    guard let fix = manager.location, let stop = search.selectedSnoozeLaneLocation else {
      return nil
    }
    let meters = fix.distance(from: CLLocation(latitude: stop.latitude, longitude: stop.longitude))
    if meters <= alarmDistance {
      return "Already inside the radius. Starting may wake you immediately."
    }
    let minutes = Int((meters - alarmDistance) * 0.06 / mode.averageSpeed)
    return minutes < 1
      ? "Under a minute to the alarm" : "About \(minutes) min to rest at the estimated speed"
  }

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Button {
          mapState = .locationSelected
        } label: {
          Image(systemName: "chevron.left").frame(width: 44, height: 44)
        }.accessibilityLabel("Back to destination")
        Text("Wake me before my stop").font(.headline)
        Spacer()
      }
      Text(units.formatAlarmRadius(alarmDistance))
        .font(.largeTitle.bold()).monospacedDigit().foregroundStyle(Color.laneAccent)
      Slider(value: $alarmDistance, in: 100...5000, step: 50)
        .accessibilityLabel("Alarm radius")
        .accessibilityValue(units.formatAlarmRadius(alarmDistance))
      Picker("Travel by", selection: $mode) {
        ForEach(TransportationMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
      }.pickerStyle(.segmented)
      if let rest { Text(rest).font(.subheadline).foregroundStyle(.secondary) }
      if manager.authorizationStatus == .authorizedWhenInUse {
        Button("Allow background location for trip recovery") { manager.requestAuthorization() }
          .font(.footnote.bold())
      }
      if !manager.canTrack || silent {
        Button(
          !manager.canTrack
            ? "Enable precise location in Settings" : "Enable notification sounds in Settings"
        ) {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
        }.font(.subheadline.bold())
      }
      Text("Starting requests a wake-up call to your verified number, with one possible retry. Keep Snoozelane running and online. Silent mode or Focus can mute alerts.")
        .font(.footnote).foregroundStyle(.secondary)
      if let error = subscription.errorMessage {
        Button(error + " Retry") { subscription.loadSubscription() }
      }
      Button(subscription.currentSubscription == nil ? "Checking allowance…" : "Start trip", action: onStartTrip)
        .buttonStyle(OpalButtonStyle()).disabled(!manager.canTrack || subscription.currentSubscription == nil)
    }
    .task(id: phase) {
      alarmDistance = min(5000, max(100, alarmDistance))
      let center = UNUserNotificationCenter.current()
      if await center.notificationSettings().authorizationStatus == .notDetermined {
        _ = try? await center.requestAuthorization(options: [.alert,.sound])
      }
      let settings = await center.notificationSettings()
      silent = settings.authorizationStatus != .authorized || settings.soundSetting != .enabled
    }
    .mapPanel()
  }
}

struct TripProgressCard: View {
  let title: String
  let onEndTrip: () -> Void
  @ObservedObject var tripProgressViewModel: TripProgressViewModel
  @EnvironmentObject private var manager: LocationManager
  @State private var confirmEnd = false

  var body: some View {
    let trip = tripProgressViewModel
    let reached = trip.hasReachedDestination
    VStack(alignment: .leading, spacing: 12) {
      Label(
        reached ? "Time to wake up" : title, systemImage: reached ? "bell.fill" : "location.fill"
      )
      .font(.headline).foregroundStyle(Color.laneMint).lineLimit(2)
      if reached {
        Text("You’re close to \(title)").font(.title2.bold())
        Text(trip.callStatus)
        if trip.notificationFailed {
          Text("Notification unavailable").foregroundStyle(Color.laneAccent)
        }
      } else {
        TimelineView(.periodic(from: .now, by: 5)) { context in
          if !manager.canTrack {
            Text("Tracking paused. Enable precise location in Settings.")
          } else if let fix = trip.currentLocation,
            context.date.timeIntervalSince(fix.timestamp) <= 30
          {
            Text("\(DistanceFormattingManager.shared.formatAlarmRadius(trip.distance)) to alarm")
              .font(.title.bold()).monospacedDigit()
          } else {
            Label("Waiting for a GPS signal…", systemImage: "antenna.radiowaves.left.and.right")
          }
        }
        if trip.backupUnavailable {
          Text("Backup notification unavailable. Keep the app open.").font(.footnote).foregroundStyle(Color.laneAccent)
        }
        ProgressView(value: trip.progress).tint(.laneMint)
        Text(
          "Alarm radius · \(DistanceFormattingManager.shared.formatAlarmRadius(trip.alarmDistanceThreshold))"
        )
        .font(.subheadline).foregroundStyle(.secondary)
      }
      Button(reached ? "Done" : "End trip") {
        if reached { onEndTrip() } else { confirmEnd = true }
      }.buttonStyle(OpalButtonStyle(isDestructive: !reached))
    }
    .confirmationDialog(
      "Stop tracking and cancel this alarm?", isPresented: $confirmEnd, titleVisibility: .visible
    ) {
      Button("Cancel alarm", role: .destructive, action: onEndTrip)
      Button("Keep tracking", role: .cancel) {}
    }
    .mapPanel()
  }
}

#Preview {
  MapView(
    mapState: .constant(.noInput),
    alarmDistance: .constant(482.81),
    showLocationSearch: .constant(false),
    onDestinationSelected: { coordinate, title in
      print("Preview: Destination selected: \(title) at \(coordinate)")
    }
  )
  .environmentObject(LocationSearchViewModel(locationManager: LocationManager()))
  .environmentObject(
    TripProgressViewModel(
      locationViewModel: LocationSearchViewModel(locationManager: LocationManager()))
  )
  .environmentObject(LocationManager())
}
