import Contacts
import ContactsUI
import Firebase
import FirebaseAuth
import LinkPresentation
import MapKit
import SwiftUI
import UIKit
import os.log

// Define the notification name
extension Notification.Name {
    static let callCountUpdated = Notification.Name("callCountUpdated")
    static let clearAllQuickDestinations = Notification.Name("clearAllQuickDestinations")
    static let distanceUnitsChanged = Notification.Name("distanceUnitsChanged")
}

// Add SettingsViewModel to manage state
class SettingsViewModel: ObservableObject {
    @Published private(set) var callCount: Int = 0
    @Published var isDarkModeEnabled: Bool = true  // Default to dark mode
    @Published var selectedMapType: String = "Standard"
    @Published var showTraffic: Bool = false
    @Published var units: String = "Miles"
    @Published var defaultAlarmRadius: Int = 500
    @Published var showReviewPopup: Bool = false

    private var observer: NSObjectProtocol?
    private var observers: [NSObjectProtocol] = []
    private let notificationCenter = NotificationCenter.default
    private let db = Firestore.firestore()
    private let logger = Logger(subsystem: "com.snoozelane.app", category: "Settings")

    init() {
        // Load saved settings from UserDefaults
        showTraffic = UserDefaults.standard.bool(forKey: "showTraffic")
        print(
            "🚦 SettingsViewModel initialized - Traffic setting loaded: \(showTraffic ? "ON" : "OFF")"
        )

        // Load units preference from DistanceFormattingManager
        let distanceFormatter = DistanceFormattingManager.shared
        units = distanceFormatter.selectedUnit.displayName
        print("📏 SettingsViewModel initialized - Units preference loaded: \(units)")

        // Load default alarm radius
        let savedRadius = UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters")
        if savedRadius > 0 {
            defaultAlarmRadius = Int(savedRadius)
            print(
                "🔔 SettingsViewModel initialized - Default alarm radius loaded: \(defaultAlarmRadius)m"
            )
        } else {
            // Set default if none saved
            defaultAlarmRadius = 500
            UserDefaults.standard.set(
                Double(defaultAlarmRadius), forKey: "defaultAlarmRadiusMeters")
            print(
                "🔔 SettingsViewModel initialized - Default alarm radius set to default: \(defaultAlarmRadius)m"
            )
        }

        // Load map type preference
        let savedMapType = UserDefaults.standard.string(forKey: "selectedMapType")
        if let savedMapType = savedMapType {
            selectedMapType = savedMapType
            print("🗺️ SettingsViewModel initialized - Map type loaded: \(selectedMapType)")
        } else {
            // Set default if none saved
            selectedMapType = "Standard"
            UserDefaults.standard.set(selectedMapType, forKey: "selectedMapType")
            print("🗺️ SettingsViewModel initialized - Map type set to default: \(selectedMapType)")
        }

        setupObserver()

        // Only fetch call count if user is logged in
        if isUserLoggedIn() {
            fetchCallCount()
        }
    }

    deinit {
        // Remove all observers
        for observer in observers {
            notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
    }

    private func isUserLoggedIn() -> Bool {
        return Auth.auth().currentUser != nil
    }

    private func setupObserver() {
        logger.debug("🔄 Setting up call count and trip completion observers")

        // Observer for call count updates
        observer = notificationCenter.addObserver(
            forName: .callCountUpdated,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            if let newCount = notification.userInfo?["count"] as? Int {
                self?.logger.notice("📢 Received call count update: \(newCount)")
                self?.callCount = newCount
            }
        }

        // Observer for trip completion - refresh call count when trip completes
        let tripObserver = notificationCenter.addObserver(
            forName: .tripCompleted,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.logger.notice("🎯 Trip completed, refreshing call count...")
            self?.fetchCallCount()
        }

        // Store both observers - unwrap the optional observer
        if let unwrappedObserver = observer {
            observers.append(unwrappedObserver)
        }
        observers.append(tripObserver)

        // Add Firebase Auth state listener
        _ = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                if let user = user {
                    self?.logger.debug("👤 Firebase Auth: User logged in with ID: \(user.uid)")
                    // User is logged in, fetch call count
                    self?.fetchCallCount()
                } else {
                    self?.logger.debug("👤 Firebase Auth: User logged out")
                    // User is logged out, reset call count and clear any pending operations
                    self?.callCount = 0
                    self?.observers.removeAll()
                }
            }
        }
    }

    func fetchCallCount() {
        guard isUserLoggedIn() else {
            logger.error("❌ Cannot fetch call count: User not logged in")
            return
        }

        let userID = Auth.auth().currentUser!.uid
        logger.debug("📊 Fetching call count for user: \(userID)")

        db.collection("Users").document(userID).getDocument { [weak self] document, error in
            if let error = error {
                self?.logger.error("❌ Error getting call count: \(error.localizedDescription)")
                return
            }

            if let document = document, document.exists {
                if let count = document.data()?["CallCount"] as? Int {
                    DispatchQueue.main.async {
                        self?.logger.notice("📈 Initial call count fetched: \(count)")
                        self?.callCount = count
                    }
                }
            } else {
                self?.logger.warning("⚠️ No document found for user")
                // Initialize the call count for new users
                self?.initializeUserCallCount(userID: userID)
            }
        }
    }

    private func initializeUserCallCount(userID: String) {
        logger.debug("🆕 Initializing call count for new user: \(userID)")
        db.collection("Users").document(userID).setData([
            "CallCount": 0
        ]) { [weak self] error in
            if let error = error {
                self?.logger.error("❌ Error initializing call count: \(error.localizedDescription)")
            } else {
                self?.logger.notice("✅ Successfully initialized call count to 0")
                DispatchQueue.main.async {
                    self?.callCount = 0
                }
            }
        }
    }

    func resetCallCount() {
        guard isUserLoggedIn() else {
            logger.error("❌ Cannot reset call count: User not logged in")
            return
        }

        let userID = Auth.auth().currentUser!.uid
        logger.debug("🔄 Resetting call count for user: \(userID)")

        db.collection("Users").document(userID).updateData([
            "CallCount": 0
        ]) { [weak self] error in
            if let error = error {
                self?.logger.error("❌ Error resetting call count: \(error.localizedDescription)")
            } else {
                self?.logger.notice("✅ Successfully reset call count to 0")
                DispatchQueue.main.async {
                    self?.callCount = 0
                }
            }
        }
    }

    func clearObservers() {
        // Remove all observers
        for observer in observers {
            notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
    }
}

struct SettingsView: View {
    @StateObject private var viewModel = SettingsViewModel()
    @EnvironmentObject var loginViewModel: LoginViewModel
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var tripProgressViewModel: TripProgressViewModel
    @Environment(\.dismiss) var dismiss
    @AppStorage("hasCompletedWalkthrough") var hasCompletedWalkthrough: Bool = false
    @AppStorage("currentPage") var currentPage: Int = 1
    @State private var isLoggingOut = false

    @State private var showingContactAddAlert = false
    @State private var showingSaveConfirmation = false
    @State private var showContactView = false
    @State private var savedContact: CNContact?
    @State private var showInstructions = false
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var showLocationPermissionsSheet = false
    @State private var showAddContactSheet = false
    @State private var showAdminView = false
    @State private var showSubscriptionSettings = false
    @State private var showTripHistory = false
    @State private var showMeditationSounds = false

    let twilioPhoneNumber = "8557096502"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Contact Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Contact", systemImage: "person.crop.circle").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            Button(action: {
                                // Add Snooze Lane to contacts action
                                addSnoozeLaneToContacts()
                            }) {
                                HStack {
                                    Image(systemName: "person.badge.plus")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Add Snooze Lane to Contacts")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // Subscription Status Section
                    SubscriptionStatusSection()

                    // Admin Section (only show for admin users)
                    AdminSection(showAdminView: $showAdminView)

                    // Meditation Sounds Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Relaxation", systemImage: "waveform").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            Button(action: {
                                showMeditationSounds = true
                            }) {
                                HStack {
                                    ZStack {
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: [
                                                        Color("MainOrange").opacity(0.3),
                                                        Color("GlowOrange").opacity(0.15),
                                                    ],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 36, height: 36)
                                        Image(systemName: "waveform")
                                            .font(.callout.weight(.medium))
                                            .foregroundColor(Color("GlowOrange"))
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Meditation Sounds")
                                            .fontWeight(.medium)
                                            .foregroundColor(.white)
                                        Text("Relax with ambient sounds")
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.6))
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // App Preferences Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("App Preferences", systemImage: "slider.horizontal.3").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {

                            Button(action: {
                                // Show location permissions options
                                showLocationPermissionsOptions()
                            }) {
                                HStack {
                                    Image(systemName: "location.circle.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Location Permissions")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(getLocationPermissionStatus())
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // Map Settings Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Map Settings", systemImage: "map").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            Button(action: {
                                // Map type selection -> cycle through types with enhanced logging
                                let previous = viewModel.selectedMapType
                                let next: MKMapType

                                switch viewModel.selectedMapType {
                                case "Standard":
                                    next = .satellite
                                    viewModel.selectedMapType = "Satellite"
                                case "Satellite":
                                    next = .hybrid
                                    viewModel.selectedMapType = "Hybrid"
                                default:
                                    next = .standard
                                    viewModel.selectedMapType = "Standard"
                                }

                                print("🗺️ Map type changed:")
                                print("   Previous: \(previous)")
                                print("   New: \(viewModel.selectedMapType)")
                                print("   MKMapType raw value: \(next.rawValue)")

                                // Save to UserDefaults for persistence
                                UserDefaults.standard.set(
                                    viewModel.selectedMapType, forKey: "selectedMapType")
                                print(
                                    "💾 Map type saved to UserDefaults: \(viewModel.selectedMapType)"
                                )

                                // Notify listeners that map type changed
                                NotificationCenter.default.post(
                                    name: .mapTypeChanged, object: nil,
                                    userInfo: [
                                        "mapType": next.rawValue,
                                        "mapTypeName": viewModel.selectedMapType,
                                        "previousMapType": previous,
                                    ])

                                print("✅ Map type notification posted")
                            }) {
                                HStack {
                                    Image(systemName: "map.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Map Type")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(viewModel.selectedMapType)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            Button(action: {
                                // Traffic display toggle with logging
                                let newTrafficState = !viewModel.showTraffic
                                viewModel.showTraffic = newTrafficState

                                print(
                                    "🚦 Traffic display toggled: \(newTrafficState ? "ON" : "OFF")")

                                // Save to UserDefaults for persistence
                                UserDefaults.standard.set(newTrafficState, forKey: "showTraffic")

                                // Notify listeners that traffic setting changed
                                NotificationCenter.default.post(
                                    name: .trafficToggled, object: nil,
                                    userInfo: ["enabled": newTrafficState])

                                print("📢 Traffic notification posted: enabled=\(newTrafficState)")
                            }) {
                                HStack {
                                    Image(systemName: "car.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Show Traffic")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(viewModel.showTraffic ? "On" : "Off")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            Button(action: {
                                // Cycle through distance units with DistanceFormattingManager
                                let distanceFormatter = DistanceFormattingManager.shared
                                let currentUnit = distanceFormatter.selectedUnit
                                let allUnits = DistanceUnit.allCases

                                // Find next unit in the array
                                if let currentIndex = allUnits.firstIndex(of: currentUnit) {
                                    let nextIndex = (currentIndex + 1) % allUnits.count
                                    let nextUnit = allUnits[nextIndex]

                                    print("📏 Units preference changed:")
                                    print("   Previous: \(currentUnit.displayName)")
                                    print("   New: \(nextUnit.displayName)")

                                    distanceFormatter.selectedUnit = nextUnit
                                    viewModel.units = nextUnit.displayName

                                    // Notify listeners that units changed
                                    NotificationCenter.default.post(
                                        name: .distanceUnitsChanged, object: nil,
                                        userInfo: ["selectedUnit": nextUnit])

                                    print("✅ Units preference saved and notification posted")
                                }
                            }) {
                                HStack {
                                    Image(systemName: "ruler.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Units")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(DistanceFormattingManager.shared.selectedUnit.displayName)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // Wake-Up Settings Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Wake-Up Settings", systemImage: "alarm").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: "circle.dashed")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Default Alarm Radius")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(formatDisplayValue(Double(viewModel.defaultAlarmRadius)))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }

                                Slider(
                                    value: Binding(
                                        get: { Double(viewModel.defaultAlarmRadius) },
                                        set: { newValue in
                                            let roundedValue = Int(newValue)
                                            if roundedValue != viewModel.defaultAlarmRadius {
                                                let previous = viewModel.defaultAlarmRadius
                                                viewModel.defaultAlarmRadius = roundedValue

                                                // Save to UserDefaults for persistence
                                                UserDefaults.standard.set(
                                                    Double(roundedValue),
                                                    forKey: "defaultAlarmRadiusMeters")
                                                print(
                                                    "💾 Default alarm radius saved to UserDefaults: \(roundedValue)m"
                                                )

                                                // Notify listeners that default alarm distance changed
                                                NotificationCenter.default.post(
                                                    name: .defaultAlarmRadiusChanged, object: nil,
                                                    userInfo: [
                                                        "radius": Double(roundedValue),
                                                        "previousRadius": Double(previous),
                                                    ])

                                                print("✅ Default alarm radius notification posted")
                                            }
                                        }
                                    ),
                                    in: 100...5000,
                                    step: 50
                                )
                                .accentColor(.orange)
                                .padding(.horizontal)

                                HStack {
                                    Text(formatRangeLabel(100))
                                        .font(.caption2)
                                        .foregroundColor(.gray)
                                    Spacer()
                                    Text(formatRangeLabel(5000))
                                        .font(.caption2)
                                        .foregroundColor(.gray)
                                }
                                .padding(.horizontal)
                            }
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.3))
                            .cornerRadius(10)

                            Button(action: {
                                // Reset overlays button with enhanced logging
                                print("🗺️ Reset map overlays requested")
                                print(
                                    "   This will clear all map annotations, polylines, and circles"
                                )

                                // Notify listeners to reset map overlays
                                NotificationCenter.default.post(
                                    name: .resetMapOverlays, object: nil)

                                print("✅ Reset map overlays notification posted")
                            }) {
                                HStack {
                                    Image(systemName: "arrow.counterclockwise.circle.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Reset Map Overlays")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // Settings Section
                    VStack(spacing: 16) {
                        Button("Restart Walkthrough") {
                            currentPage = 1
                            hasCompletedWalkthrough = false
                        }
                        .buttonStyle(SettingsButtonStyle())
                    }
                    .padding(.horizontal)

                    // Statistics Section
                    StatisticsSection(
                        viewModel: viewModel, tripProgressViewModel: tripProgressViewModel,
                        showTripHistory: $showTripHistory)

                    // Support Section
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Support", systemImage: "questionmark.circle").labelStyle(.titleAndIcon)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            Button(action: {
                                if let url = URL(
                                    string: "https://snoozelane.webflow.io/contact-us#faq-section")
                                {
                                    UIApplication.shared.open(url)
                                }
                            }) {
                                HStack {
                                    Image(systemName: "questionmark.circle.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("FAQs")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            Button(action: {
                                if let url = URL(string: "https://snoozelane.webflow.io/contact-us")
                                {
                                    UIApplication.shared.open(url)
                                }
                            }) {
                                HStack {
                                    Image(systemName: "envelope.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Contact Support")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "envelope")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            Button(action: {
                                viewModel.showReviewPopup = true
                            }) {
                                HStack {
                                    Image(systemName: "star.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Write a Review")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "star")
                                        .font(.caption)
                                        .foregroundColor(.yellow)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            Button(action: {
                                if let url = URL(
                                    string: "https://snoozelane.webflow.io/privacy-policy")
                                {
                                    UIApplication.shared.open(url)
                                }
                            }) {
                                HStack {
                                    Image(systemName: "hand.raised.fill")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                    Text("Privacy Policy")
                                        .fontWeight(.medium)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                }
                            }
                            .buttonStyle(SettingsButtonStyle())

                            // Button(action: {
                            //     viewModel.showReviewsAdmin = true
                            // }) {
                            //     HStack {
                            //         Image(systemName: "chart.bar.doc.horizontal.fill")
                            //         .font(.title2)
                            //         .foregroundColor(.white)
                            //     Text("Reviews Admin")
                            //         .fontWeight(.medium)
                            //         .foregroundColor(.white)
                            //     Spacer()
                            //     Image(systemName: "arrow.up.right.square")
                            //         .font(.caption)
                            //         .foregroundColor(.purple)
                            // }
                            // .buttonStyle(SettingsButtonStyle())
                        }
                        .padding(.horizontal)
                    }

                    // Logout Section
                    VStack(spacing: 16) {
                        Button(action: logout) {
                            HStack {
                                if isLoggingOut {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Image(systemName: "arrow.right.square")
                                }
                                Text(isLoggingOut ? "Logging out..." : "Logout")
                            }
                        }
                        .buttonStyle(SettingsButtonStyle(isDestructive: true))
                        .disabled(isLoggingOut)
                    }
                    .padding(.horizontal)

                    // Subscription Settings Section
                    VStack(spacing: 12) {
                        Button(action: {
                            showSubscriptionSettings = true
                        }) {
                            HStack {
                                Image(systemName: "creditcard")
                                    .font(.title2)
                                    .foregroundColor(.white.opacity(0.3))
                                Text("Subscription Settings")
                                    .fontWeight(.medium)
                                    .foregroundColor(.white.opacity(0.3))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.2))
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .opalBackground()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                })
        }
        .opalBackground()
        .sheet(isPresented: $showLocationPermissionsSheet) {
            LocationPermissionsView()
        }
        .sheet(isPresented: $showMeditationSounds) {
            MeditationSoundsView()
        }
        .sheet(isPresented: $viewModel.showReviewPopup) {
            ReviewPopupView()
        }
        .sheet(isPresented: $showAddContactSheet) {
            AddContactSheet(
                twilioPhoneNumber: twilioPhoneNumber,
                onContactSaved: { success in
                    if success {
                        showingSaveConfirmation = true
                    }
                }
            )
        }
        .sheet(isPresented: $showAdminView) {
            AdminCodeGeneratorView()
        }
        .sheet(isPresented: $showSubscriptionSettings) {
            SubscriptionSettingsView()
        }
        .sheet(isPresented: $showTripHistory) {
            TripHistoryView()
        }
        .alert("Contact Saved!", isPresented: $showingSaveConfirmation) {
            Button("OK") {}
        } message: {
            Text(
                "Snooze Lane has been added to your contacts. Don't forget to add it to your favorites for Do Not Disturb bypass!"
            )
        }
        // .sheet(isPresented: $viewModel.showReviewsAdmin) {
        //     ReviewsAdminView()
        // }
        .onReceive(NotificationCenter.default.publisher(for: .tripCompleted)) { notification in
            if let count = notification.userInfo?["count"] as? Int {
                print("📊 SettingsView: Trip completed, new count: \(count)")
                // The trip counter will be updated automatically through the environment object
            }
        }
    }

    func savePhoneNumber() {
        let store = CNContactStore()
        let contact = CNMutableContact()

        // Set the name and other details
        contact.givenName = "Snooze Lane"
        contact.note =
            "Add this contact to your favorites and allow Snooze Lane to wake you up even on Do Not Disturb bypass. \n\nSettings > Focus > Do Not Disturb > \nAllow Notifications from Snooze Lane under People and Apps"

        // Set the phone number
        contact.phoneNumbers = [
            CNLabeledValue(
                label: CNLabelPhoneNumberMain,
                value: CNPhoneNumber(stringValue: twilioPhoneNumber))
        ]

        // Set the contact image if you have an image asset
        if let imageData = UIImage(named: "appLogo")?.pngData() {
            contact.imageData = imageData
        }

        let saveRequest = CNSaveRequest()
        saveRequest.add(contact, toContainerWithIdentifier: nil)

        do {
            try store.execute(saveRequest)
            savedContact = contact.copy() as? CNContact
            showingSaveConfirmation = true  // Show confirmation alert on success
        } catch {
            print("Failed to save contact: \(error)")
            showingSaveConfirmation = false  // Optionally handle error feedback
        }
    }

    func clearLocalData() {
        hasCompletedWalkthrough = false
        viewModel.resetCallCount()
    }

    func logout() {
        guard Auth.auth().currentUser != nil else {
            print("No user is currently logged in.")
            return
        }

        isLoggingOut = true

        do {
            // Sign out from Firebase Auth
            try Auth.auth().signOut()

            // Clear any local data related to the user session
            clearLocalData()

            // Update login status to reflect logout
            DispatchQueue.main.async {
                // Update the AppStorage value that LoginViewModel uses
                UserDefaults.standard.set(false, forKey: "log_Status")

                // Also update the LoginViewModel status
                loginViewModel.status = false

                // Reset call count
                self.viewModel.resetCallCount()

                // Clear observers to prevent further Firebase calls
                self.viewModel.clearObservers()

                print("Successfully signed out and reset app state")
                self.isLoggingOut = false
            }

        } catch let signOutError as NSError {
            print("Error signing out: \(signOutError.localizedDescription)")
            isLoggingOut = false
        }
    }

    //    func logout() {
    //        do {
    //            try Auth.auth().signOut()
    //            loginViewModel.status = false // Update login status to reflect logout
    //        } catch let signOutError as NSError {
    //            print("Error signing out: \(signOutError.localizedDescription)")
    //        }
    //    }

    // MARK: - New Functions

    func addSnoozeLaneToContacts() {
        print("📱 Adding Snooze Lane to contacts")
        showAddContactSheet = true
    }

    func showLocationPermissionsOptions() {
        print("📍 Showing location permissions options")
        showLocationPermissionsSheet = true
    }

    func getLocationPermissionStatus() -> String {
        guard let status = locationManager.authorizationStatus else {
            return "Not Set"
        }

        switch status {
        case .notDetermined:
            return "Not Set"
        case .restricted, .denied:
            return "Never"
        case .authorizedAlways:
            return "Always"
        case .authorizedWhenInUse:
            return "While Using"
        @unknown default:
            return "Unknown"
        }
    }

    private func formatRangeLabel(_ value: Int) -> String {
        let distanceFormatter = DistanceFormattingManager.shared
        return distanceFormatter.formatDistance(Double(value), includeUnit: true)
    }

    private func formatDisplayValue(_ value: Double) -> String {
        let distanceFormatter = DistanceFormattingManager.shared
        return distanceFormatter.formatAlarmRadius(value)
    }
}

// MARK: - Statistics Section
struct StatisticsSection: View {
    let viewModel: SettingsViewModel
    let tripProgressViewModel: TripProgressViewModel
    @Binding var showTripHistory: Bool
    @StateObject private var healthManager = HealthManager()
    @StateObject private var preferencesManager = UserPreferencesManager.shared
    @State private var showHealthKitInfo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Statistics", systemImage: "chart.bar").labelStyle(.titleAndIcon)
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal)

            VStack(spacing: 12) {
                Button(action: {
                    showTripHistory = true
                }) {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.title2)
                            .foregroundColor(.white)
                        Text("Trip history")
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                .buttonStyle(SettingsButtonStyle())

                TripCounterCard(tripProgressViewModel: tripProgressViewModel)

                // HealthKit Integration Toggle
                HealthKitToggleCard(
                    showHealthKitInfo: $showHealthKitInfo,
                    healthManager: healthManager
                )
            }
            .padding(.horizontal)
        }
        .alert("HealthKit Sleep Analysis", isPresented: $showHealthKitInfo) {
            Button("Got It", role: .cancel) {}
        } message: {
            Text(
                "SnoozeLane will connect to HealthKit to analyze your sleep patterns and correlate them with your trip data.\n\nWe'll combine:\n• Your sleep analysis data (duration, quality, patterns)\n• App usage patterns during trips\n• Trip timing and duration\n• Transportation modes\n\nThis helps us provide personalized insights to improve your sleep quality and optimize your commute schedule for better rest."
            )
        }
        .task {
            // Load cloud preferences when view appears
            await preferencesManager.loadCloudPreferences()
        }
    }
}

// MARK: - HealthKit Toggle Card
struct HealthKitToggleCard: View {
    @Binding var showHealthKitInfo: Bool
    let healthManager: HealthManager
    @StateObject private var preferencesManager = UserPreferencesManager.shared

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: preferencesManager.healthKitEnabled ? "heart.fill" : "heart")
                    .font(.title2)
                    .foregroundColor(
                        preferencesManager.healthKitEnabled ? .pink : .white.opacity(0.6)
                    )
                    .frame(width: 24)

                Text("HealthKit Sleep Analysis")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.9))

                Spacer()

                // Info button
                Button(action: {
                    showHealthKitInfo = true
                }) {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())

                // Toggle
                Toggle("", isOn: $preferencesManager.healthKitEnabled)
                    .labelsHidden()
                    .onChange(of: preferencesManager.healthKitEnabled) { _, newValue in
                        if newValue {
                            // User re-enabled HealthKit sync - reset authorization and request again
                            healthManager.resetAuthorizationStatus()
                            requestHealthKitPermission()
                        } else {
                            // User disabled HealthKit sync - reset authorization status
                            healthManager.resetAuthorizationStatus()
                            preferencesManager.saveHealthKitPreference(false)
                        }
                    }
            }

            if preferencesManager.healthKitEnabled {
                Text("Connected to HealthKit")
                    .font(.caption)
                    .foregroundColor(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 32)
            } else {
                Text("Enable to correlate sleep data with trips")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 32)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }

    private func requestHealthKitPermission() {
        healthManager.requestHealthPermission { success in
            // Save the result to preferences (both local and cloud)
            preferencesManager.saveHealthKitPreference(success)

            if !success {
                // If permission denied, the binding will update automatically
                print("⚠️ HealthKit permission denied")
            }
        }
    }
}

// MARK: - Trip Counter Card
struct TripCounterCard: View {
    let tripProgressViewModel: TripProgressViewModel
    @StateObject private var subscriptionManager = SubscriptionManager()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "car.fill")
                    .font(.title2)
                    .foregroundColor(.blue)
                    .frame(width: 24)

                Text("Completed Trips")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.9))

                Spacer()

                Text("\(tripProgressViewModel.completedTripsCount)")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.blue)
            }

            // Only show reset button for admin users
            if subscriptionManager.currentSubscription?.subscriptionType == .admin {
                Button("Reset Trip Counter") {
                    tripProgressViewModel.completedTripsCount = 0
                    UserDefaults.standard.set(0, forKey: "completedTripsCount")
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.8))
                .cornerRadius(8)
                .font(.caption)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
}

// MARK: - Subscription Status Section
struct SubscriptionStatusSection: View {
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var showingUpgrade = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Subscription Status")
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal)

            VStack(spacing: 12) {
                if let subscription = subscriptionManager.currentSubscription {
                    SubscriptionStatusCard(
                        subscription: subscription,
                        tripLimitInfo: subscriptionManager.tripLimitInfo,
                        onUpgrade: { showingUpgrade = true }
                    )
                } else {
                    // Loading state
                    VStack(spacing: 8) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        Text("Loading subscription...")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(0.05))
                    )
                }
            }
            .padding(.horizontal)
        }
        .onAppear {
            Task {
                subscriptionManager.loadSubscription()
            }
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionCheckoutView()
        }
    }
}

// MARK: - Subscription Status Card
struct SubscriptionStatusCard: View {
    let subscription: Subscription
    let tripLimitInfo: TripLimitInfo?
    let onUpgrade: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Subscription Type
            HStack {
                Image(
                    systemName: subscription.subscriptionType != .free
                        ? "crown.fill" : "person.fill"
                )
                .font(.title2)
                .foregroundColor(subscription.subscriptionType != .free ? .yellow : .blue)
                .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(subscription.subscriptionType != .free ? "Premium" : "Free")
                        .font(.headline)
                        .foregroundColor(.white)

                    Text(subscription.subscriptionType.description)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                }

                Spacer()

                if subscription.subscriptionType == .free {
                    Button("Upgrade") {
                        onUpgrade()
                    }
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        LinearGradient(
                            colors: [.yellow, .orange],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(8)
                }
            }

            // Trip Usage
            if subscription.subscriptionType == .free {
                VStack(spacing: 8) {
                    HStack {
                        Text("Free tier:")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))

                        Spacer()

                        Text(subscription.remainingTrips > 0 ? "1 trip available" : "Used today")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                    }

                    // Trip limit info
                    if let tripInfo = tripLimitInfo {
                        Text(tripInfo.message)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                }
            } else {
                HStack {
                    Image(systemName: "infinity")
                        .foregroundColor(.yellow)
                    Text("Unlimited trips")
                        .font(.subheadline)
                        .foregroundColor(.white)
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
}

struct SettingsButtonStyle: ButtonStyle {
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(isDestructive ? Color.red : Color.white)
            .background(isDestructive ? Color.red.opacity(0.16) : Color.laneSurface,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct InstructionsView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    instructionSection(
                        title: "1. Add to Contacts",
                        description:
                            "First, add Snooze Lane to your contacts using the 'Add to Contacts' button.",
                        icon: "person.crop.circle.badge.plus"
                    )

                    instructionSection(
                        title: "2. Add to Favorites",
                        description:
                            "Open the saved contact and tap the star icon to add it to your Favorites.",
                        icon: "star.fill"
                    )

                    instructionSection(
                        title: "3. Enable in Do Not Disturb",
                        description:
                            "Go to Settings > Focus > Do Not Disturb > People > Add People, and select Snooze Lane from your contacts.",
                        icon: "moon.fill"
                    )

                    instructionSection(
                        title: "4. Set Custom Ringtone",
                        description:
                            "Open the Snooze Lane contact, tap Edit, and set a distinct ringtone to ensure you won't miss our calls.",
                        icon: "music.note"
                    )

                    Text(
                        "Note: These steps ensure you'll receive our wake-up calls even when your phone is on Do Not Disturb mode."
                    )
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .padding(.top)
                }
                .padding()
            }
            .navigationTitle("Setup Instructions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func instructionSection(title: String, description: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(Color.laneAccent)
                Text(title)
                    .font(.headline)
            }
            Text(description)
                .font(.body)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.08))
        )
    }
}

// MARK: - Location Permissions View
struct LocationPermissionsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var locationManager: LocationManager

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "location.circle.fill")
                        .font(.system(size: 60))
                        .fontWeight(.bold)
                        .foregroundColor(.blue)

                    Text("Location Permissions")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Text("Choose how Snooze Lane can access your location")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.top)

                // Permission Options
                VStack(spacing: 16) {
                    PermissionOptionButton(
                        title: "Never",
                        subtitle: "Snooze Lane cannot access your location",
                        icon: "xmark.circle.fill",
                        color: .red,
                        action: {
                            requestLocationPermission(.denied)
                        }
                    )

                    PermissionOptionButton(
                        title: "While Using App",
                        subtitle: "Snooze Lane can access your location only when the app is open",
                        icon: "location.circle.fill",
                        color: .blue,
                        action: {
                            requestLocationPermission(.authorizedWhenInUse)
                        }
                    )

                    PermissionOptionButton(
                        title: "Always Allow",
                        subtitle:
                            "Snooze Lane can access your location even when the app is closed",
                        icon: "location.fill",
                        color: .green,
                        action: {
                            requestLocationPermission(.authorizedAlways)
                        }
                    )
                }
                .padding(.horizontal)

                Spacer()

                // Current Status
                VStack(spacing: 8) {
                    Text("Current Status:")
                        .font(.headline)
                        .foregroundColor(.white)

                    Text(getCurrentPermissionStatus())
                        .font(.subheadline)
                        .foregroundColor(.blue)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.blue.opacity(0.2))
                        .cornerRadius(8)
                }
                .padding(.bottom)
            }
            .background(Color.black)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func requestLocationPermission(_ status: CLAuthorizationStatus) {
        print("📍 Requesting location permission: \(status.rawValue)")

        switch status {
        case .denied:
            // Open system settings
            if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsUrl)
            }
        case .authorizedWhenInUse, .authorizedAlways:
            // Request permission through location manager
            locationManager.requestAuthorization()
        default:
            break
        }
    }

    private func getCurrentPermissionStatus() -> String {
        guard let status = locationManager.authorizationStatus else {
            return "Not Determined"
        }

        switch status {
        case .notDetermined:
            return "Not Determined"
        case .restricted, .denied:
            return "Never"
        case .authorizedAlways:
            return "Always Allow"
        case .authorizedWhenInUse:
            return "While Using App"
        @unknown default:
            return "Unknown"
        }
    }
}

// MARK: - Permission Option Button
struct PermissionOptionButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.white)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color.gray.opacity(0.2))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView().environmentObject(LoginViewModel())
    }
}

#Preview {
    SettingsView()
}

// MARK: - Helper Methods
extension SettingsView {

    func exportTripHistory() {
        // Create a simple trip history report for now
        let tripHistoryText = """
            SnoozeLane Trip History Report

            Total Completed Trips: \(tripProgressViewModel.completedTripsCount)
            Total Distance: \(String(format: "%.1f", tripProgressViewModel.totalDistance / 1000)) km
            Total Duration: \(Int(tripProgressViewModel.totalDuration / 60)) minutes
            Total Wake-up Calls: \(tripProgressViewModel.totalCalls)

            Note: Detailed trip history will be available in a future update.
            """

        // Create and share the document
        let activityVC = UIActivityViewController(
            activityItems: [tripHistoryText],
            applicationActivities: nil
        )

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = windowScene.windows.first
        {
            window.rootViewController?.present(activityVC, animated: true)
        }
    }
}

// MARK: - Review Popup View
struct ReviewPopupView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.yellow)

                    Text("Feedback & Sharing")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Text(
                        "Share your thoughts about SnoozeLane and help others discover our beta app!"
                    )
                    .font(.body)
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                }

                // Rating Options
                VStack(spacing: 20) {
                    Button(action: {
                        // Open contact page for review
                        if let url = URL(string: "https://snoozelane.webflow.io/contact-us") {
                            UIApplication.shared.open(url)
                        }
                        dismiss()
                    }) {
                        HStack {
                            Image(systemName: "pencil.circle.fill")
                                .foregroundColor(.orange)
                            Text("Write a Review")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.orange)
                        .cornerRadius(12)
                    }

                    Button(action: {
                        // Share beta testing link
                        let betaURL = "https://snoozelane.webflow.io/"
                        let shareText =
                            "Check out SnoozeLane - the app that ensures you never miss your stop while napping during commutes! 🚌💤\n\nBeta testing link: \(betaURL)"
                        let activityVC = UIActivityViewController(
                            activityItems: [shareText, betaURL],
                            applicationActivities: nil
                        )

                        if let windowScene = UIApplication.shared.connectedScenes.first
                            as? UIWindowScene,
                            let window = windowScene.windows.first
                        {
                            window.rootViewController?.present(activityVC, animated: true)
                        }

                        dismiss()
                    }) {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundColor(.green)
                            Text("Share SnoozeLane")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .cornerRadius(12)
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 40)
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
    }
}

// MARK: - Add Contact Sheet
struct AddContactSheet: View {
    let twilioPhoneNumber: String
    let onContactSaved: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isCreatingContact = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "person.badge.plus.fill")
                        .font(.system(size: 50))
                        .foregroundColor(.blue)

                    Text("Add Snooze Lane to Contacts")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Text(
                        "This will add Snooze Lane to your phone contacts so you can receive wake-up calls even when Do Not Disturb is enabled."
                    )
                    .font(.body)
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                }

                // Contact Details
                VStack(alignment: .center, spacing: 16) {
                    Text("Contact Details")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 32)

                    VStack(spacing: 12) {
                        HStack {
                            Image(systemName: "person.circle.fill")
                                .foregroundColor(.blue)
                            Text("Name: Snooze Lane")
                                .foregroundColor(.white)
                            Spacer()
                        }

                        HStack {
                            Image(systemName: "phone.circle.fill")
                                .foregroundColor(.green)
                            Text("Phone: \(twilioPhoneNumber)")
                                .foregroundColor(.white)
                            Spacer()
                        }

                        HStack {
                            Image(systemName: "note.text")
                                .foregroundColor(.orange)
                            Text("Note: Wake-up service")
                                .foregroundColor(.white)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 32)
                }

                // Do Not Disturb Instructions
                VStack(alignment: .center, spacing: 16) {
                    Text("Important: Enable Do Not Disturb Bypass")
                        .font(.headline)
                        .foregroundColor(.orange)
                        .padding(.horizontal, 32)

                    VStack(alignment: .center, spacing: 12) {
                        Text("To ensure you receive wake-up calls:")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.9))
                            .multilineTextAlignment(.center)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("1. Go to Settings > Focus > Do Not Disturb")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))

                            Text("2. Tap 'People' under 'Allow Notifications From'")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))

                            Text("3. Add 'Snooze Lane' to the allowed contacts")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))

                            Text("4. This ensures calls will ring even when Do Not Disturb is on")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        .padding(.leading, 16)
                    }
                    .padding(.horizontal, 32)
                }

                // Action Buttons
                VStack(spacing: 16) {
                    Button(action: createContact) {
                        HStack {
                            if isCreatingContact {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "person.badge.plus")
                            }
                            Text(isCreatingContact ? "Creating..." : "Add to Contacts")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(isCreatingContact ? Color.gray : Color.blue)
                        .cornerRadius(12)
                    }
                    .disabled(isCreatingContact)

                    Button("Cancel") {
                        dismiss()
                    }
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.3))
                    .cornerRadius(12)
                }
                .padding(.horizontal, 32)

                Spacer()
            }
            .padding(.top, 20)
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .alert("Error", isPresented: $showError) {
                Button("OK") {}
            } message: {
                Text(errorMessage)
            }
        }
    }

    private func createContact() {
        isCreatingContact = true

        let store = CNContactStore()
        let contact = CNMutableContact()

        // Set the name and other details
        contact.givenName = "Snooze Lane"
        contact.note = "Wake-up service - Add to favorites for Do Not Disturb bypass"

        // Set the phone number
        contact.phoneNumbers = [
            CNLabeledValue(
                label: CNLabelPhoneNumberMain,
                value: CNPhoneNumber(stringValue: twilioPhoneNumber))
        ]

        // Set the contact image if available
        if let imageData = UIImage(named: "appLogo")?.pngData() {
            contact.imageData = imageData
        }

        let saveRequest = CNSaveRequest()
        saveRequest.add(contact, toContainerWithIdentifier: nil)

        do {
            try store.execute(saveRequest)
            print("✅ Contact saved successfully")
            onContactSaved(true)
            dismiss()
        } catch {
            print("❌ Failed to save contact: \(error)")
            errorMessage = "Failed to save contact: \(error.localizedDescription)"
            showError = true
            onContactSaved(false)
        }

        isCreatingContact = false
    }
}

// MARK: - Admin User View Toggle
struct AdminUserViewToggle: View {
    @AppStorage("adminSimulatedUserType") private var simulatedUserType: String = "admin"
    @StateObject private var subscriptionManager = SubscriptionManager()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "theatermasks.fill")
                    .font(.title2)
                    .foregroundColor(.purple)
                    .frame(width: 24)

                Text("View As User Type")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.9))

                Spacer()
            }

            // Segmented Picker for user type
            Picker("User Type", selection: $simulatedUserType) {
                Text("Free").tag("free")
                Text("Premium").tag("premium")
                Text("Admin").tag("admin")
            }
            .pickerStyle(.segmented)
            .onChange(of: simulatedUserType) { _, newValue in
                applyUserTypeSimulation(newValue)
            }

            // Status indicator
            HStack {
                Circle()
                    .fill(
                        simulatedUserType == "admin"
                            ? Color.purple
                            : (simulatedUserType == "premium" ? Color.blue : Color.gray)
                    )
                    .frame(width: 8, height: 8)

                Text("Currently viewing as: \(simulatedUserType.capitalized)")
                    .font(.caption)
                    .foregroundColor(.gray)

                Spacer()
            }
            .padding(.leading, 32)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.purple.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.purple.opacity(0.3), lineWidth: 1)
                )
        )
    }

    private func applyUserTypeSimulation(_ userType: String) {
        print("🎭 Admin simulating user type: \(userType)")

        // Create a simulated subscription based on selected type
        Task {
            switch userType {
            case "free":
                await simulateFreeUser()
            case "premium":
                await simulatePremiumUser()
            case "admin":
                await restoreAdminUser()
            default:
                break
            }
        }
    }

    private func simulateFreeUser() async {
        print("🎭 Simulating Free User view")
        // Temporarily change subscription to free for testing
        // Note: This is for UI testing only, doesn't affect actual subscription
        DispatchQueue.main.async {
            // Post notification to update UI components
            NotificationCenter.default.post(
                name: Notification.Name("adminSimulateUserType"),
                object: nil,
                userInfo: ["userType": "free"]
            )
        }
    }

    private func simulatePremiumUser() async {
        print("🎭 Simulating Premium User view")
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: Notification.Name("adminSimulateUserType"),
                object: nil,
                userInfo: ["userType": "premium"]
            )
        }
    }

    private func restoreAdminUser() async {
        print("🎭 Restoring Admin view")
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: Notification.Name("adminSimulateUserType"),
                object: nil,
                userInfo: ["userType": "admin"]
            )
        }
    }
}

// MARK: - Admin Section
struct AdminSection: View {
    @Binding var showAdminView: Bool
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @AppStorage("adminSimulatedUserType") private var simulatedUserType: String = "admin"
    @State private var accessCode: String = ""
    @State private var showingAccessCodeAlert = false
    @State private var accessCodeMessage = ""
    @State private var showGeneratedCodesView = false

    var body: some View {
        Group {
            if isAdminUser() {
                adminSectionContent
            }
        }
    }

    private var adminSectionContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Only show "Admin" heading when simulating admin user
            if simulatedUserType == "admin" {
                Text("Admin")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal)
            }

            VStack(spacing: 12) {
                // Show different content based on simulated user type
                if simulatedUserType == "free" || simulatedUserType == "premium" {
                    // Promo Code Entry for Free/Premium User View
                    VStack(spacing: 12) {
                        Text("Enter Promo Code")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        HStack {
                            Image(systemName: "key.fill")
                                .font(.title2)
                                .foregroundColor(.orange)

                            TextField("Enter promo code", text: $accessCode)
                                .textFieldStyle(PlainTextFieldStyle())
                                .autocapitalization(.allCharacters)
                                .disableAutocorrection(true)
                                .foregroundColor(.white)
                                .onChange(of: accessCode) { _, newValue in
                                    // Auto-format to SNOOZE-XXXXXXXX
                                    let filtered = newValue.uppercased().filter {
                                        $0.isLetter || $0.isNumber || $0 == "-"
                                    }

                                    if filtered.hasPrefix("SNOOZE-") {
                                        // Limit to 8 characters after SNOOZE-
                                        let suffix = String(filtered.dropFirst(7)).prefix(8)
                                        accessCode = "SNOOZE-" + suffix
                                    } else if filtered.hasPrefix("SNOOZE")
                                        && !filtered.hasPrefix("SNOOZE-")
                                    {
                                        // Add dash if missing
                                        let suffix = String(filtered.dropFirst(6)).prefix(8)
                                        accessCode = "SNOOZE-" + suffix
                                    } else {
                                        // Start with SNOOZE- if not present
                                        let clean = filtered.prefix(8)
                                        accessCode = "SNOOZE-" + clean
                                    }
                                }

                            Button("Apply") {
                                validateAccessCode()
                            }
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.orange)
                            .cornerRadius(8)
                            .disabled(accessCode.count != 16)  // SNOOZE-XXXXXXXX = 16 chars
                            .opacity(accessCode.count == 16 ? 1.0 : 0.5)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.laneSurface)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.horizontal)

                        if !accessCodeMessage.isEmpty {
                            Text(accessCodeMessage)
                                .font(.caption)
                                .foregroundColor(accessCodeMessage.contains("✅") ? .green : .red)
                                .padding(.horizontal)
                        }
                    }
                } else {
                    // Admin Functions (Generate Codes, etc.)
                    VStack(spacing: 12) {
                        Button(action: {
                            showAdminView = true
                        }) {
                            HStack {
                                Image(systemName: "key.fill")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                Text("Generate Premium Access Codes")
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                        .buttonStyle(SettingsButtonStyle())

                        Button(action: {
                            showGeneratedCodesView = true
                        }) {
                            HStack {
                                Image(systemName: "list.bullet.rectangle")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                Text("View Generated Codes")
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                        .buttonStyle(SettingsButtonStyle())
                    }
                }

                // User View Simulator (always show for admin)
                AdminUserViewToggle()
            }
            .padding(.horizontal)
        }
        .alert("Promo Code Result", isPresented: $showingAccessCodeAlert) {
            Button("OK") {}
        } message: {
            Text(accessCodeMessage)
        }
        .sheet(isPresented: $showGeneratedCodesView) {
            GeneratedCodesView()
        }
    }

    private func validateAccessCode() {
        let trimmed = accessCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == 16 else {
            accessCodeMessage = "❌ Please enter a valid promo code (e.g. SNOOZE-XXXXXXXX)"
            showingAccessCodeAlert = true
            return
        }
        guard trimmed.hasPrefix("SNOOZE-") else {
            accessCodeMessage = "❌ Invalid promo code format"
            showingAccessCodeAlert = true
            return
        }

        Task {
            do {
                let isValid = try await subscriptionManager.validatePremiumAccessCode(trimmed)
                await MainActor.run {
                    if isValid {
                        Task {
                            await subscriptionManager.grantPremiumAccess(code: trimmed)
                            await MainActor.run {
                                accessCodeMessage =
                                    "✅ Promo code accepted! Premium features activated."
                                showingAccessCodeAlert = true
                                accessCode = ""
                                subscriptionManager.loadSubscription()
                            }
                        }
                    } else {
                        accessCodeMessage = "❌ Invalid or already used promo code."
                        showingAccessCodeAlert = true
                    }
                }
            } catch {
                await MainActor.run {
                    if let subError = error as? SubscriptionError {
                        switch subError {
                        case .accessCodeAlreadyUsed:
                            accessCodeMessage = "❌ This promo code has already been used."
                        case .accessCodeExpired:
                            accessCodeMessage = "❌ This promo code has expired."
                        default:
                            accessCodeMessage = "❌ Invalid promo code."
                        }
                    } else {
                        accessCodeMessage = "❌ Error validating code. Please try again."
                    }
                    showingAccessCodeAlert = true
                }
            }
        }
    }

    private func isAdminUser() -> Bool {
        // Check if current user is an admin
        guard let user = Auth.auth().currentUser,
            let phoneNumber = user.phoneNumber
        else {
            return false
        }

        // Define admin phone numbers (should match the ones in Firebase Functions)
        let adminPhoneNumbers = [
            "+12014914088"  // Only this account has admin access
        ]

        return adminPhoneNumbers.contains(phoneNumber)
    }
}

// MARK: - Admin Code Generator View
struct AdminCodeGeneratorView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var generatedCode: String = ""
    @State private var duration: Int = 365
    @State private var description: String = "Premium access code"
    @State private var isGenerating = false
    @State private var generationMessage = ""
    @State private var showingCode = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.yellow)

                    Text("Generate Premium Access Code")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    Text("Create premium access codes for testing or special users")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
                .padding(.top)

                // Form
                VStack(spacing: 20) {
                    // Duration
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Duration (days)")
                            .font(.headline)
                            .foregroundColor(.white)

                        HStack {
                            TextField("365", value: $duration, format: .number)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .keyboardType(.numberPad)

                            Text("days")
                                .foregroundColor(.white)
                        }
                    }

                    // Description
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Description")
                            .font(.headline)
                            .foregroundColor(.white)

                        TextField("Premium access code", text: $description)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }

                    // Generate Button
                    Button(action: generateAccessCode) {
                        HStack {
                            if isGenerating {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                            } else {
                                Image(systemName: "key.fill")
                            }

                            Text(isGenerating ? "Generating..." : "Generate Access Code")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(
                                colors: [.yellow, .orange],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                    }
                    .disabled(isGenerating || duration <= 0)

                    // Generated Code Display
                    if !generatedCode.isEmpty && showingCode {
                        VStack(spacing: 12) {
                            Text("Generated Access Code")
                                .font(.headline)
                                .foregroundColor(.white)

                            Text(generatedCode)
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundColor(.yellow)
                                .padding()
                                .background(Color.black.opacity(0.3))
                                .cornerRadius(8)

                            Button(action: {
                                UIPasteboard.general.string = generatedCode
                            }) {
                                HStack {
                                    Image(systemName: "doc.on.doc")
                                    Text("Copy to Clipboard")
                                }
                                .foregroundColor(.blue)
                            }
                        }
                        .padding()
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(12)
                    }

                    // Message
                    if !generationMessage.isEmpty {
                        Text(generationMessage)
                            .foregroundColor(generationMessage.contains("✅") ? .green : .red)
                            .multilineTextAlignment(.center)
                            .padding()
                            .background(Color.black.opacity(0.3))
                            .cornerRadius(8)
                    }
                }

                Spacer()
            }
            .padding()
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Admin")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                })
        }
    }

    private func generateAccessCode() {
        guard duration > 0 else {
            generationMessage = "❌ Please enter a valid duration"
            return
        }

        isGenerating = true
        generationMessage = ""
        generatedCode = ""
        showingCode = false

        Task {
            do {
                let code = try await subscriptionManager.generatePremiumAccessCode(
                    duration: duration,
                    description: description
                )

                await MainActor.run {
                    generatedCode = code
                    showingCode = true
                    isGenerating = false
                    generationMessage = "✅ Access code generated successfully!"
                }
            } catch {
                await MainActor.run {
                    isGenerating = false
                    generationMessage =
                        "❌ Error generating access code: \(error.localizedDescription)"
                }
            }
        }
    }
}

// MARK: - Subscription Settings View
struct SubscriptionSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var showingCancelConfirmation = false
    @State private var showingDowngradeConfirmation = false
    @State private var isProcessing = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var showingAlert = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    VStack(spacing: 16) {
                        Image(systemName: "creditcard.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)

                        Text("Subscription Settings")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Text("Manage your subscription and billing")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top)

                    // Current Subscription Status
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Current Plan")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        if let subscription = subscriptionManager.currentSubscription {
                            VStack(spacing: 12) {
                                HStack {
                                    Image(
                                        systemName: subscription.subscriptionType != .free
                                            ? "crown.fill" : "person.fill"
                                    )
                                    .font(.title2)
                                    .foregroundColor(
                                        subscription.subscriptionType != .free ? .yellow : .gray)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(
                                            subscription.subscriptionType != .free
                                                ? "Premium" : "Free"
                                        )
                                        .font(.headline)
                                        .foregroundColor(.white)

                                        Text(
                                            subscription.subscriptionType != .free
                                                ? "Unlimited trips"
                                                : "1 trip per day, resets at midnight"
                                        )
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    }

                                    Spacer()

                                    if subscription.subscriptionType != .free {
                                        Text("Active")
                                            .font(.caption)
                                            .foregroundColor(.green)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.green.opacity(0.2))
                                            .cornerRadius(8)
                                    }
                                }
                                .padding()
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(12)

                                // Subscription Details (for premium users)
                                if subscription.subscriptionType != .free {
                                    VStack(spacing: 8) {
                                        HStack {
                                            Text("Subscription Type:")
                                                .foregroundColor(.gray)
                                            Spacer()
                                            Text(getSubscriptionTypeDisplay(subscription))
                                                .foregroundColor(.white)
                                        }

                                        if let expiryDate = subscription.expiryDate {
                                            HStack {
                                                Text("Next Billing:")
                                                    .foregroundColor(.gray)
                                                Spacer()
                                                Text(formatDate(expiryDate))
                                                    .foregroundColor(.white)
                                            }
                                        }

                                        HStack {
                                            Text("Started:")
                                                .foregroundColor(.gray)
                                            Spacer()
                                            Text(formatDate(subscription.startDate))
                                                .foregroundColor(.white)
                                        }

                                        HStack {
                                            Text("Total Trips:")
                                                .foregroundColor(.gray)
                                            Spacer()
                                            Text("\(subscription.totalTripsCompleted)")
                                                .foregroundColor(.white)
                                        }
                                    }
                                    .padding()
                                    .background(Color.gray.opacity(0.1))
                                    .cornerRadius(12)
                                }
                            }
                            .padding(.horizontal)
                        } else {
                            Text("Loading subscription details...")
                                .foregroundColor(.gray)
                                .padding()
                        }
                    }

                    // Management Actions
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Manage Subscription")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        VStack(spacing: 12) {
                            if let subscription = subscriptionManager.currentSubscription,
                                subscription.subscriptionType != .free
                            {
                                // Cancel Subscription Button
                                Button(action: {
                                    showingCancelConfirmation = true
                                }) {
                                    HStack {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(.red)
                                        Text("Cancel Subscription")
                                            .fontWeight(.medium)
                                            .foregroundColor(.red)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .buttonStyle(SettingsButtonStyle(isDestructive: true))
                                .disabled(isProcessing)

                                // Downgrade to Free Button
                                Button(action: {
                                    showingDowngradeConfirmation = true
                                }) {
                                    HStack {
                                        Image(systemName: "arrow.down.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(.orange)
                                        Text("Downgrade to Free Plan")
                                            .fontWeight(.medium)
                                            .foregroundColor(.orange)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .buttonStyle(SettingsButtonStyle())
                                .disabled(isProcessing)
                            } else {
                                // Upgrade Button (for free users)
                                Button(action: {
                                    dismiss()
                                    // This would open the subscription upgrade view
                                }) {
                                    HStack {
                                        Image(systemName: "arrow.up.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(.blue)
                                        Text("Upgrade to Premium")
                                            .fontWeight(.medium)
                                            .foregroundColor(.blue)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                .buttonStyle(SettingsButtonStyle())
                            }
                        }
                        .padding(.horizontal)
                    }

                    Spacer()
                }
                .padding()
                .background(Color.black.ignoresSafeArea())
            }
            .navigationTitle("Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                })
        }
        .alert("Cancel Subscription", isPresented: $showingCancelConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Yes, Cancel", role: .destructive) {
                cancelSubscription()
            }
        } message: {
            Text(
                "Are you sure you want to cancel your subscription? You'll lose access to premium features at the end of your current billing period."
            )
        }
        .alert("Downgrade to Free", isPresented: $showingDowngradeConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Yes, Downgrade", role: .destructive) {
                downgradeToFree()
            }
        } message: {
            Text(
                "Are you sure you want to downgrade to the free plan? You'll lose access to premium features immediately."
            )
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("OK") {}
        } message: {
            Text(alertMessage)
        }
        .onAppear {
            subscriptionManager.loadSubscription()
        }
    }

    private func getSubscriptionTypeDisplay(_ subscription: Subscription) -> String {
        switch subscription.subscriptionType {
        case .commuterMonthly, .commuterAnnual, .workWarriorMonthly, .workWarriorAnnual:
            // Determine if it's monthly or annual based on expiry date
            if let expiryDate = subscription.expiryDate {
                let daysBetween =
                    Calendar.current.dateComponents(
                        [.day], from: subscription.startDate, to: expiryDate
                    ).day ?? 0
                if daysBetween > 300 {  // More than ~10 months, likely annual
                    return "Premium Annual ($29.99/year)"
                } else {
                    return "Premium Monthly ($3.99/month)"
                }
            } else {
                return "Premium ($3.99/month)"
            }
        case .free:
            return "Free"
        case .lightPack:
            return "Light Pack"
        case .admin:
            return "Admin"
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private func cancelSubscription() {
        isProcessing = true

        Task {
            do {
                // This would call a Firebase Function to cancel the Stripe subscription
                // For now, we'll simulate the cancellation
                try await Task.sleep(nanoseconds: 2_000_000_000)  // 2 seconds

                await MainActor.run {
                    isProcessing = false
                    alertTitle = "Subscription Cancelled"
                    alertMessage =
                        "Your subscription has been cancelled. You'll retain premium access until the end of your current billing period."
                    showingAlert = true

                    // Refresh subscription data
                    subscriptionManager.loadSubscription()
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    alertTitle = "Error"
                    alertMessage = "Failed to cancel subscription. Please try again."
                    showingAlert = true
                }
            }
        }
    }

    private func downgradeToFree() {
        isProcessing = true

        Task {
            do {
                // This would call a Firebase Function to immediately downgrade to free
                // For now, we'll simulate the downgrade
                try await Task.sleep(nanoseconds: 2_000_000_000)  // 2 seconds

                await MainActor.run {
                    isProcessing = false
                    alertTitle = "Downgraded to Free"
                    alertMessage =
                        "You've been downgraded to the free plan. You now have 1 free trip per day, resets at midnight."
                    showingAlert = true

                    // Refresh subscription data
                    subscriptionManager.loadSubscription()
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    alertTitle = "Error"
                    alertMessage = "Failed to downgrade subscription. Please try again."
                    showingAlert = true
                }
            }
        }
    }
}
