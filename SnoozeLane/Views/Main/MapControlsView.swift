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
    @State private var useDarkMapStyle: Bool =
        UserDefaults.standard.object(forKey: "useDarkMapStyle") as? Bool ?? true
    @State private var showSettings = false
    @State private var showMeditation = false
    @State private var userTrackingMode: MKUserTrackingMode = .follow
    @StateObject private var audioManager = MeditationAudioManager.shared

    @Binding var mapState: MapViewState

    @EnvironmentObject var locationManager: LocationManager

    var body: some View {
        VStack(spacing: 12) {
            // Map Type Button
            Button(action: {
                cycleMapType()
            }) {
                Image(systemName: mapTypeIcon)
                    .font(.title2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.orange, Color("MainOrange")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    )
            }
            .transition(.scale.combined(with: .opacity))

            // Location Button
            Button(action: {
                withAnimation(.easeInOut(duration: 0.1)) {
                    // Brief flash effect
                }
                centerOnUserLocation()
            }) {
                Image(systemName: userTrackingMode == .follow ? "location.fill" : "location")
                    .font(.title2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.orange, Color("MainOrange")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    )
            }
            .transition(.scale.combined(with: .opacity))
            .scaleEffect(userTrackingMode == .follow ? 1.0 : 1.1)
            .overlay(
                // Active state indicator when not following
                Circle()
                    .stroke(
                        userTrackingMode == .follow ? Color.clear : Color.blue, lineWidth: 2
                    )
                    .scaleEffect(userTrackingMode == .follow ? 1.0 : 1.2)
                    .opacity(userTrackingMode == .follow ? 0.0 : 0.8)
            )
            .overlay(
                // Pulsing animation when not following
                Circle()
                    .stroke(
                        userTrackingMode == .follow ? Color.clear : Color.blue.opacity(0.3),
                        lineWidth: 1
                    )
                    .scaleEffect(userTrackingMode == .follow ? 1.0 : 1.4)
                    .opacity(userTrackingMode == .follow ? 0.0 : 0.6)
                    .animation(
                        userTrackingMode == .follow
                            ? nil
                            : Animation.easeInOut(duration: 1.5).repeatForever(autoreverses: true),
                        value: userTrackingMode
                    )
            )
            .animation(.easeInOut(duration: 0.2), value: userTrackingMode)

            // Dark Theme Toggle Button
            Button(action: {
                withAnimation(.easeInOut(duration: 0.2)) {
                    useDarkMapStyle.toggle()
                    // Save preference to UserDefaults
                    UserDefaults.standard.set(useDarkMapStyle, forKey: "useDarkMapStyle")
                    // Post notification to update map style
                    NotificationCenter.default.post(
                        name: .updateMapStyle,
                        object: nil,
                        userInfo: ["useDarkStyle": useDarkMapStyle]
                    )
                }
            }) {
                Image(systemName: useDarkMapStyle ? "moon.fill" : "sun.max.fill")
                    .font(.title2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.orange, Color("MainOrange")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    )
            }
            .transition(.scale.combined(with: .opacity))

            // Meditation Button
            Button(action: {
                showMeditation = true
            }) {
                ZStack {
                    Image(systemName: audioManager.isPlaying ? "waveform" : "waveform")
                        .font(.title2)
                        .foregroundStyle(
                            audioManager.isPlaying
                                ? LinearGradient(
                                    colors: [Color("GlowOrange"), Color("MainOrange")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [Color.orange, Color("MainOrange")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                        )
                    
                    // Playing indicator
                    if audioManager.isPlaying {
                        Circle()
                            .stroke(Color("GlowOrange").opacity(0.4), lineWidth: 2)
                            .frame(width: 44, height: 44)
                            .scaleEffect(1.2)
                            .opacity(0.6)
                    }
                }
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                        .shadow(color: audioManager.isPlaying ? Color("MainOrange").opacity(0.3) : Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                )
            }
            .transition(.scale.combined(with: .opacity))

            // Settings Button
            Button(action: {
                showSettings = true
            }) {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.orange, Color("MainOrange")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    )
            }
            .transition(.scale.combined(with: .opacity))

            // Cancel Trip/Destination Button - Only show when destination is selected
            if mapState != .noInput {
                Button(action: {
                    cancelTripOrDestination()
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.white)  // White X on red gradient background
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.red, Color(red: 0.6, green: 0.1, blue: 0.1),
                                        ],  // Red to maroon
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        )
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: mapState)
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
        case .standard:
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
        case .standard:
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
        case .standard:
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

    private func cancelTripOrDestination() {
        // Post notification to reset map state
        NotificationCenter.default.post(name: .resetMapState, object: nil)

        // Post notification to clear map overlays
        NotificationCenter.default.post(name: .clearMapOverlays, object: nil)

        withAnimation(.easeInOut(duration: 0.3)) {
            mapState = .noInput
        }
    }
}

#Preview {
    MapControlsView(mapState: .constant(.noInput))
        .environmentObject(LocationManager())
        .padding()
        .background(Color(red: 0.08, green: 0.09, blue: 0.12))
}
