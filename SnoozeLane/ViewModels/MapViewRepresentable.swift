import MapKit
import SwiftUI

struct MapViewRepresentable: UIViewRepresentable {
    // Bindings to manage state between SwiftUI and UIKit
    @Binding var selectedMapItem: MKMapItem?
    @Binding var showingDetails: Bool
    @Binding var mapState: MapViewState
    @Binding var userHasInteractedWithMap: Bool
    @Binding var alarmDistance: Double
    @Binding var mapType: MKMapType
    @Binding var isFollowingUser: Bool
    @Binding var useDarkMapStyle: Bool

    // EnvironmentObjects to access shared data
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var locationViewModel: LocationSearchViewModel

    func makeCoordinator() -> MapCoordinator {
        return MapCoordinator(parent: self, isFollowingUser: $isFollowingUser)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator

        // Configure the map with new configuration
        let config = MKStandardMapConfiguration()
        config.emphasisStyle = useDarkMapStyle ? .muted : .default
        config.showsTraffic = false

        // Apply dark theme styling
        if useDarkMapStyle {
            config.pointOfInterestFilter = MKPointOfInterestFilter(excluding: [
                .airport, .bank, .hospital, .school,
            ])
            mapView.tintColor = .orange
            mapView.overrideUserInterfaceStyle = .dark
        } else {
            mapView.overrideUserInterfaceStyle = .light
        }

        // Set the configuration
        mapView.preferredConfiguration = config
        mapView.mapType = mapType

        // Configure the map view
        mapView.userTrackingMode = .follow
        mapView.showsUserLocation = true
        mapView.tintColor = .orange

        // Ensure isFollowingUser is true on initial load
        context.coordinator.isFollowingUser.wrappedValue = true

        // Add compass and scale bar
        mapView.showsCompass = true
        mapView.showsScale = true

        // Add the SwiftUI gesture to the UIViewRepresentable
        let longPressGesture = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(context.coordinator.handleLongPress))
        longPressGesture.minimumPressDuration = 0.5  // Set to 0.5 seconds as requested
        mapView.addGestureRecognizer(longPressGesture)

        // Add double tap gesture to clear overlays and recenter
        let doubleTapGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(context.coordinator.handleDoubleTap))
        doubleTapGesture.numberOfTapsRequired = 2
        doubleTapGesture.numberOfTouchesRequired = 1
        mapView.addGestureRecognizer(doubleTapGesture)

        // Store reference to mapView in coordinator
        context.coordinator.mapView = mapView

        return mapView
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        print("🗺️ updateUIView called - mapState: \(mapState)")
        // Update map type if changed
        if uiView.mapType != mapType {
            uiView.mapType = mapType
        }

        // Update dark style if changed
        if uiView.overrideUserInterfaceStyle != (useDarkMapStyle ? .dark : .light) {
            uiView.overrideUserInterfaceStyle = useDarkMapStyle ? .dark : .light
            // Reconfigure map with new style
            let config = MKStandardMapConfiguration()
            config.emphasisStyle = useDarkMapStyle ? .muted : .default
            config.showsTraffic = false
            uiView.preferredConfiguration = config
        }

        // Update UI elements based on map state
        updateMapUI(uiView)

        // ✅ SIMPLE RULE: Only show overlays if we have a destination AND we're not in noInput state
        if mapState != .noInput,
           let coordinate = locationViewModel.selectedSnoozeLaneLocation?.coordinate {
            print("🗺️ updateUIView: Showing overlays for destination: \(coordinate)")
            context.coordinator.updateOverlays(for: coordinate, radius: alarmDistance)
        } else {
            print("🗺️ updateUIView: Clearing overlays - mapState: \(mapState), hasDestination: \(locationViewModel.selectedSnoozeLaneLocation != nil)")
            // ✅ Explicitly clear overlays when we shouldn't show them
            context.coordinator.clearOverlays()
        }
    }

    private func updateMapUI(_ mapView: MKMapView) {
        // Update tracking mode
        if mapState == .noInput && !userHasInteractedWithMap {
            mapView.setUserTrackingMode(.follow, animated: true)
        }

        // Update UI elements visibility
        let shouldShowUI = mapState != .noInput
        mapView.showsCompass = shouldShowUI
        mapView.showsScale = shouldShowUI
    }
}

extension MapViewRepresentable {
    class MapCoordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        let parent: MapViewRepresentable
        private var circleOverlay: MKCircle?
        private var userToDestinationLine: MKPolyline?
        var isFollowingUser: Binding<Bool>
        weak var mapView: MKMapView?

        init(parent: MapViewRepresentable, isFollowingUser: Binding<Bool>) {
            self.parent = parent
            self.isFollowingUser = isFollowingUser
            super.init()

            NotificationCenter.default.addObserver(
                self, selector: #selector(handleUpdateCircle(_:)), name: .updateCircle, object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleClearMapOverlays(_:)), name: .clearMapOverlays,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(centerOnUserLocation), name: .centerOnUserLocation,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleUserLocationChanged(_:)),
                name: .userLocationChanged,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleFitMapToUserAndDestination(_:)),
                name: .fitMapToUserAndDestination,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleAddDestinationAnnotation(_:)),
                name: .addDestinationAnnotation,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleLocationSelected(_:)),
                name: .locationSelected,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleUpdateTrafficVisibility(_:)),
                name: .updateTrafficVisibility,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleUpdateMapType(_:)),
                name: .updateMapType,
                object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(handleUpdateMapStyle(_:)),
                name: .updateMapStyle,
                object: nil)
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
            cleanup()
        }

        @objc func handleUpdateTrafficVisibility(_ notification: Notification) {
            if let enabled = notification.userInfo?["enabled"] as? Bool {
                if let mapView = mapView,
                    let std = mapView.preferredConfiguration as? MKStandardMapConfiguration
                {
                    std.showsTraffic = enabled
                    mapView.preferredConfiguration = std
                }
            }
        }

        @objc func handleUpdateMapType(_ notification: Notification) {
            print("🗺️ MapViewRepresentable: Received updateMapType notification")
            print("🗺️ Notification userInfo: \(notification.userInfo ?? [:])")
            
            if let mapTypeRawValue = notification.userInfo?["mapType"] as? Int {
                print("🗺️ MapViewRepresentable: mapTypeRawValue = \(mapTypeRawValue)")
                
                if let newMapType = MKMapType(rawValue: UInt(mapTypeRawValue)) {
                    DispatchQueue.main.async {
                        if let mapView = self.mapView {
                            mapView.mapType = newMapType
                            self.parent.mapType = newMapType
                            print("🗺️ MapViewRepresentable: Map type successfully updated to: \(newMapType)")
                        } else {
                            print("🗺️ MapViewRepresentable: mapView is nil!")
                        }
                    }
                } else {
                    print("🗺️ MapViewRepresentable: Failed to create MKMapType from rawValue: \(mapTypeRawValue)")
                }
            } else {
                print("🗺️ MapViewRepresentable: No mapType in userInfo or wrong type")
            }
        }

        @objc func handleUpdateMapStyle(_ notification: Notification) {
            if let useDarkStyle = notification.userInfo?["useDarkStyle"] as? Bool {
                DispatchQueue.main.async {
                    if let mapView = self.mapView {
                        // Update the parent's useDarkMapStyle binding
                        self.parent.useDarkMapStyle = useDarkStyle

                        // Apply the dark style to the map
                        mapView.overrideUserInterfaceStyle = useDarkStyle ? .dark : .light

                        // Reconfigure map with new style
                        let config = MKStandardMapConfiguration()
                        config.emphasisStyle = useDarkStyle ? .muted : .default
                        config.showsTraffic = false
                        mapView.preferredConfiguration = config

                        print("🗺️ Map style updated to: \(useDarkStyle ? "dark" : "light")")
                    }
                }
            }
        }

        private func cleanup() {
            clearOverlays()
        }

        func clearOverlays() {
            guard let mapView = mapView else { 
                print("🗑️ clearOverlays: No mapView available")
                return 
            }
            
            print("🗑️ clearOverlays: Removing \(mapView.overlays.count) overlays from map")
            
            // ✅ Remove all overlays from the map
            mapView.removeOverlays(mapView.overlays)
            
            // ✅ Clear our references to specific overlays
            circleOverlay = nil
            userToDestinationLine = nil
            
            print("✅ clearOverlays: All overlays removed and references cleared")
        }

        @objc func handleUpdateCircle(_ notification: Notification) {
            print("🗺️ MAP: Received updateCircle notification")
            print("   📍 UserInfo: \(notification.userInfo ?? [:])")

            if let userInfo = notification.userInfo,
                let coordinate = userInfo["coordinate"] as? CLLocationCoordinate2D,
                let radius = userInfo["radius"] as? Double
            {
                print("✅ MAP: Updating overlays with coordinate: \(coordinate), radius: \(radius)")
                updateOverlays(for: coordinate, radius: radius)
            } else {
                print("❌ MAP: Invalid userInfo in updateCircle notification")
            }
        }

        @objc func handleClearMapOverlays(_ notification: Notification) {
            print("🗑️ handleClearMapOverlays: Starting complete cleanup")
            
            // ✅ Clear all overlays (polylines and circles)
            clearOverlays()
            
            // ✅ Clear any non-user annotations (destination pins, etc.)
            guard let mapView = mapView else { 
                print("⚠️ handleClearMapOverlays: No mapView available")
                return 
            }
            
            let nonUserAnnotations = mapView.annotations.filter { !($0 is MKUserLocation) }
            if !nonUserAnnotations.isEmpty {
                mapView.removeAnnotations(nonUserAnnotations)
                print("🗑️ Removed \(nonUserAnnotations.count) destination annotations")
            }
            
            // ✅ Also clear the selected location to prevent re-creation
            parent.locationViewModel.selectedSnoozeLaneLocation = nil
            
            print("✅ handleClearMapOverlays: Complete cleanup finished")
        }

        @objc func handleUserLocationChanged(_ notification: Notification) {
            // Refresh polyline when user location changes to maintain accuracy
            if parent.locationViewModel.selectedSnoozeLaneLocation != nil {
                DispatchQueue.main.async {
                    self.updateUserToDestinationLine()
                }
            }
        }

        @objc func handleFitMapToUserAndDestination(_ notification: Notification) {
            // Fit map to show both user location and selected destination
            DispatchQueue.main.async {
                self.fitMapToUserAndDestination()
            }
        }

        @objc func handleAddDestinationAnnotation(_ notification: Notification) {
            print("🗺️ MAP: Received addDestinationAnnotation notification")
            print("   📍 UserInfo: \(notification.userInfo ?? [:])")

            // Add destination annotation to the map
            guard let userInfo = notification.userInfo,
                let coordinate = userInfo["coordinate"] as? CLLocationCoordinate2D,
                let title = userInfo["title"] as? String,
                let subtitle = userInfo["subtitle"] as? String
            else {
                print("❌ MAP: Invalid userInfo in addDestinationAnnotation notification")
                return
            }

            print("✅ MAP: Adding destination annotation:")
            print("   📍 Title: \(title)")
            print("   📍 Subtitle: \(subtitle)")
            print("   📍 Coordinate: \(coordinate)")

            DispatchQueue.main.async {
                guard let mapView = self.mapView else { return }
                // Clear existing annotations first
                mapView.removeAnnotations(mapView.annotations)
                print("🗑️ MAP: Cleared existing annotations")

                // Add new destination annotation
                self.parent.mapState = .locationSelected
                print("🔄 MAP: Updated mapState to .locationSelected")

                // Add new destination annotation
                let annotation = MKPointAnnotation()
                annotation.coordinate = coordinate
                annotation.title = title
                annotation.subtitle = subtitle
                mapView.addAnnotation(annotation)
                print("📍 MAP: Added destination annotation to map")

                // Select the annotation to show callout
                mapView.selectAnnotation(annotation, animated: true)
                print("🎯 MAP: Selected annotation with callout")
            }
        }

        @objc func handleLocationSelected(_ notification: Notification) {
            print("🗺️ MAP: Received locationSelected notification")
            // Update map state to locationSelected
            DispatchQueue.main.async {
                print("🔄 MAP: Updating mapState to .locationSelected")
                self.parent.mapState = .locationSelected
                print("✅ MAP: mapState updated to .locationSelected")

                // Ensure overlays are drawn and map is fitted even if other notifications are missed
                if let coordinate = self.parent.locationViewModel.selectedSnoozeLaneLocation?
                    .coordinate
                {
                    self.updateOverlays(for: coordinate, radius: self.parent.alarmDistance)

                    // If no destination annotations exist, add one for clarity
                    if let mapView = self.mapView,
                        mapView.annotations.filter({ !($0 is MKUserLocation) }).isEmpty
                    {
                        self.addAndSelectAnnotation(withCoordinate: coordinate)
                    }

                    self.fitMapToUserAndDestination()
                } else {
                    print("⚠️ MAP: No selectedSnoozeLaneLocation when locationSelected received")
                }
            }
        }

        @objc func centerOnUserLocation() {
            guard let mapView = mapView else { return }
            mapView.setUserTrackingMode(.follow, animated: true)
            isFollowingUser.wrappedValue = true
        }

        func updateOverlays(for coordinate: CLLocationCoordinate2D, radius: Double) {
            print("🗺️ updateOverlays called with coordinate: \(coordinate), radius: \(radius)")
            guard let mapView = mapView else { return }
            // Update circle overlay
            if let existingOverlay = circleOverlay {
                mapView.removeOverlay(existingOverlay)
            }
            let circle = MKCircle(center: coordinate, radius: radius)
            mapView.addOverlay(circle)
            circleOverlay = circle

            // Update user to destination line
            updateUserToDestinationLine()
        }

        private func updateUserToDestinationLine() {
            guard let mapView = mapView else { return }
            if let existingLine = userToDestinationLine {
                mapView.removeOverlay(existingLine)
            }

            // Resolve user coordinate: prefer MapKit blue-pin coordinate, fallback to LocationManager
            let mapUserLocation = mapView.userLocation.coordinate
            guard let destination = parent.locationViewModel.selectedSnoozeLaneLocation?.coordinate
            else {
                print("⚠️ Destination not available - skipping polyline creation")
                return
            }

            // Determine a valid start coordinate
            var startCoordinate: CLLocationCoordinate2D? = nil
            if CLLocationCoordinate2DIsValid(mapUserLocation)
                && !(abs(mapUserLocation.latitude) < 0.0001
                    && abs(mapUserLocation.longitude) < 0.0001)
            {
                startCoordinate = mapUserLocation
                print("👤 Using MapKit userLocation for polyline start: \(mapUserLocation)")
            } else if let managerCoord = parent.locationManager.location?.coordinate,
                CLLocationCoordinate2DIsValid(managerCoord)
            {
                startCoordinate = managerCoord
                print(
                    "👤 Using LocationManager coordinate for polyline start (fallback): \(managerCoord)"
                )
            }

            guard let resolvedStart = startCoordinate, CLLocationCoordinate2DIsValid(destination)
            else {
                print(
                    "⚠️ Could not resolve a valid user start coordinate; skipping polyline creation")
                return
            }

            let endCoordinate = CLLocationCoordinate2D(
                latitude: destination.latitude, longitude: destination.longitude)

            let polyline = MKPolyline(coordinates: [resolvedStart, endCoordinate], count: 2)
            mapView.addOverlay(polyline)
            userToDestinationLine = polyline

            // Debug: Log polyline coordinates for verification
            print("🔄 POLYLINE UPDATED:")
            print("   📍 Start (User): \(resolvedStart.latitude), \(resolvedStart.longitude)")
            print("   🎯 End (Destination): \(endCoordinate.latitude), \(endCoordinate.longitude)")
            print(
                "   📏 Distance: \(CLLocation(latitude: resolvedStart.latitude, longitude: resolvedStart.longitude).distance(from: CLLocation(latitude: endCoordinate.latitude, longitude: endCoordinate.longitude))) meters"
            )
        }

        @objc func handleLongPress(gestureRecognizer: UILongPressGestureRecognizer) {
            // Prevent selecting a new destination while trip is in progress
            if parent.mapState == .tripInProgress { return }
            if gestureRecognizer.state != .began { return }
            guard let mapView = mapView else { return }

            let location = gestureRecognizer.location(in: mapView)
            let coordinate = mapView.convert(location, toCoordinateFrom: mapView)

            print("🗺️ LONG PRESS DETECTED:")
            print("   📍 Coordinate: \(coordinate.latitude), \(coordinate.longitude)")

            // Provide haptic feedback
            let feedbackGenerator = UIImpactFeedbackGenerator(style: .heavy)
            feedbackGenerator.impactOccurred(intensity: 100)

            // Clear existing annotations and overlays
            clearOverlays()
            mapView.removeAnnotations(mapView.annotations)

            // Add new annotation
            let annotation = MKPointAnnotation()
            annotation.coordinate = coordinate
            mapView.addAnnotation(annotation)

            // Update state and reverse geocode
            parent.mapState = .locationSelected
            parent.locationViewModel.reverseGeocodeLocation(coordinate) { [weak self] address in
                guard let self = self else { return }
                let title = address ?? "Selected Location"

                print("🗺️ LONG PRESS: Reverse geocoded address: \(title)")

                // Set the selected location in the view model (same as search selection)
                self.parent.locationViewModel.selectedSnoozeLaneLocation = SnoozeLaneLocation(
                    title: title,
                    subtitle: nil,
                    coordinate: coordinate,
                    placemark: MKPlacemark(coordinate: coordinate)
                )

                // Post the EXACT SAME notifications as search selection
                DispatchQueue.main.async {
                    print("🚀 LONG PRESS: POSTING NOTIFICATIONS TO UPDATE MAP:")

                    // Post notification to add destination annotation to the map
                    print("   📍 Posting addDestinationAnnotation notification...")
                    NotificationCenter.default.post(
                        name: .addDestinationAnnotation,
                        object: nil,
                        userInfo: [
                            "coordinate": coordinate, "title": title, "subtitle": nil,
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
                            "radius": self.parent.alarmDistance,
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

                    print("🎯 LONG PRESS: ALL NOTIFICATIONS POSTED - MAP SHOULD UPDATE NOW")
                }
            }
        }

        @objc func handleDoubleTap(gestureRecognizer: UITapGestureRecognizer) {
            // Clear all overlays and recenter on user location
            guard let mapView = mapView else { return }
            clearOverlays()
            mapView.removeAnnotations(mapView.annotations)

            // Reset state
            parent.mapState = .noInput
            parent.locationViewModel.selectedSnoozeLaneLocation = nil

            // Recenter on user location
            if let userLocation = parent.locationManager.location?.coordinate {
                let region = MKCoordinateRegion(
                    center: userLocation,
                    latitudinalMeters: 1000,
                    longitudinalMeters: 1000
                )
                mapView.setRegion(region, animated: true)

                // Set user tracking mode to follow
                mapView.setUserTrackingMode(.follow, animated: true)
                isFollowingUser.wrappedValue = true
                parent.userHasInteractedWithMap = false
            }

            // Provide haptic feedback
            let feedbackGenerator = UIImpactFeedbackGenerator(style: .medium)
            feedbackGenerator.impactOccurred()
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }

            if let featureAnnotation = annotation as? MKMapFeatureAnnotation {
                let identifier = "mapFeature"
                var view =
                    mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                    as? MKMarkerAnnotationView

                if view == nil {
                    view = MKMarkerAnnotationView(
                        annotation: featureAnnotation, reuseIdentifier: identifier)
                }

                view?.annotation = featureAnnotation
                view?.canShowCallout = true
                view?.markerTintColor = .orange

                if let iconStyle = featureAnnotation.iconStyle {
                    view?.glyphImage = iconStyle.image
                }

                return view
            }

            // Handle custom annotations
            let identifier = "customAnnotation"
            var annotationView =
                mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                as? MKMarkerAnnotationView

            if annotationView == nil {
                annotationView = MKMarkerAnnotationView(
                    annotation: annotation, reuseIdentifier: identifier)
                annotationView?.canShowCallout = true
            } else {
                annotationView?.annotation = annotation
            }

            annotationView?.markerTintColor = .orange
            annotationView?.glyphImage = UIImage(systemName: "bus.fill")
            annotationView?.glyphTintColor = .white

            return annotationView
        }

        func enableFollowMode() {
            guard let mapView = mapView else { return }
            mapView.userTrackingMode = .follow
            parent.userHasInteractedWithMap = false

            // Refresh polyline when entering follow mode to ensure accuracy
            if parent.locationViewModel.selectedSnoozeLaneLocation != nil {
                updateUserToDestinationLine()
            }
        }

        func fitMapToUserAndDestination() {
            guard let mapView = mapView else { return }
            // Use MapKit user coordinate; fallback to LocationManager if needed
            var userLocation = mapView.userLocation.coordinate
            if !CLLocationCoordinate2DIsValid(userLocation)
                || (abs(userLocation.latitude) < 0.0001 && abs(userLocation.longitude) < 0.0001)
            {
                if let managerCoord = parent.locationManager.location?.coordinate {
                    userLocation = managerCoord
                    print("👤 fitMap fallback using LocationManager coordinate: \(managerCoord)")
                }
            }
            guard let destination = parent.locationViewModel.selectedSnoozeLaneLocation?.coordinate
            else { return }

            let tempPolyline = MKPolyline(coordinates: [userLocation, destination], count: 2)
            let boundingRect = tempPolyline.boundingMapRect
            let edgePadding = UIEdgeInsets(top: 100, left: 100, bottom: 300, right: 100)
            mapView.setVisibleMapRect(boundingRect, edgePadding: edgePadding, animated: true)

            mapView.userTrackingMode = .none
        }

        func addAndSelectAnnotation(withCoordinate coordinate: CLLocationCoordinate2D) {
            guard let mapView = mapView else { return }
            mapView.removeAnnotations(mapView.annotations)
            let annotation = MKPointAnnotation()
            annotation.coordinate = coordinate
            mapView.addAnnotation(annotation)
            mapView.selectAnnotation(annotation, animated: true)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let circleOverlay = overlay as? MKCircle {
                let circleRenderer = MKCircleRenderer(overlay: circleOverlay)
                circleRenderer.strokeColor = UIColor.systemOrange
                circleRenderer.fillColor = UIColor.systemOrange.withAlphaComponent(0.2)
                circleRenderer.lineWidth = 2
                return circleRenderer
            } else if let polyline = overlay as? MKPolyline {
                let polylineRenderer = MKPolylineRenderer(overlay: polyline)
                polylineRenderer.strokeColor = UIColor.systemBlue
                polylineRenderer.lineWidth = 3
                return polylineRenderer
            }
            return MKOverlayRenderer()
        }

        // MARK: - MapCoordinator
        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            parent.userHasInteractedWithMap = true
            // If not following user, set isFollowingUser to false
            if mapView.userTrackingMode != .follow {
                isFollowingUser.wrappedValue = false
            }
        }

        // Handle map feature selection through standard annotation selection
        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            if let placemark = annotation.subtitle {
                // Create a map item from the selected annotation
                let item = MKMapItem(placemark: MKPlacemark(coordinate: annotation.coordinate))
                item.name = annotation.title ?? ""

                parent.selectedMapItem = item
                parent.showingDetails = true
            }
        }

    }
}
