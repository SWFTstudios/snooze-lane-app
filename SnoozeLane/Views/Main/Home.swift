import AudioToolbox
import Combine
import CoreLocation
import Foundation
import MapKit
import SwiftUI

struct Home: View {
    @State private var mapState: MapViewState = .noInput
    @State private var alarmDistance: Double =
        UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters") > 0
        ? UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters") : 500.0
    @State private var showSearchModal = false
    @State private var showAddDestinationModal = false
    @State private var showEditDestinationModal = false
    @State private var selectedDestinationForEdit: QuickDestination?
    @State private var showTripLimitModal = false
    @State private var showAdminAlert = false

    @EnvironmentObject var locationViewModel: LocationSearchViewModel
    @EnvironmentObject var tripProgressViewModel: TripProgressViewModel
    @EnvironmentObject var loginViewModel: LoginViewModel
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var windowSharedModel: WindowSharedModel
    @EnvironmentObject var subscriptionManager: SubscriptionManager

    @StateObject private var quickDestinationsManager = QuickDestinationsManager.shared  // TODO: Fix compilation order

    var body: some View {
        ZStack {
            // Main Map View - Full Screen Background
            MapView(
                mapState: $mapState,
                alarmDistance: $alarmDistance,
                showLocationSearch: $showSearchModal,
                onDestinationSelected: { coordinate, title in
                    // Handle destination selection from MapView
                    handleDestinationSelected(coordinate: coordinate, title: title)
                }
            )
            .environmentObject(locationManager)

            // Persistent Google Ads Banner and Subscription Status at the Top
            VStack(spacing: 0) {
                // Google AdMob Banner (only show for free users)
                if subscriptionManager.currentSubscription?.subscriptionType == .free {
                    BannerAd(unitID: "ca-app-pub-2382471766301173/6160219590")  // Production ad unit ID
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)  // Standard banner height
                        .background(
                            Rectangle()
                                .fill(Color.white.opacity(0.95))
                                .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                        )
                        .clipped()  // Ensure content doesn't overflow
                }

                // Subscription Status (only show for free users)
                if subscriptionManager.currentSubscription?.subscriptionType == .free {
                    SubscriptionStatusView()
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 12)  // Increased bottom padding for better spacing
                }

                // Admin Button (temporary for testing)
                if subscriptionManager.currentSubscription?.subscriptionType != .admin {
                    Button(action: {
                        showAdminAlert = true
                    }) {
                        HStack {
                            Image(systemName: "crown.fill")
                                .foregroundColor(.yellow)
                            Text("Set Admin Account")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(20)
                    }
                    .padding(.bottom, 8)
                }

                Spacer()
            }
            .zIndex(1)  // Ensure banner is above map

            // Map Controls and Search Bar VStack - positioned at bottom right
            VStack(spacing: 0) {
                Spacer()
                
                HStack {
                    Spacer()
                    // Map Controls VStack - positioned high enough to avoid bottom overlays
                    // Bottom padding accounts for: search bar (50) + spacing (12) + bottom overlay space (120) + safe area (20)
                    MapControlsView(mapState: $mapState)
                        .environmentObject(locationManager)
                        .padding(.trailing, 16)
                        .padding(.bottom, mapState.shouldShowSearchBar ? 202 : 140) // Adjust based on search bar visibility
                }
                
                // Search Bar - pinned to bottom
                if mapState.shouldShowSearchBar {
                    Button(action: {
                        showSearchModal = true
                    }) {
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.gray)
                                .padding(.leading, 15)

                            Text("Where To?")
                                .foregroundColor(.gray)
                                .padding(.leading, 8)

                            Spacer()

                            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                                .foregroundColor(.gray)
                                .padding(.trailing, 15)
                        }
                        .frame(height: 50)
                        .background(
                            Capsule()
                                .fill(Color.white)
                                .shadow(radius: 5)
                        )
                        .padding(.horizontal)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .allowsHitTesting(true)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.easeInOut(duration: 0.3), value: mapState)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 20)
            .zIndex(2) // Ensure controls and search bar are above map
        }
        .onReceive(NotificationCenter.default.publisher(for: .defaultAlarmRadiusChanged)) {
            notification in
            if let userInfo = notification.userInfo, let newRadius = userInfo["radius"] as? Double {
                alarmDistance = newRadius
                print("🔔 Home view updated to new default alarm radius: \(newRadius)m")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showTripLimit)) { _ in
            showTripLimitModal = true
        }
        .sheet(isPresented: $showSearchModal) {
            // Enhanced Search Modal View
            ZStack {
                // Background to capture all touches
                Color.clear
                    .contentShape(Rectangle())
                    .allowsHitTesting(true)

                VStack(spacing: 16) {
                    // Header
                    HStack {
                        Text("Search Destinations")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Spacer()

                        Button(action: {
                            showSearchModal = false
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top)
                    .contentShape(Rectangle())
                    .allowsHitTesting(true)

                    // Search Bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.white.opacity(0.7))
                            .padding(.leading, 12)

                        TextField("Search destinations...", text: $locationViewModel.queryFragment)
                            .font(.system(size: 18, weight: .medium))
                            .textFieldStyle(PlainTextFieldStyle())
                            .foregroundColor(.white)
                            .placeholder(when: locationViewModel.queryFragment.isEmpty) {
                                Text("Search destinations...")
                                    .foregroundColor(.white.opacity(0.5))
                                    .font(.system(size: 18, weight: .medium))
                            }

                        if !locationViewModel.queryFragment.isEmpty {
                            Button(action: {
                                locationViewModel.queryFragment = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.white.opacity(0.7))
                            }
                            .padding(.trailing, 12)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .cornerRadius(12)
                    .padding(.horizontal)

                    // Quick Destinations or Search Results
                    if locationViewModel.queryFragment.isEmpty {
                        // Quick Destination Options
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Text("Quick Destinations")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                Spacer()

                                Button(action: {
                                    // Close the search modal first, then show the add destination modal
                                    showSearchModal = false
                                    // Use a slight delay to ensure the search modal is dismissed before showing the add destination modal
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                        showAddDestinationModal = true
                                    }
                                }) {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.title3)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .contentShape(Rectangle())
                                .allowsHitTesting(true)
                                .disabled(quickDestinationsManager.isAtMaxCapacity())
                            }
                            .padding(.horizontal)

                            // Display quick destinations from manager
                            ForEach(quickDestinationsManager.quickDestinations) { destination in
                                QuickDestinationRow(
                                    destination: destination,
                                    action: {
                                        // Set destination from quick destination
                                        handleDestinationSelected(
                                            coordinate: destination.coordinate,
                                            title: destination.title
                                        )
                                    },
                                    onEdit: {
                                        // Dismiss search modal and show edit modal
                                        showSearchModal = false
                                        selectedDestinationForEdit = destination
                                        showEditDestinationModal = true
                                    },
                                    onDelete: {
                                        Task {
                                            try? await quickDestinationsManager
                                                .deleteQuickDestination(
                                                    destination)
                                        }
                                    }
                                )
                            }

                            // Show message if no destinations
                            if quickDestinationsManager.quickDestinations.isEmpty {
                                VStack(spacing: 12) {
                                    Image(systemName: "mappin.circle")
                                        .font(.system(size: 32))
                                        .foregroundColor(.white.opacity(0.6))

                                    Text("No Quick Destinations")
                                        .font(.subheadline)
                                        .foregroundColor(.white.opacity(0.8))

                                    Text("Add your frequently visited places")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                            }
                        }
                        .padding(.top)
                    } else {
                        // Location Search Results
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                if locationViewModel.results.isEmpty
                                    && !locationViewModel.queryFragment.isEmpty
                                {
                                    Text(
                                        "No results found for \"\(locationViewModel.queryFragment)\""
                                    )
                                    .foregroundColor(.white.opacity(0.7))
                                    .padding()
                                } else {
                                    ForEach(locationViewModel.results, id: \.self) { result in
                                        LocationSearchResultsCell(
                                            title: result.title,
                                            subtitle: result.subtitle
                                        )
                                        .onTapGesture {
                                            // Select the location (handles annotation, overlays, and fitting)
                                            print("Search result selected: \(result.title)")
                                            locationViewModel.selectLocation(result)

                                            // Update map state and close modal
                                            withAnimation(.easeInOut(duration: 0.25)) {
                                                mapState = .locationSelected
                                                showSearchModal = false
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Spacer()
                }
            }
            .opalBackground()
            .contentShape(Rectangle())
            .allowsHitTesting(true)
            .presentationDetents([.medium, .large])
        }

        // Add/Edit Quick Destination Modal
        .sheet(
            isPresented: Binding(
                get: { showAddDestinationModal || showEditDestinationModal },
                set: { newValue in
                    if !newValue {
                        showAddDestinationModal = false
                        showEditDestinationModal = false
                        selectedDestinationForEdit = nil
                    }
                }
            )
        ) {
            if showEditDestinationModal, let destination = selectedDestinationForEdit {
                QuickDestinationEditView(
                    quickDestinationsManager: quickDestinationsManager,
                    editingDestination: destination
                )
            } else {
                QuickDestinationEditView(quickDestinationsManager: quickDestinationsManager)
            }
        }
        // Trip Limit Modal
        .sheet(isPresented: $showTripLimitModal) {
            TripLimitView {
                showTripLimitModal = false
            }
        }
        // Admin Alert
        .alert("Set Admin Account", isPresented: $showAdminAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Set Admin", role: .destructive) {
                Task {
                    await subscriptionManager.setAdminAccount()
                }
            }
        } message: {
            Text("This will set your account as admin with unlimited trips. Are you sure?")
        }
    }

    // MARK: - Helper Functions

    private func provideHapticFeedback() {
        // Simple haptic feedback using system sound
        AudioServicesPlaySystemSound(1104)  // Light impact sound
    }

    private func handleDestinationSelected(coordinate: CLLocationCoordinate2D, title: String) {
        // Close the search modal if it's open
        showSearchModal = false

        // Update the map state to show location details
        withAnimation(.easeInOut(duration: 0.3)) {
            mapState = .locationSelected
        }

        // Provide haptic feedback
        provideHapticFeedback()

        print("Destination selected: \(title) at \(coordinate)")

        // Set the selected location in the LocationSearchViewModel to enable map overlays
        locationViewModel.selectedSnoozeLaneLocation = SnoozeLaneLocation(
            title: title,
            subtitle: nil,
            coordinate: coordinate,
            placemark: MKPlacemark(coordinate: coordinate)
        )

        // Trigger the exact same map behavior as search selection
        DispatchQueue.main.async {
            print("🚀 QUICK DESTINATION: POSTING NOTIFICATIONS TO UPDATE MAP:")

            // Post notification to add destination annotation to the map
            print("   📍 Posting addDestinationAnnotation notification...")
            NotificationCenter.default.post(
                name: .addDestinationAnnotation,
                object: nil,
                userInfo: [
                    "coordinate": coordinate,
                    "title": title,
                    "subtitle": nil,
                ]
            )
            print("   ✅ addDestinationAnnotation notification posted")

            // Post notification to update overlays (circle and polyline)
            print("   📍 Posting updateCircle notification...")
            NotificationCenter.default.post(
                name: .updateCircle,
                object: nil,
                userInfo: [
                    "coordinate": coordinate,
                    "radius": alarmDistance,  // Use the current alarm distance setting
                ]
            )
            print("   ✅ updateCircle notification posted")

            // Post notification to fit map to show both user and destination
            print("   📍 Posting fitMapToUserAndDestination notification...")
            NotificationCenter.default.post(
                name: .fitMapToUserAndDestination,
                object: nil
            )
            print("   ✅ fitMapToUserAndDestination notification posted")

            // Post notification to update map state to locationSelected
            print("   📍 Posting locationSelected notification...")
            NotificationCenter.default.post(
                name: .locationSelected,
                object: nil
            )
            print("   ✅ locationSelected notification posted")

            print("🎯 QUICK DESTINATION: ALL NOTIFICATIONS POSTED - MAP SHOULD UPDATE NOW")
        }

        // Get route if we have current location
        if let currentLocation = locationManager.location {
            let sourceCoordinate = CLLocationCoordinate2D(
                latitude: currentLocation.coordinate.latitude,
                longitude: currentLocation.coordinate.longitude
            )
            let destinationCoordinate = CLLocationCoordinate2D(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )

            locationViewModel.getDestinationRoute(from: sourceCoordinate, to: destinationCoordinate)
            { route, distance, error in
                if let error = error {
                    print(
                        "DEBUG: Failed to get destination route with error \(error.localizedDescription)"
                    )
                    return
                }
                guard let route = route, let distance = distance else { return }

                print("✅ Route obtained for quick destination: \(distance)m")
                // The route will automatically update the map overlays
            }
        }
    }
}

// Interactive Quick Destination Button
struct QuickDestinationButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                ZStack {
                    Circle()
                        .fill(color)
                        .frame(width: 40, height: 40)

                    Image(systemName: icon)
                        .resizable()
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)

                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.8))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundColor(.white.opacity(0.7))
                    .font(.system(size: 14, weight: .medium))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.6))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.7), lineWidth: 1)
            )
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal)
        .scaleEffect(1.0)
        .animation(.easeInOut(duration: 0.1), value: true)
    }
}

// MARK: - Extensions
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content
    ) -> some View {

        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

struct Home_Previews: PreviewProvider {
    static var previews: some View {
        Home()
            .environmentObject(LocationSearchViewModel(locationManager: LocationManager()))
            .environmentObject(
                TripProgressViewModel(
                    locationViewModel: LocationSearchViewModel(locationManager: LocationManager()))
            )
            .environmentObject(LoginViewModel())
            .environmentObject(LocationManager())
            .environmentObject(WindowSharedModel())
    }
}
