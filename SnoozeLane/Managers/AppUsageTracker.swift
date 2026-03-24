import Foundation
import UIKit

// MARK: - App Usage Tracker
/// Tracks app usage patterns to correlate with sleep quality
class AppUsageTracker: ObservableObject {
    static let shared = AppUsageTracker()
    
    @Published var todayUsageMinutes: Double = 0
    @Published var tripUsageMinutes: Double = 0
    
    private var sessionStartTime: Date?
    private var isOnTrip: Bool = false
    private let userDefaults = UserDefaults.standard
    
    // Keys for UserDefaults
    private let usageDataKey = "app_usage_data"
    private let lastSaveKey = "last_usage_save"
    
    private init() {
        setupNotifications()
        loadTodayUsage()
    }
    
    // MARK: - Setup
    
    private func setupNotifications() {
        // Track when app becomes active/inactive
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillTerminate),
            name: UIApplication.willTerminateNotification,
            object: nil
        )
    }
    
    // MARK: - Session Tracking
    
    @objc private func appDidBecomeActive() {
        sessionStartTime = Date()
        print("📱 App session started")
    }
    
    @objc private func appWillResignActive() {
        endCurrentSession()
    }
    
    @objc private func appWillTerminate() {
        endCurrentSession()
        saveUsageData()
    }
    
    private func endCurrentSession() {
        guard let startTime = sessionStartTime else { return }
        
        let sessionDuration = Date().timeIntervalSince(startTime)
        let sessionMinutes = sessionDuration / 60.0
        
        // Update today's usage
        todayUsageMinutes += sessionMinutes
        
        // Update trip usage if on a trip
        if isOnTrip {
            tripUsageMinutes += sessionMinutes
        }
        
        print("📱 App session ended: \(String(format: "%.1f", sessionMinutes)) minutes")
        
        // Save usage data
        saveUsageData()
        
        sessionStartTime = nil
    }
    
    // MARK: - Trip Status
    
    /// Call this when a trip starts
    func startTrip() {
        isOnTrip = true
        print("🚗 Trip started - tracking app usage during trip")
    }
    
    /// Call this when a trip ends
    func endTrip() {
        isOnTrip = false
        print("🚗 Trip ended")
    }
    
    // MARK: - Data Persistence
    
    private func saveUsageData() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        // Load existing data
        var usageData = loadUsageData()
        
        // Create or update today's entry
        let todayEntry = AppUsageEntry(
            date: today,
            totalMinutes: todayUsageMinutes,
            tripMinutes: tripUsageMinutes
        )
        
        // Remove old entry for today if exists
        usageData.removeAll { calendar.isDate($0.date, inSameDayAs: today) }
        
        // Add new entry
        usageData.append(todayEntry)
        
        // Keep only last 90 days
        let ninetyDaysAgo = calendar.date(byAdding: .day, value: -90, to: Date())!
        usageData = usageData.filter { $0.date >= ninetyDaysAgo }
        
        // Save to UserDefaults
        if let encoded = try? JSONEncoder().encode(usageData) {
            userDefaults.set(encoded, forKey: usageDataKey)
            userDefaults.set(Date(), forKey: lastSaveKey)
        }
    }
    
    private func loadUsageData() -> [AppUsageEntry] {
        guard let data = userDefaults.data(forKey: usageDataKey),
              let decoded = try? JSONDecoder().decode([AppUsageEntry].self, from: data) else {
            return []
        }
        return decoded
    }
    
    private func loadTodayUsage() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        let usageData = loadUsageData()
        
        if let todayEntry = usageData.first(where: { calendar.isDate($0.date, inSameDayAs: today) }) {
            todayUsageMinutes = todayEntry.totalMinutes
            tripUsageMinutes = todayEntry.tripMinutes
        } else {
            // Check if it's a new day and reset
            if let lastSave = userDefaults.object(forKey: lastSaveKey) as? Date,
               !calendar.isDate(lastSave, inSameDayAs: today) {
                todayUsageMinutes = 0
                tripUsageMinutes = 0
            }
        }
    }
    
    // MARK: - Public Methods
    
    /// Get app usage for a specific date
    func getUsage(for date: Date) -> AppUsageEntry? {
        let calendar = Calendar.current
        let usageData = loadUsageData()
        return usageData.first { calendar.isDate($0.date, inSameDayAs: date) }
    }
    
    /// Get app usage for a date range
    func getUsage(from startDate: Date, to endDate: Date) -> [AppUsageEntry] {
        let usageData = loadUsageData()
        return usageData.filter { $0.date >= startDate && $0.date <= endDate }
    }
    
    /// Get average daily usage for the last N days
    func getAverageUsage(lastDays: Int) -> Double {
        let calendar = Calendar.current
        let startDate = calendar.date(byAdding: .day, value: -lastDays, to: Date())!
        let usage = getUsage(from: startDate, to: Date())
        
        guard !usage.isEmpty else { return 0 }
        
        let totalMinutes = usage.reduce(0.0) { $0 + $1.totalMinutes }
        return totalMinutes / Double(usage.count)
    }
    
    /// Get correlation between app usage and sleep quality
    func getUsageCorrelation(with sleepData: [DashboardDayData]) -> UsageCorrelation {
        let calendar = Calendar.current
        var highUsageLowSleep = 0
        var lowUsageHighSleep = 0
        var totalDays = 0
        
        for sleepDay in sleepData {
            if let usage = getUsage(for: sleepDay.date) {
                totalDays += 1
                
                // High usage = > 60 minutes, Low sleep = < 7 hours
                if usage.totalMinutes > 60 && sleepDay.sleepHours < 7 {
                    highUsageLowSleep += 1
                }
                
                // Low usage = < 30 minutes, High sleep = >= 7 hours
                if usage.totalMinutes < 30 && sleepDay.sleepHours >= 7 {
                    lowUsageHighSleep += 1
                }
            }
        }
        
        guard totalDays > 0 else {
            return UsageCorrelation(strength: 0, description: "Not enough data")
        }
        
        let correlationStrength = Double(highUsageLowSleep + lowUsageHighSleep) / Double(totalDays)
        
        var description = ""
        if correlationStrength > 0.6 {
            description = "Strong correlation: High app usage correlates with poor sleep"
        } else if correlationStrength > 0.3 {
            description = "Moderate correlation: App usage may affect sleep quality"
        } else {
            description = "Weak correlation: App usage doesn't significantly affect sleep"
        }
        
        return UsageCorrelation(strength: correlationStrength, description: description)
    }
}

// MARK: - App Usage Entry Model

struct AppUsageEntry: Codable, Identifiable {
    let id = UUID()
    let date: Date
    let totalMinutes: Double
    let tripMinutes: Double
    
    var formattedTotal: String {
        let hours = Int(totalMinutes) / 60
        let minutes = Int(totalMinutes) % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }
    
    enum CodingKeys: String, CodingKey {
        case date, totalMinutes, tripMinutes
    }
}

// MARK: - Usage Correlation Model

struct UsageCorrelation {
    let strength: Double // 0.0 to 1.0
    let description: String
}

