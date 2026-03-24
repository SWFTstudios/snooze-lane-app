//
//  UserPreferencesManager.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import FirebaseAuth
import FirebaseFirestore
import Foundation

class UserPreferencesManager: ObservableObject {
    static let shared = UserPreferencesManager()
    
    private let db = Firestore.firestore()
    private let userDefaults = UserDefaults.standard
    
    // Published properties for preferences
    @Published var healthKitEnabled: Bool = false
    @Published var useMetricUnits: Bool = false
    @Published var showTraffic: Bool = false
    @Published var selectedMapType: String = "Standard"
    @Published var defaultAlarmRadius: Double = 500.0
    
    // UserDefaults keys
    private enum Keys {
        static let healthKitEnabled = "healthKitEnabled"
        static let useMetricUnits = "useMetricUnits"
        static let showTraffic = "showTraffic"
        static let selectedMapType = "selectedMapType"
        static let defaultAlarmRadiusMeters = "defaultAlarmRadiusMeters"
    }
    
    private init() {
        loadLocalPreferences()
    }
    
    // MARK: - Load Preferences
    
    /// Load preferences from UserDefaults (local storage)
    func loadLocalPreferences() {
        healthKitEnabled = userDefaults.bool(forKey: Keys.healthKitEnabled)
        useMetricUnits = userDefaults.bool(forKey: Keys.useMetricUnits)
        showTraffic = userDefaults.bool(forKey: Keys.showTraffic)
        selectedMapType = userDefaults.string(forKey: Keys.selectedMapType) ?? "Standard"
        defaultAlarmRadius = userDefaults.double(forKey: Keys.defaultAlarmRadiusMeters)
        
        if defaultAlarmRadius == 0 {
            defaultAlarmRadius = 500.0
        }
        
        print("📱 Loaded local preferences:")
        print("   HealthKit: \(healthKitEnabled)")
        print("   Metric: \(useMetricUnits)")
        print("   Traffic: \(showTraffic)")
        print("   Map Type: \(selectedMapType)")
        print("   Alarm Radius: \(defaultAlarmRadius)m")
    }
    
    /// Load preferences from Firebase (cloud storage)
    func loadCloudPreferences() async {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("⚠️ Cannot load cloud preferences: User not logged in")
            return
        }
        
        do {
            let userRef = db.collection("Users").document(userId)
            let document = try await userRef.getDocument()
            
            if let data = document.data(), let preferences = data["preferences"] as? [String: Any] {
                print("☁️ Loading cloud preferences:")
                
                DispatchQueue.main.async {
                    if let healthKit = preferences[Keys.healthKitEnabled] as? Bool {
                        self.healthKitEnabled = healthKit
                        self.userDefaults.set(healthKit, forKey: Keys.healthKitEnabled)
                        print("   HealthKit: \(healthKit)")
                    }
                    
                    if let metric = preferences[Keys.useMetricUnits] as? Bool {
                        self.useMetricUnits = metric
                        self.userDefaults.set(metric, forKey: Keys.useMetricUnits)
                        print("   Metric: \(metric)")
                    }
                    
                    if let traffic = preferences[Keys.showTraffic] as? Bool {
                        self.showTraffic = traffic
                        self.userDefaults.set(traffic, forKey: Keys.showTraffic)
                        print("   Traffic: \(traffic)")
                    }
                    
                    if let mapType = preferences[Keys.selectedMapType] as? String {
                        self.selectedMapType = mapType
                        self.userDefaults.set(mapType, forKey: Keys.selectedMapType)
                        print("   Map Type: \(mapType)")
                    }
                    
                    if let alarmRadius = preferences[Keys.defaultAlarmRadiusMeters] as? Double {
                        self.defaultAlarmRadius = alarmRadius
                        self.userDefaults.set(alarmRadius, forKey: Keys.defaultAlarmRadiusMeters)
                        print("   Alarm Radius: \(alarmRadius)m")
                    }
                }
                
                print("✅ Cloud preferences loaded successfully")
            } else {
                print("ℹ️ No cloud preferences found, using local defaults")
            }
        } catch {
            print("❌ Error loading cloud preferences: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Save Preferences
    
    /// Save HealthKit preference to both local and cloud
    func saveHealthKitPreference(_ enabled: Bool) {
        print("💾 Saving HealthKit preference: \(enabled)")
        
        // Update published property
        DispatchQueue.main.async {
            self.healthKitEnabled = enabled
        }
        
        // Save to UserDefaults
        userDefaults.set(enabled, forKey: Keys.healthKitEnabled)
        print("   ✅ Saved to UserDefaults")
        
        // Save to cloud
        Task {
            await savePreferenceToCloud(key: Keys.healthKitEnabled, value: enabled)
        }
    }
    
    /// Save metric units preference
    func saveMetricUnitsPreference(_ enabled: Bool) {
        useMetricUnits = enabled
        userDefaults.set(enabled, forKey: Keys.useMetricUnits)
        
        Task {
            await savePreferenceToCloud(key: Keys.useMetricUnits, value: enabled)
        }
    }
    
    /// Save traffic preference
    func saveTrafficPreference(_ enabled: Bool) {
        showTraffic = enabled
        userDefaults.set(enabled, forKey: Keys.showTraffic)
        
        Task {
            await savePreferenceToCloud(key: Keys.showTraffic, value: enabled)
        }
    }
    
    /// Save map type preference
    func saveMapTypePreference(_ mapType: String) {
        selectedMapType = mapType
        userDefaults.set(mapType, forKey: Keys.selectedMapType)
        
        Task {
            await savePreferenceToCloud(key: Keys.selectedMapType, value: mapType)
        }
    }
    
    /// Save alarm radius preference
    func saveAlarmRadiusPreference(_ radius: Double) {
        defaultAlarmRadius = radius
        userDefaults.set(radius, forKey: Keys.defaultAlarmRadiusMeters)
        
        Task {
            await savePreferenceToCloud(key: Keys.defaultAlarmRadiusMeters, value: radius)
        }
    }
    
    // MARK: - Cloud Save Helper
    
    private func savePreferenceToCloud(key: String, value: Any) async {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("⚠️ Cannot save to cloud: User not logged in")
            return
        }
        
        let userRef = db.collection("Users").document(userId)
        
        do {
            // Use updateData with dot notation to merge nested fields
            try await userRef.updateData([
                "preferences.\(key)": value,
                "lastSyncedAt": FieldValue.serverTimestamp()
            ])
            
            print("☁️ Saved \(key) to cloud: \(value)")
        } catch let error as NSError {
            // If document doesn't exist, create it
            if error.code == FirestoreErrorCode.notFound.rawValue {
                try? await userRef.setData([
                    "preferences": [
                        key: value
                    ],
                    "lastSyncedAt": FieldValue.serverTimestamp()
                ], merge: true)
                print("☁️ Created preferences document and saved \(key): \(value)")
            } else {
                print("❌ Error saving preference to cloud: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Sync All Preferences
    
    /// Sync all local preferences to cloud
    func syncAllPreferencesToCloud() async {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("⚠️ Cannot sync to cloud: User not logged in")
            return
        }
        
        let preferences: [String: Any] = [
            Keys.healthKitEnabled: healthKitEnabled,
            Keys.useMetricUnits: useMetricUnits,
            Keys.showTraffic: showTraffic,
            Keys.selectedMapType: selectedMapType,
            Keys.defaultAlarmRadiusMeters: defaultAlarmRadius
        ]
        
        do {
            let userRef = db.collection("Users").document(userId)
            
            try await userRef.setData([
                "preferences": preferences,
                "lastSyncedAt": FieldValue.serverTimestamp()
            ], merge: true)
            
            print("☁️ All preferences synced to cloud successfully")
        } catch {
            print("❌ Error syncing preferences to cloud: \(error.localizedDescription)")
        }
    }
}

