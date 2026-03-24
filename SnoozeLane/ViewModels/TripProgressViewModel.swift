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
import UserNotifications

final class TripProgressViewModel: NSObject, ObservableObject, UNUserNotificationCenterDelegate {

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
    private var tripCompletedImmediately: Bool = false  // Track if trip was completed immediately on threshold

    // Enhanced distance tracking
    @Published var actualTripDistance: Double = 0.0  // Total distance traveled during trip
    private var locationHistory: [CLLocation] = []  // Track all locations during trip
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
    private var timer: Timer?
    private var callInProgress = false
    private var tripStartTime: Date?
    private var tripOrigin: CLLocation?
    private var transportationMode: String = "car"  // Default transportation mode
    private let locationManager = LocationManager.shared
    private var progressTimer: Timer?
    private var lastLocationUpdate: Date?

    private let twilioService = TwilioService()
    private let subscriptionManager = SubscriptionManager()

    private var cancellables = Set<AnyCancellable>()
    private let distanceFormatter = DistanceFormattingManager.shared

    private var notificationAuthorized = false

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
        self.authorizeNotification()

        // Load completed trips count from UserDefaults after super.init()
        self.completedTripsCount = UserDefaults.standard.integer(forKey: "completedTripsCount")
        print("🚀 TripProgressViewModel initialized - Completed trips count: \(completedTripsCount)")

        // Listen for alarm distance changes from alarm setup
        NotificationCenter.default.addObserver(
            forName: .alarmDistanceChanged,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            if let alarmDistance = notification.userInfo?["alarmDistance"] as? Double {
                self?.alarmDistanceThreshold = alarmDistance
                print(
                    "🔔 TripProgressViewModel: Alarm distance threshold updated to: \(alarmDistance)m (from alarm setup)"
                )
            }
        }

        print("Initial status of callMade: \(callMade)")
    }

    // MARK: Requesting Notification Access
    func authorizeNotification() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.sound, .alert, .badge]) {
            [weak self] granted, error in
            if let error = error {
                print("Error requesting notification authorization: \(error.localizedDescription)")
            } else {
                print("Notification authorization granted: \(granted)")
                self?.notificationAuthorized = granted
            }
        }

        // Assign delegate
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) ->
            Void
    ) {
        completionHandler([.sound, .banner, .list, .badge])
        print("Notification will present: \(notification.request.content.title)")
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
        locationManager.$location.sink { [weak self] location in
            guard let self = self, let location = location else { return }
            self.currentLocation = location

            // If trip is started but origin is not set yet, set it now
            if self.isStarted && self.tripOrigin == nil {
                self.tripOrigin = location
                self.initialLocation = location
                self.lastValidLocation = location
                self.locationHistory.append(location)
                print("📍 Trip origin set on first location update: \(location.description)")
            } else if self.isStarted {
                // Track location history for distance calculation
                self.trackLocationForDistance(location)
            }

            self.updateDistance(location: location)
        }
        .store(in: &cancellables)

        // Listen for distance updates from LocationSearchViewModel
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(distanceUpdated),
            name: .distanceUpdated,
            object: nil
        )
    }

    @objc func distanceUpdated(_ notification: Notification) {
        guard let newDistance = notification.object as? Double else { return }

        // Calculate distance to threshold - this shows how far you are from the alarm trigger point
        let distanceToThreshold = max(0, newDistance - alarmDistanceThreshold)
        distance = distanceToThreshold

        print(
            "📍 Distance updated via notification - Raw distance: \(newDistance)m, Threshold: \(alarmDistanceThreshold)m, Distance to threshold: \(distanceToThreshold)m"
        )

        // Check if we've reached the threshold (distance to threshold is 0 or negative)
        if distanceToThreshold <= 0 && !hasReachedDestination {
            print("🎯 Threshold reached! Triggering call...")
            checkThresholdReached(distance: newDistance, alarmDistance: alarmDistanceThreshold)
        }

        updateProgress()
    }

    private func updateDistance(location: CLLocation) {
        guard isStarted, let destination = destination else { return }

        let currentDistance = location.distance(from: destination)
        let distanceToThreshold = max(0, currentDistance - alarmDistanceThreshold)

        // Set distance to the threshold, not the full destination distance
        // This shows how far you are from the alarm threshold
        distance = distanceToThreshold

        print(
            "📍 Distance updated - Full distance: \(currentDistance)m, Threshold: \(alarmDistanceThreshold)m, Distance to threshold: \(distanceToThreshold)m"
        )

        // Check if we've reached the threshold (distance to threshold is 0 or negative)
        if distanceToThreshold <= 0 && !hasReachedDestination {
            print("🎯 Threshold reached! Triggering call...")
            checkThresholdReached(distance: currentDistance, alarmDistance: alarmDistanceThreshold)
        }

        updateProgress()
    }

    private func trackLocationForDistance(_ location: CLLocation) {
        guard let lastLocation = lastValidLocation else {
            lastValidLocation = location
            locationHistory.append(location)
            return
        }

        // Only track significant location changes (more than 10 meters)
        let distanceFromLast = location.distance(from: lastLocation)
        if distanceFromLast >= 10.0 {
            // Validate location accuracy (reject locations with accuracy worse than 100m)
            if location.horizontalAccuracy <= 100.0 {
                actualTripDistance += distanceFromLast
                lastValidLocation = location
                locationHistory.append(location)

                print("📍 Location tracked: +\(distanceFromLast)m, Total: \(actualTripDistance)m")
            } else {
                print("⚠️ Rejecting location due to poor accuracy: \(location.horizontalAccuracy)m")
            }
        }
    }

    func canStartTrip() async -> Bool {
        // Check subscription limits
        guard subscriptionManager.canMakeTrip() else {
            print("❌ Cannot start trip: Subscription limit reached")
            return false
        }
        return true
    }

    func startTrip() {
        print("🚀 START TRIP FUNCTION CALLED.")

        // Reset the immediate completion flag for new trip
        tripCompletedImmediately = false

        // Reset distance tracking for new trip
        actualTripDistance = 0.0
        locationHistory.removeAll()
        lastValidLocation = nil

        // Use the current alarm distance threshold that's synchronized with the visual overlay
        print(
            "🔔 TripProgressViewModel: Using current alarm distance threshold: \(alarmDistanceThreshold)m"
        )

        // Get current location from location manager if not already available
        if currentLocation == nil {
            currentLocation = locationManager.location
            print(
                "📍 Retrieved current location from location manager: \(currentLocation?.description ?? "nil")"
            )
        }

        // If still no location, we'll wait for the first location update
        if currentLocation == nil {
            print(
                "⚠️ No current location available yet - will set trip origin on first location update"
            )
            // Set a flag to capture the first location update as trip origin
            tripStartTime = Date()
            isStarted = true
            locationManager.startUpdatingLocation()
            return
        }

        initialLocation = currentLocation
        tripStartTime = Date()
        tripOrigin = currentLocation

        print("📍 Trip origin set to: \(tripOrigin?.description ?? "nil")")
        print("📍 Trip start time set to: \(tripStartTime?.description ?? "nil")")

        // Set the destination from the selected location
        if let selectedLocation = locationViewModel.selectedSnoozeLaneLocation {
            let destinationCoordinate = selectedLocation.coordinate
            destination = CLLocation(
                latitude: destinationCoordinate.latitude, longitude: destinationCoordinate.longitude
            )
            print(
                "🎯 Destination set for trip: \(destinationCoordinate.latitude), \(destinationCoordinate.longitude)"
            )
        } else {
            print("⚠️ No destination selected for trip")
        }

        isStarted = true
        locationManager.startUpdatingLocation()
    }

    private func updateProgress() {
        guard let currentLocation = currentLocation, let destination = destination else {
            print(
                "⚠️ Update progress guard failed - currentLocation: \(currentLocation != nil), destination: \(destination != nil)"
            )
            return
        }

        let currentDistance = currentLocation.distance(from: destination)
        let distanceToThreshold = max(0, currentDistance - alarmDistanceThreshold)

        print(
            "📍 Current distance: \(currentDistance)m, Threshold: \(alarmDistanceThreshold)m, Distance to threshold: \(distanceToThreshold)m"
        )

        // Progress is calculated based on the distance to the threshold
        // Start with initial distance when trip started, or current distance if no initial distance
        let initialDistance = initialLocation?.distance(from: destination) ?? currentDistance
        let initialDistanceToThreshold = max(0, initialDistance - alarmDistanceThreshold)

        // Progress goes from 0 (far from threshold) to 1 (at threshold)
        if initialDistanceToThreshold > 0 {
            progress = 1 - (distanceToThreshold / initialDistanceToThreshold)
        } else {
            progress = 1.0  // Already at or past threshold
        }

        // Ensure the progress is within the range of 0 to 1
        progress = max(0, min(progress, 1))

        print("📍 Progress calculated: \(progress) (distance to threshold: \(distanceToThreshold)m)")
    }

    func triggerNotification() {
        guard notificationAuthorized else {
            print("⚠️ Notifications not authorized")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Wake up! You're almost there!"
        content.body = "You're approaching your stop📍"
        content.sound = UNNotificationSound.default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: trigger)

        // Check if the app is in the background or foreground
        DispatchQueue.main.async {
            let state = UIApplication.shared.applicationState
            print(
                "🧪 MONITORING: App state is \(state.rawValue) (0=active, 1=inactive, 2=background)")
            if state == .active {
                print(
                    "🧪 MONITORING: App is in foreground - will show alert instead of notification")
                print("🔔 App is in foreground, showing alert instead of notification.")
                self.showForegroundAlert(content: content)
            } else {
                print("🧪 MONITORING: App is in background - will schedule notification")
                print("🔔 App is in background, scheduling notification.")
                UNUserNotificationCenter.current().add(request) { error in
                    if let error = error {
                        print("❌ Error scheduling notification: \(error.localizedDescription)")
                    } else {
                        print("✅ Notification scheduled successfully")
                    }
                }
            }
        }
    }

    private func showForegroundAlert(content: UNMutableNotificationContent) {
        print("🧪 MONITORING: showForegroundAlert called - creating alert")
        let alert = UIAlertController(
            title: content.title, message: content.body, preferredStyle: .alert)

        // Add proper handler for alert dismissal
        alert.addAction(
            UIAlertAction(title: "OK", style: .default) { [weak self] _ in
                print("🧪 MONITORING: ✅ ALERT TAPPED/DISMISSED BY USER!")
                print("🔔 Alert dismissed by user - continuing cleanup sequence")
                print("🧪 MONITORING: Alert dismissal handler executed successfully")
                // The cleanup sequence is already scheduled, so we don't need to do anything here
                // The 3-second delay in checkThresholdReached will handle the cleanup
            })

        print("🧪 MONITORING: Alert created with OK button - attempting to present")

        // Use modern approach to get the top view controller
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = windowScene.windows.first,
            let topController = window.rootViewController
        {
            print("🧪 MONITORING: Found top view controller - presenting alert")
            topController.present(alert, animated: true) {
                print("🧪 MONITORING: ✅ ALERT PRESENTED SUCCESSFULLY!")
                print("🔔 Alert presented successfully")
                print("🧪 MONITORING: Alert is now visible and waiting for user interaction")
            }
        } else {
            print("🧪 MONITORING: ❌ FAILED TO FIND TOP VIEW CONTROLLER - ALERT NOT PRESENTED!")
            print("❌ Could not find top view controller to present alert")
        }
    }

    func triggerCall(retryCount: Int = 0) {
        guard !callInProgress else {
            print("📞 Call already in progress, skipping...")
            return
        }

        // Check if user is authenticated before making Firebase function call
        guard let currentUser = Auth.auth().currentUser else {
            print("❌ User not authenticated, cannot make Firebase function call")
            callInProgress = false
            return
        }

        // Verify the user has a valid ID token
        currentUser.getIDToken { [weak self] token, error in
            if let error = error {
                print("❌ Error getting ID token: \(error.localizedDescription)")
                self?.callInProgress = false
                return
            }

            guard token != nil else {
                print("❌ No ID token available")
                self?.callInProgress = false
                return
            }

            print(
                "✅ User authenticated with valid ID token, proceeding with Firebase function call")

            DispatchQueue.main.async {
                self?.executeFirebaseFunctionCall(retryCount: retryCount)
            }
        }
    }

    private func executeFirebaseFunctionCall(retryCount: Int) {
        print("📞 Initiating call function (attempt \(retryCount + 1))")
        print(
            "📞 Current state - callMade: \(callMade), hasReachedDestination: \(hasReachedDestination)"
        )
        callInProgress = true

        let functions = Functions.functions()
        print("📞 Calling Firebase function 'makeCallOnTrigger'...")

        functions.httpsCallable("makeCallOnTrigger").call { result, error in
            self.callInProgress = false
            if let error = error {
                print("❌ Error calling Firebase function: \(error.localizedDescription)")
                print("❌ Error details: \(error)")
                if retryCount < 3 {  // Retry logic with up to 3 retries
                    print("📞 Retrying call in 2 seconds... (attempt \(retryCount + 2))")
                    DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) {
                        self.triggerCall(retryCount: retryCount + 1)
                    }
                } else {
                    print("❌ Call failed after \(retryCount + 1) attempts")
                }
            } else {
                print("✅ Firebase function call succeeded!")
                print("✅ Result data: \(result?.data ?? "No data")")
                self.callMade = true

                // Log trip completion and increment call count
                self.logTripCompletion()

                // Increment call count with error handling
                Task {
                    await self.incrementCallCountAsync()
                }

                // Only complete trip if it wasn't already completed immediately when threshold was reached
                print(
                    "🔍 Firebase function success - tripCompletedImmediately: \(self.tripCompletedImmediately)"
                )
                if !self.tripCompletedImmediately {
                    // Increment completed trips counter since call was successful
                    self.completedTripsCount += 1
                    UserDefaults.standard.set(
                        self.completedTripsCount, forKey: "completedTripsCount")

                    // Record trip in subscription system to update free trip counter
                    Task {
                        await self.subscriptionManager.recordTrip()
                        // Post notification to update subscription UI
                        await MainActor.run {
                            NotificationCenter.default.post(name: .subscriptionUpdated, object: nil)
                        }
                    }

                    print("✅ Trip completed! Total completed trips: \(self.completedTripsCount)")

                    // Post notification for UI updates
                    NotificationCenter.default.post(
                        name: .tripCompleted,
                        object: nil,
                        userInfo: ["count": self.completedTripsCount]
                    )

                    // Trip cleanup is now handled in checkThresholdReached method to avoid conflicts
                } else {
                    print(
                        "ℹ️ Trip was already completed immediately when threshold was reached - skipping duplicate completion"
                    )
                }
            }
        }
    }

    func incrementCallCount() {
        guard let userID = Auth.auth().currentUser?.uid else { return }
        let userRef = Firestore.firestore().collection("Users").document(userID)

        Firestore.firestore().runTransaction({ (transaction, errorPointer) -> Any? in
            let userDocument: DocumentSnapshot
            do {
                try userDocument = transaction.getDocument(userRef)
            } catch let fetchError as NSError {
                errorPointer?.pointee = fetchError
                return nil
            }

            guard let oldCallCount = userDocument.data()?["CallCount"] as? Int else {
                let error = NSError(
                    domain: "AppErrorDomain", code: 0,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "Unable to retrieve call count from snapshot \(userDocument)"
                    ])
                errorPointer?.pointee = error
                return nil
            }

            transaction.updateData(["CallCount": oldCallCount + 1], forDocument: userRef)
            return nil
        }) { [weak self] (object, error) in
            if let error = error {
                print("Transaction failed: \(error)")
            } else {
                print("Transaction successfully committed!")

                // Post notification with updated call count
                DispatchQueue.main.async {
                    Task {
                        let currentCount = await self?.getCurrentCallCount() ?? 0
                        NotificationCenter.default.post(
                            name: .callCountUpdated,
                            object: nil,
                            userInfo: ["count": currentCount + 1]
                        )
                    }
                }
            }
        }
    }

    func incrementCallCountAsync() async {
        guard let userID = Auth.auth().currentUser?.uid else { return }
        let userRef = Firestore.firestore().collection("Users").document(userID)

        do {
            let result = try await Firestore.firestore().runTransaction {
                transaction, errorPointer in
                let userDocument: DocumentSnapshot
                do {
                    try userDocument = transaction.getDocument(userRef)
                } catch let fetchError as NSError {
                    errorPointer?.pointee = fetchError
                    return nil
                }

                guard let oldCallCount = userDocument.data()?["CallCount"] as? Int else {
                    let error = NSError(
                        domain: "AppErrorDomain", code: 0,
                        userInfo: [
                            NSLocalizedDescriptionKey:
                                "Unable to retrieve call count from snapshot \(userDocument)"
                        ])
                    errorPointer?.pointee = error
                    return nil
                }

                transaction.updateData(["CallCount": oldCallCount + 1], forDocument: userRef)
                return nil
            }

            print("✅ Call count transaction completed successfully")
            print("🧪 MONITORING: Call count transaction finished - proceeding to notification")

            // Test Firebase permissions before proceeding
            print("🧪 MONITORING: Testing Firebase permissions after call count transaction")
            await self.checkFirebasePermissions()

            // Post notification with updated call count
            let currentCallCount = await self.getCurrentCallCount()
            await MainActor.run {
                print("🧪 MONITORING: About to post callCountUpdated notification")
                NotificationCenter.default.post(
                    name: .callCountUpdated,
                    object: nil,
                    userInfo: ["count": currentCallCount + 1]
                )
                print("🧪 MONITORING: callCountUpdated notification posted successfully")
            }
        } catch {
            print("❌ Call count transaction failed: \(error)")
        }
    }

    // MARK: - Firebase Permissions Check
    func checkFirebasePermissions() async {
        guard let userID = Auth.auth().currentUser?.uid else {
            print("🧪 MONITORING: ❌ Firebase Auth - User not authenticated")
            return
        }

        print("🧪 MONITORING: ✅ Firebase Auth - User authenticated: \(userID)")

        let userRef = Firestore.firestore().collection("Users").document(userID)

        do {
            // Test read permission
            print("🧪 MONITORING: Testing Firebase read permission...")
            let _ = try await userRef.getDocument()
            print("🧪 MONITORING: ✅ Firebase read permission - SUCCESS")

            // Test write permission with a small update
            print("🧪 MONITORING: Testing Firebase write permission...")
            try await userRef.updateData(["PermissionTest": Date().timeIntervalSince1970])
            print("🧪 MONITORING: ✅ Firebase write permission - SUCCESS")

            // Clean up test data
            try await userRef.updateData(["PermissionTest": FieldValue.delete()])
            print("🧪 MONITORING: ✅ Firebase permissions test completed successfully")

        } catch {
            print("🧪 MONITORING: ❌ Firebase permissions test failed: \(error)")
            print("🧪 MONITORING: Error type: \(type(of: error))")
            print("🧪 MONITORING: Error description: \(error.localizedDescription)")
        }
    }

    func logTripCompletion() {
        guard let userID = Auth.auth().currentUser?.uid else {
            print("❌ Cannot log trip completion: User not logged in")
            return
        }

        print("🧪 MONITORING: Checking Firebase permissions for trip logging")
        print("🧪 MONITORING: User ID: \(userID)")

        // Create proper Trip object for Firebase Storage upload
        guard let tripStartTime = self.tripStartTime,
            let tripOrigin = self.tripOrigin,
            let tripDestination = self.destination
        else {
            print("❌ Missing trip data - cannot create Trip object")
            print("❌ tripStartTime: \(self.tripStartTime?.description ?? "nil")")
            print("❌ tripOrigin: \(self.tripOrigin?.description ?? "nil")")
            print("❌ tripDestination: \(self.destination?.description ?? "nil")")
            return
        }

        let tripEndTime = Date()
        let tripDuration = tripEndTime.timeIntervalSince(tripStartTime)

        // Use async geocoding to get real addresses and calculate better distance
        Task {
            // Get real addresses using reverse geocoding
            let originAddress = await LocationGeocodingManager.shared.getAddress(from: tripOrigin)
            let destinationAddress = await LocationGeocodingManager.shared.getAddress(
                from: tripDestination)

            // Calculate better distance using route-based calculation
            let routeDistance = await DistanceCalculator.shared.calculateValidatedDistance(
                from: tripOrigin,
                to: tripDestination,
                transportationMode: transportationMode
            )

            // Use the better of actual trip distance or route distance
            let finalDistance = max(actualTripDistance, routeDistance)

            // Create origin location with real address
            let originLocation = TripLocation(
                coordinate: tripOrigin.coordinate,
                name: originAddress
            )

            // Create destination location with real address or selected location name
            let destinationName =
                await MainActor.run { locationViewModel.selectedSnoozeLaneLocation?.title }
                ?? destinationAddress
            let destinationLocation = TripLocation(
                coordinate: tripDestination.coordinate,
                name: destinationName
            )

            // Create Trip object with better distance
            let trip = Trip(
                startTime: tripStartTime,
                endTime: tripEndTime,
                origin: originLocation,
                destination: destinationLocation,
                distance: finalDistance,
                duration: tripDuration,
                alarmRadius: alarmDistanceThreshold,
                callMade: true,
                transportationMode: transportationMode,  // Use the stored transportation mode
                estimatedRestTime: estimatedRestTime
            )

            print("✅ Created Trip object with real addresses and better distance:")
            print("📊 Trip Details:")
            print("   🚗 Transportation: \(trip.transportationMode)")
            print(
                "   📍 Origin: \(trip.origin.name ?? "Unknown") (\(trip.origin.latitude), \(trip.origin.longitude))"
            )
            print(
                "   🎯 Destination: \(trip.destination.name ?? "Unknown") (\(trip.destination.latitude), \(trip.destination.longitude))"
            )
            print("   📏 Distance Details:")
            print(
                "     - Actual trip distance: \(DistanceCalculator.shared.getFormattedDistance(actualTripDistance))"
            )
            print(
                "     - Route distance: \(DistanceCalculator.shared.getFormattedDistance(routeDistance))"
            )
            print("     - Final distance: \(trip.formattedDistance)")
            print("   ⏱️ Duration: \(trip.formattedDuration)")
            print("   🚨 Alarm Radius: \(Int(trip.alarmRadius))m")

            // Persist trip based on feature flag
            if FeatureFlags.shared.tripLogsDataSource == .firestore {
                do {
                    try await TripLogRepository.shared.saveTrip(trip)
                    print("✅ Trip saved to Firestore Trip Logs")
                } catch {
                    print("❌ Failed to save trip to Firestore Trip Logs: \(error)")
                }
            } else {
                // Legacy path: add to local history and upload to Firebase Storage
                TripHistoryManager.shared.addTrip(trip)
                print("✅ Trip logged via Storage path")
            }
        }
    }

    func getCurrentCallCount() async -> Int {
        guard let userID = Auth.auth().currentUser?.uid else { return 0 }
        let userRef = Firestore.firestore().collection("Users").document(userID)

        do {
            let document = try await userRef.getDocument()
            if document.exists {
                return document.data()?["CallCount"] as? Int ?? 0
            }
            return 0
        } catch {
            print("❌ Error getting call count: \(error)")
            return 0
        }
    }

    func stopTrip() {
        isStarted = false
        callMade = false
        locationManager.stopUpdatingLocation()
        resetTripProgress()
        // Clear map overlays
        NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
        print("STOP TRIP FUNCTION CALLED.")
    }

    func stopTrackingAndLogTrip() {
        print("🛑 STOPPING TRIP TRACKING")

        // Only log if trip was actually started AND completed (call was made)
        if isStarted && callMade {
            // Increment completed trips counter
            completedTripsCount += 1

            // Save to UserDefaults
            UserDefaults.standard.set(completedTripsCount, forKey: "completedTripsCount")

            // Record trip in subscription system
            Task {
                await subscriptionManager.recordTrip()
                // Post notification to update subscription UI
                await MainActor.run {
                    NotificationCenter.default.post(name: .subscriptionUpdated, object: nil)
                }
            }

            // Create and log trip to history
            if tripStartTime != nil,
                tripOrigin != nil,
                destination != nil
            {

                // Log trip completion (trip history will be implemented later)
                print(
                    "✅ Trip completed and logged to history! Total completed trips: \(completedTripsCount)"
                )
            }

            // Post notification for UI updates
            NotificationCenter.default.post(
                name: .tripCompleted,
                object: nil,
                userInfo: ["count": completedTripsCount]
            )
        } else {
            print("ℹ️ Trip not completed - either not started or call not made")
        }

        // Stop tracking regardless
        isStarted = false
        callMade = false
        locationManager.stopUpdatingLocation()
        resetTripProgress()

        // Clear map overlays
        NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
        print("🛑 Trip tracking stopped")
    }

    func resetTripProgress() {
        hasReachedDestination = false
        progress = 0
        distance = 0
        callInProgress = false
        currentLocation = nil
        destination = nil
        initialLocation = nil
        tripCompleted = false
        tripCompletedImmediately = false  // Reset this flag to allow new trips
        tripStartTime = nil
        tripOrigin = nil
        print("RESET TRIP PROGRESS FUNCTION CALLED.")
    }

    func resetTrip() {
        print("🔄 Resetting trip state")
        resetTripProgress()
        isStarted = false
        print("✅ Trip reset successfully")
    }

    func startNewTrip() {
        // Reset everything for a fresh start
        resetTripProgress()
        // Clear map overlays
        NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
    }

    func updateAlarmDistanceThreshold(_ newRadius: Double) {
        print("🔔 Manually updating alarm distance threshold to: \(newRadius)m")
        alarmDistanceThreshold = newRadius
        print("✅ Alarm distance threshold updated")
    }

    private func cancelDestinationNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [
            "BannerNotification", "AlertNotification",
        ])
    }

    // MARK: - Threshold Detection
    func checkThresholdReached(distance: Double, alarmDistance: Double) {
        print(
            "🔍 checkThresholdReached called with distance: \(distance)m, alarmDistance: \(alarmDistance)m"
        )
        print(
            "🔍 Current state - hasReachedDestination: \(hasReachedDestination), destination: \(destination != nil), callMade: \(callMade)"
        )
        print("🔍 Using passed alarmDistance: \(alarmDistance)m (same as visual overlay)")

        // Only check destination exists - allow multiple threshold checks
        guard let destination = destination else {
            print(
                "⚠️ Threshold check guard failed - destination is nil"
            )
            return
        }

        print(
            "🎯 Threshold check - Distance: \(distance)m, Using Threshold: \(alarmDistance)m (from MapView)"
        )

        // Check if we've reached the threshold using the passed alarmDistance (same as visual overlay)
        if distance <= alarmDistance && !hasReachedDestination {
            print(
                "🎯 Distance threshold reached! Current: \(distance)m, Threshold: \(alarmDistance)m")
            hasReachedDestination = true

            if !callMade {
                print("📞 Call not yet made, triggering call function...")
                print("📞 FIREBASE FUNCTION WILL BE CALLED NOW!")

                // Mark that we've reached the destination
                hasReachedDestination = true

                // Trigger notification and call
                triggerNotification()
                triggerCall()

                // Set distance to 0 since we've reached the threshold
                self.distance = 0
                progress = 1.0

                // Immediately complete the trip and update subscription when threshold is crossed
                print("✅ Trip completed by reaching threshold - updating subscription immediately")

                // Mark that trip was completed immediately to prevent duplicate completion
                tripCompletedImmediately = true

                // Increment completed trips counter
                completedTripsCount += 1
                UserDefaults.standard.set(completedTripsCount, forKey: "completedTripsCount")

                // Record trip in subscription system to update free trip counter immediately
                Task {
                    await subscriptionManager.recordTrip()
                    // Post notification to update subscription UI
                    await MainActor.run {
                        NotificationCenter.default.post(name: .subscriptionUpdated, object: nil)
                    }
                }

                // Post notification for UI updates
                NotificationCenter.default.post(
                    name: .tripCompleted,
                    object: nil,
                    userInfo: ["count": completedTripsCount]
                )

                // Fallback cleanup is now handled in the main cleanup sequence above

                // Clear map overlays and reset app state after a brief delay to let user see completion
                print("🧹 Scheduling cleanup after trip completion...")

                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    print("🧪 MONITORING: ✅ CLEANUP SEQUENCE STARTING - 3 SECOND DELAY COMPLETED")
                    print("🔄 Starting trip cleanup sequence...")
                    print("🧪 TEST: Cleanup sequence triggered after 3-second delay")

                    // Step 1: Clear map overlays
                    print("🧪 MONITORING: Executing Step 1 - Clear map overlays")
                    print("🧹 Step 1: Clearing map overlays...")
                    NotificationCenter.default.post(name: .clearMapOverlays, object: nil)
                    print("🧪 MONITORING: Step 1 completed - map overlays cleared")

                    // Step 2: Reset trip state
                    print("🧪 MONITORING: Executing Step 2 - Reset trip state")
                    print("🔄 Step 2: Resetting trip state...")
                    self.isStarted = false
                    self.callMade = false
                    self.hasReachedDestination = false
                    self.locationManager.stopUpdatingLocation()
                    print("🧪 MONITORING: Step 2 completed - trip state reset")

                    // Step 3: Reset map state
                    print("🧪 MONITORING: Executing Step 3 - Reset map state")
                    print("🗺️ Step 3: Resetting map state...")
                    NotificationCenter.default.post(name: .resetMapState, object: nil)
                    print("🧪 MONITORING: Step 3 completed - map state reset")

                    // Step 4: Reset trip progress
                    print("🧪 MONITORING: Executing Step 4 - Reset trip progress")
                    print("📊 Step 4: Resetting trip progress...")
                    self.resetTripProgress()
                    print("🧪 MONITORING: Step 4 completed - trip progress reset")

                    print("🧪 MONITORING: ✅ ALL CLEANUP STEPS COMPLETED SUCCESSFULLY")
                    print("✅ Trip cleanup completed - app returned to initial state")
                    print("🧪 TEST: App should now be in initial state and ready for new trips")
                }

                print("📞 Firebase function triggered, continuing to monitor...")

            } else if callInProgress {
                print("📞 Call already in progress, waiting...")
            } else {
                print("📞 Call already made, ignoring duplicate threshold event")
            }
        } else if distance <= alarmDistance {
            print("🎯 Within threshold but already processed")
        } else {
            print("🎯 Distance \(distance)m still above threshold \(alarmDistance)m")
        }
    }
}
