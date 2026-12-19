import MapKit
import SwiftUI

struct MapControlsView: View {
  @State private var mapType: MKMapType = {
    let savedMapType = UserDefaults.standard.string(forKey: "selectedMapType")
    switch savedMapType {
    case "Satellite":
      return .satellite
    case "Hybrid":
      return .hybrid
    default:
      return .standard
    }
  }()
  @AppStorage("useDarkMapStyle") private var useDarkMapStyle = true
  @State private var showSettings = false
  @State private var showMeditation = false
  @State private var userTrackingMode: MKUserTrackingMode = .follow
  @StateObject private var audioManager = MeditationAudioManager.shared

  @Binding var mapState: MapViewState

  @EnvironmentObject var locationManager: LocationManager

  var body: some View {
    VStack(spacing: 0) {
      Button(action: cycleMapType) { Image(systemName: mapTypeIcon) }
        .accessibilityLabel("Change map type")
      Button(action: centerOnUserLocation) { Image(systemName: "location.fill") }
        .accessibilityLabel("Center on my location")
      Button {
        useDarkMapStyle.toggle()
        UserDefaults.standard.set(useDarkMapStyle, forKey: "useDarkMapStyle")
        NotificationCenter.default.post(
          name: .updateMapStyle, object: nil,
          userInfo: ["useDarkStyle": useDarkMapStyle])
      } label: {
        Image(systemName: useDarkMapStyle ? "sun.max" : "moon")
      }
      .accessibilityLabel("Toggle map appearance")
      Divider().frame(width: 28)
      Button {
        showMeditation = true
      } label: {
        Image(systemName: "waveform").foregroundStyle(
          audioManager.isPlaying ? Color.laneMint : .white)
      }.accessibilityLabel("Relaxing sounds")
      Button {
        showSettings = true
      } label: {
        Image(systemName: "gearshape")
      }
      .accessibilityLabel("Settings")
    }
    .buttonStyle(MapToolStyle())
    .opalCard(cornerRadius: 25, padding: 3)
    .sheet(isPresented: $showSettings) {
      SettingsView()
    }
    .sheet(isPresented: $showMeditation) {
      MeditationSoundsView()
    }
    .onReceive(NotificationCenter.default.publisher(for: .resetMapState)) { _ in
      withAnimation {
        mapState = .noInput
      }
    }
  }

  // MARK: - Helper Functions

  private var mapTypeIcon: String {
    switch mapType {
    case .standard, .mutedStandard:
      return "map"
    case .satellite:
      return "globe.americas.fill"
    case .hybrid:
      return "map.fill"
    case .satelliteFlyover:
      return "globe.americas.fill"
    case .hybridFlyover:
      return "map.fill"
    @unknown default:
      return "map"
    }
  }

  private var mapTypeName: String {
    switch mapType {
    case .standard, .mutedStandard:
      return "Standard"
    case .satellite:
      return "Satellite"
    case .hybrid:
      return "Hybrid"
    case .satelliteFlyover:
      return "Satellite"
    case .hybridFlyover:
      return "Hybrid"
    @unknown default:
      return "Standard"
    }
  }

  private func cycleMapType() {
    // Update map type immediately
    let previousType = mapTypeName
    switch mapType {
    case .standard, .mutedStandard:
      mapType = .satellite
    case .satellite:
      mapType = .hybrid
    case .hybrid:
      mapType = .standard
    case .satelliteFlyover:
      mapType = .standard
    case .hybridFlyover:
      mapType = .standard
    @unknown default:
      mapType = .standard
    }

    // Save to UserDefaults for persistence
    UserDefaults.standard.set(mapTypeName, forKey: "selectedMapType")

    print("🗺️ MapControlsView - Map type changed:")
    print("   Previous: \(previousType)")
    print("   New: \(mapTypeName)")
    print("   MKMapType raw value: \(mapType.rawValue)")

    // Notify listeners that map type changed (same notification as SettingsView)
    NotificationCenter.default.post(
      name: .mapTypeChanged,
      object: nil,
      userInfo: [
        "mapType": mapType.rawValue,
        "mapTypeName": mapTypeName,
        "previousMapType": previousType,
      ]
    )

    print("✅ Map type notification posted")
  }

  private func centerOnUserLocation() {
    // Post notification to center on user location
    NotificationCenter.default.post(name: .centerOnUserLocation, object: nil)

    // Update tracking mode
    withAnimation(.easeInOut(duration: 0.3)) {
      userTrackingMode = .follow
    }
  }

}

#Preview {
  MapControlsView(mapState: .constant(.noInput))
    .environmentObject(LocationManager())
    .padding()
    .background(Color.laneSurface)
}

private struct MapToolStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.title3).foregroundStyle(.white)
      .frame(width: 46, height: 46).contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.55 : 1)
  }
}
