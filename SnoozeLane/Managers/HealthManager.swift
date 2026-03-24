//
//  HealthManager.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/29/25.
//

import Foundation
import HealthKit

class HealthManager: ObservableObject {
    private let healthStore = HKHealthStore()

    // MARK: - Published Properties
    @Published var isAuthorized = false
    @Published var isHealthKitAvailable = false
    @Published var hasNewSleepData = false
    @Published var hasNewHeartRateData = false
    @Published var hasNewTemperatureData = false
    
    // Observer queries
    private var sleepObserverQuery: HKObserverQuery?
    private var heartRateObserverQuery: HKObserverQuery?
    private var temperatureObserverQuery: HKObserverQuery?

    init() {
        // Check if HealthKit is available
        isHealthKitAvailable = HKHealthStore.isHealthDataAvailable()
        if !isHealthKitAvailable {
            print("❌ HealthKit is not available on this device")
            return
        }
        
        // Check initial authorization status
        refreshAuthorizationStatus()
    }

    // MARK: - Authorization

    /// Refreshes the current HealthKit authorization status
    /// Note: HealthKit doesn't reveal read permission status for privacy reasons.
    /// We use getRequestStatusForAuthorization to check if we've requested before,
    /// and attempt a test query to verify actual read access.
    func refreshAuthorizationStatus() {
        guard isHealthKitAvailable else {
            isAuthorized = false
            return
        }
        
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!

        // Check if authorization has been requested before
        healthStore.getRequestStatusForAuthorization(toShare: [], read: [sleepType]) { [weak self] status, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error checking HealthKit authorization status: \(error)")
                    self?.isAuthorized = false
                    return
                }
                
                switch status {
                case .unnecessary:
                    // Authorization was already requested - verify by attempting a read
                    print("🏥 HealthKit: Authorization already requested, verifying read access...")
                    self?.verifyReadAccess()
                case .shouldRequest:
                    // Authorization hasn't been requested yet
                    print("🏥 HealthKit: Authorization not yet requested")
                    self?.isAuthorized = false
                case .unknown:
                    print("🏥 HealthKit: Authorization status unknown")
                    self?.isAuthorized = false
                @unknown default:
                    print("🏥 HealthKit: Unknown authorization status")
                    self?.isAuthorized = false
                }
            }
        }
    }
    
    /// Verifies read access by attempting a small test query
    private func verifyReadAccess() {
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let calendar = Calendar.current
        let now = Date()
        let startDate = calendar.date(byAdding: .day, value: -1, to: now)!
        
        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: now,
            options: .strictStartDate
        )
        
        let query = HKSampleQuery(
            sampleType: sleepType,
            predicate: predicate,
            limit: 1,
            sortDescriptors: nil
        ) { [weak self] _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("🏥 HealthKit read access denied: \(error.localizedDescription)")
                    self?.isAuthorized = false
                } else {
                    // If we get here without error, we have read access
                    // (even if samples is empty, no error means we can read)
                    print("✅ HealthKit read access verified")
                    self?.isAuthorized = true
                }
            }
        }
        
        healthStore.execute(query)
    }

    func requestHealthPermission(completion: @escaping (Bool) -> Void = { _ in }) {
        guard isHealthKitAvailable else {
            print("❌ HealthKit not available, cannot request permission")
            completion(false)
            return
        }
        
        // Define all health data types we want to read
        let typesToRead: Set<HKObjectType> = [
            // Sleep data
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
            // Body temperature
            HKObjectType.quantityType(forIdentifier: .bodyTemperature)!,
            // Heart rate metrics
            HKObjectType.quantityType(forIdentifier: .heartRate)!,
            HKObjectType.quantityType(forIdentifier: .restingHeartRate)!,
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!,
            // Respiratory rate
            HKObjectType.quantityType(forIdentifier: .respiratoryRate)!
        ]
        
        // Request read permission for all health data types
        healthStore.requestAuthorization(toShare: nil, read: typesToRead) { [weak self] success, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Health authorization error: \(error)")
                    self?.isAuthorized = false
                    completion(false)
                } else {
                    print("✅ Health authorization request completed: \(success)")
                    // Verify actual read access after authorization dialog
                    self?.verifyReadAccess()
                    // Enable background delivery for real-time updates
                    self?.enableBackgroundDelivery()
                    // Give a moment for the verification to complete
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        completion(self?.isAuthorized ?? false)
                    }
                }
            }
        }
    }

    /// Resets the authorization status (used when HealthKit sync is disabled)
    func resetAuthorizationStatus() {
        isAuthorized = false
        // Disable background delivery
        disableBackgroundDelivery()
        print("🔄 HealthKit authorization status reset")
    }
    
    func checkAuthorizationStatus(completion: @escaping (Bool) -> Void) {
        guard isHealthKitAvailable else {
            completion(false)
            return
        }
        
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!

        // Check if we need to request authorization
        healthStore.getRequestStatusForAuthorization(toShare: [], read: [sleepType]) { [weak self] status, error in
        DispatchQueue.main.async {
                if status == .unnecessary {
                    // Already requested, verify read access
                    self?.verifyReadAccess()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        completion(self?.isAuthorized ?? false)
                    }
                } else {
                    completion(false)
                }
            }
        }
    }

    // MARK: - Sleep Data Retrieval
    
    /// Fetches sleep data for a specific date range
    func fetchSleepData(startDate: Date, endDate: Date, completion: @escaping ([DailySleepData]) -> Void) {
        guard isHealthKitAvailable else {
            completion([])
            return
        }
        
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        
        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: endDate,
            options: .strictStartDate
        )
        
        let query = HKSampleQuery(
            sampleType: sleepType,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [
                NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
            ]
        ) { [weak self] _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error fetching sleep data: \(error)")
                    completion([])
                    return
                }
                
                guard let sleepSamples = samples as? [HKCategorySample] else {
                    print("⚠️ No sleep data found for date range")
                    completion([])
                    return
                }
                
                let dailyData = self?.processSleepSamplesIntoDailyData(sleepSamples, from: startDate, to: endDate) ?? []
                completion(dailyData)
            }
        }
        
        healthStore.execute(query)
    }

    func fetchSleepData(for trip: Trip, completion: @escaping (SleepData?) -> Void) {
        guard isHealthKitAvailable else {
            completion(nil)
            return
        }
        
        // Get sleep data for the day of the trip
        let calendar = Calendar.current
        let tripDate = calendar.startOfDay(for: trip.startTime)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: tripDate)!

        let predicate = HKQuery.predicateForSamples(
            withStart: tripDate,
            end: nextDay,
            options: .strictStartDate
        )

        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let query = HKSampleQuery(
            sampleType: sleepType,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [
                NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
            ]
        ) { [weak self] _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error fetching sleep data: \(error)")
                    completion(nil)
                    return
                }

                guard let sleepSamples = samples as? [HKCategorySample] else {
                    print("⚠️ No sleep data found for trip date")
                    completion(nil)
                    return
                }

                let sleepData = self?.processSleepSamples(sleepSamples)
                completion(sleepData)
            }
        }

        healthStore.execute(query)
    }
    
    // MARK: - Sleep Data Processing
    
    private func processSleepSamplesIntoDailyData(_ samples: [HKCategorySample], from startDate: Date, to endDate: Date) -> [DailySleepData] {
        let calendar = Calendar.current
        var dailyDataDict: [Date: (total: TimeInterval, deep: TimeInterval, rem: TimeInterval, light: TimeInterval, awake: TimeInterval)] = [:]
        
        // Initialize all days in range
        var currentDate = calendar.startOfDay(for: startDate)
        while currentDate < endDate {
            dailyDataDict[currentDate] = (0, 0, 0, 0, 0)
            currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        }
        
        // Process samples
        for sample in samples {
            let sampleDate = calendar.startOfDay(for: sample.startDate)
            let duration = sample.endDate.timeIntervalSince(sample.startDate)
            
            var existing = dailyDataDict[sampleDate] ?? (0, 0, 0, 0, 0)
            
            switch sample.value {
            case HKCategoryValueSleepAnalysis.inBed.rawValue:
                // Time in bed - not counted as actual sleep
                break
            case HKCategoryValueSleepAnalysis.asleepCore.rawValue:
                existing.light += duration
                existing.total += duration
            case HKCategoryValueSleepAnalysis.asleepDeep.rawValue:
                existing.deep += duration
                existing.total += duration
            case HKCategoryValueSleepAnalysis.asleepREM.rawValue:
                existing.rem += duration
                existing.total += duration
            case HKCategoryValueSleepAnalysis.awake.rawValue:
                // Track actual awake time from HealthKit
                existing.awake += duration
            default:
                // Legacy or unknown - count as light sleep
                existing.light += duration
                existing.total += duration
            }
            
            dailyDataDict[sampleDate] = existing
        }
        
        // Convert to array and sort
        return dailyDataDict.map { date, data in
            DailySleepData(
                date: date,
                totalSleepHours: data.total / 3600,
                deepSleepHours: data.deep / 3600,
                remSleepHours: data.rem / 3600,
                lightSleepHours: data.light / 3600,
                awakeHours: data.awake / 3600
            )
        }.sorted { $0.date < $1.date }
    }

    private func processSleepSamples(_ samples: [HKCategorySample]) -> SleepData? {
        var totalSleep: TimeInterval = 0
        var deepSleep: TimeInterval = 0
        var remSleep: TimeInterval = 0
        var lightSleep: TimeInterval = 0

        for sample in samples {
            let duration = sample.endDate.timeIntervalSince(sample.startDate)
            totalSleep += duration

            switch sample.value {
            case HKCategoryValueSleepAnalysis.inBed.rawValue:
                // Time in bed (not counted as actual sleep)
                break
            case HKCategoryValueSleepAnalysis.asleepCore.rawValue:
                // Light sleep
                lightSleep += duration
            case HKCategoryValueSleepAnalysis.asleepDeep.rawValue:
                // Deep sleep
                deepSleep += duration
            case HKCategoryValueSleepAnalysis.asleepREM.rawValue:
                // REM sleep
                remSleep += duration
            case HKCategoryValueSleepAnalysis.awake.rawValue:
                // Awake time (not counted as sleep)
                break
            default:
                // Unknown sleep type - count as light sleep
                lightSleep += duration
            }
        }

        // If we don't have detailed sleep stages, estimate based on total sleep
        if deepSleep == 0 && remSleep == 0 && lightSleep == 0 && totalSleep > 0 {
            // Estimate sleep stages: 20% deep, 20% REM, 60% light
            deepSleep = totalSleep * 0.2
            remSleep = totalSleep * 0.2
            lightSleep = totalSleep * 0.6
        }

        return SleepData(
            totalSleep: totalSleep,
            deepSleep: deepSleep,
            remSleep: remSleep,
            lightSleep: lightSleep
        )
    }

    // MARK: - Additional Health Data Fetching
    
    /// Fetches body temperature data for a date range
    func fetchBodyTemperature(startDate: Date, endDate: Date, completion: @escaping ([TemperatureSample]) -> Void) {
        guard isHealthKitAvailable else {
            completion([])
            return
        }
        
        guard let tempType = HKObjectType.quantityType(forIdentifier: .bodyTemperature) else {
            completion([])
            return
        }
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        
        let query = HKSampleQuery(
            sampleType: tempType,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
        ) { _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error fetching body temperature: \(error)")
                    completion([])
                    return
                }
                
                guard let quantitySamples = samples as? [HKQuantitySample] else {
                    completion([])
                    return
                }
                
                let temperatureSamples = quantitySamples.map { sample in
                    TemperatureSample(
                        date: sample.startDate,
                        temperature: sample.quantity.doubleValue(for: HKUnit.degreeFahrenheit())
                    )
                }
                completion(temperatureSamples)
            }
        }
        
        healthStore.execute(query)
    }
    
    /// Fetches heart rate data for a date range
    func fetchHeartRate(startDate: Date, endDate: Date, completion: @escaping ([HeartRateSample]) -> Void) {
        guard isHealthKitAvailable else {
            completion([])
            return
        }
        
        guard let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate) else {
            completion([])
            return
        }
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        
        let query = HKSampleQuery(
            sampleType: heartRateType,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
        ) { _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error fetching heart rate: \(error)")
                    completion([])
                    return
                }
                
                guard let quantitySamples = samples as? [HKQuantitySample] else {
                    completion([])
                    return
                }
                
                let heartRateSamples = quantitySamples.map { sample in
                    HeartRateSample(
                        date: sample.startDate,
                        bpm: sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                    )
                }
                completion(heartRateSamples)
            }
        }
        
        healthStore.execute(query)
    }
    
    /// Fetches respiratory rate data for a date range
    func fetchRespiratoryRate(startDate: Date, endDate: Date, completion: @escaping ([RespiratoryRateSample]) -> Void) {
        guard isHealthKitAvailable else {
            completion([])
            return
        }
        
        guard let respRateType = HKObjectType.quantityType(forIdentifier: .respiratoryRate) else {
            completion([])
            return
        }
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        
        let query = HKSampleQuery(
            sampleType: respRateType,
            predicate: predicate,
            limit: HKObjectQueryNoLimit,
            sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
        ) { _, samples, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error fetching respiratory rate: \(error)")
                    completion([])
                    return
                }
                
                guard let quantitySamples = samples as? [HKQuantitySample] else {
                    completion([])
                    return
                }
                
                let respRateSamples = quantitySamples.map { sample in
                    RespiratoryRateSample(
                        date: sample.startDate,
                        breathsPerMinute: sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                    )
                }
                completion(respRateSamples)
            }
        }
        
        healthStore.execute(query)
    }

    // MARK: - Health Data Writing

    func writeTripToHealth(_ trip: Trip) {
        guard isHealthKitAvailable else {
            print("❌ HealthKit not available, cannot write trip")
            return
        }

        let startDate = trip.startTime
        let endDate = trip.endTime

        let workout = HKWorkout(
            activityType: .other,
            start: startDate,
            end: endDate,
            duration: trip.duration,
            totalEnergyBurned: nil,
            totalDistance: HKQuantity(unit: HKUnit.meter(), doubleValue: trip.distance),
            metadata: [
                "trip_id": trip.id.uuidString,
                "origin": trip.origin.name ?? "Unknown",
                "destination": trip.destination.name ?? "Unknown",
                "transportation_mode": trip.transportationMode,
                "call_made": trip.callMade,
            ]
        )

        healthStore.save(workout) { success, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ Error saving trip to Health: \(error)")
                } else {
                    print("✅ Trip saved to Health successfully")
                }
            }
        }
    }
    
    // MARK: - Dashboard Data Fetching
    
    /// Fetches combined dashboard data for a time range
    func fetchDashboardData(for timeRange: DashboardTimeRange, tripData: [TripLogData] = [], completion: @escaping ([DashboardDayData]) -> Void) {
        let calendar = Calendar.current
        let endDate = Date()
        let startDate: Date
        
        switch timeRange {
        case .day:
            startDate = calendar.startOfDay(for: endDate)
        case .week:
            startDate = calendar.date(byAdding: .day, value: -7, to: endDate)!
        case .month:
            startDate = calendar.date(byAdding: .day, value: -30, to: endDate)!
        case .year:
            startDate = calendar.date(byAdding: .year, value: -1, to: endDate)!
        case .lifetime:
            // Fetch all available data (up to 3 years)
            startDate = calendar.date(byAdding: .year, value: -3, to: endDate)!
        }
        
        fetchSleepData(startDate: startDate, endDate: endDate) { sleepData in
            // Process sleep data into dashboard data using real HealthKit awake time
            var dashboardData: [DashboardDayData] = []
            
            for sleepDay in sleepData {
                // Find trips for this day
                let dayTrips = tripData.filter { tripLog in
                    calendar.isDate(tripLog.trip.startTime, inSameDayAs: sleepDay.date)
                }
                
                let tripDuration = dayTrips.reduce(0.0) { $0 + $1.trip.duration } / 3600.0
                
                dashboardData.append(DashboardDayData(
                    date: sleepDay.date,
                    sleepHours: sleepDay.totalSleepHours,
                    awakeHours: sleepDay.awakeHours,  // Use real HealthKit awake time
                    sleepQualityScore: sleepDay.sleepQualityScore,
                    tripCount: dayTrips.count,
                    tripDurationHours: tripDuration
                ))
            }
            
            completion(dashboardData.sorted { $0.date < $1.date })
        }
    }
    
    /// Calculates lifetime statistics from dashboard data
    func calculateLifetimeStatistics(from data: [DashboardDayData]) -> LifetimeStatistics {
        guard !data.isEmpty else { return .empty }
        
        let validDays = data.filter { $0.sleepHours > 0 }
        guard !validDays.isEmpty else { return .empty }
        
        // Calculate totals and averages
        let totalSleep = validDays.reduce(0.0) { $0 + $1.sleepHours }
        let averageSleep = totalSleep / Double(validDays.count)
        
        let totalAwake = validDays.reduce(0.0) { $0 + $1.awakeHours }
        let averageAwake = totalAwake / Double(validDays.count)
        
        // Find best and worst nights
        let sortedBySleep = validDays.sorted { $0.sleepHours > $1.sleepHours }
        let bestNight = sortedBySleep.first
        let worstNight = sortedBySleep.last
        
        // Calculate average quality score
        let totalQuality = validDays.reduce(0) { $0 + $1.sleepQualityScore }
        let averageQuality = totalQuality / validDays.count
        
        // Calculate consistency (standard deviation based)
        let sleepHours = validDays.map { $0.sleepHours }
        let variance = sleepHours.map { pow($0 - averageSleep, 2) }.reduce(0, +) / Double(sleepHours.count)
        let stdDev = sqrt(variance)
        
        // Convert std dev to a 0-1 consistency score (lower std dev = higher consistency)
        // A std dev of 0 = 1.0 consistency, std dev of 3+ = 0.0 consistency
        let consistencyScore = max(0.0, min(1.0, 1.0 - (stdDev / 3.0)))
        
        // Calculate streaks (consecutive days with 7+ hours of sleep)
        let (currentStreak, longestStreak) = calculateSleepStreaks(from: validDays)
        
        return LifetimeStatistics(
            totalSleepHours: totalSleep,
            averageSleepHours: averageSleep,
            totalAwakeHours: totalAwake,
            averageAwakeHours: averageAwake,
            totalDaysTracked: validDays.count,
            bestNightHours: bestNight?.sleepHours ?? 0,
            bestNightDate: bestNight?.date,
            worstNightHours: worstNight?.sleepHours ?? 0,
            worstNightDate: worstNight?.date,
            averageQualityScore: averageQuality,
            sleepConsistencyScore: consistencyScore,
            currentStreak: currentStreak,
            longestStreak: longestStreak
        )
    }
    
    /// Calculates sleep streaks (consecutive days with 7+ hours of sleep)
    private func calculateSleepStreaks(from data: [DashboardDayData]) -> (current: Int, longest: Int) {
        let sortedData = data.sorted { $0.date > $1.date } // Most recent first
        var currentStreak = 0
        var longestStreak = 0
        var tempStreak = 0
        var countingCurrent = true
        
        for day in sortedData {
            if day.sleepHours >= 7.0 {
                tempStreak += 1
                if countingCurrent {
                    currentStreak += 1
                }
            } else {
                countingCurrent = false
                longestStreak = max(longestStreak, tempStreak)
                tempStreak = 0
            }
        }
        
        longestStreak = max(longestStreak, tempStreak)
        
        return (currentStreak, longestStreak)
    }
    
    /// Creates graph data points from dashboard data
    func createGraphDataPoints(from data: [DashboardDayData], for timeRange: DashboardTimeRange) -> [GraphDataPoint] {
        let formatter = DateFormatter()
        
        switch timeRange {
        case .day:
            formatter.dateFormat = "HH:mm"
        case .week:
            formatter.dateFormat = "EEE"
        case .month:
            formatter.dateFormat = "d"
        case .year:
            formatter.dateFormat = "MMM"
        case .lifetime:
            formatter.dateFormat = "MMM yy"
        }
        
        return data.map { day in
            GraphDataPoint(
                date: day.date,
                sleepValue: day.sleepHours,
                awakeValue: day.awakeHours,
                label: formatter.string(from: day.date)
            )
        }
    }
    
    // MARK: - Background Delivery & Observer Queries
    
    /// Enable background delivery for all health data types
    func enableBackgroundDelivery() {
        guard isHealthKitAvailable, isAuthorized else {
            print("⚠️ Cannot enable background delivery: HealthKit not available or not authorized")
            return
        }
        
        let typesToObserve: [HKObjectType] = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
            HKObjectType.quantityType(forIdentifier: .bodyTemperature)!,
            HKObjectType.quantityType(forIdentifier: .heartRate)!,
            HKObjectType.quantityType(forIdentifier: .restingHeartRate)!,
            HKObjectType.quantityType(forIdentifier: .respiratoryRate)!
        ]
        
        for type in typesToObserve {
            healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { success, error in
                if let error = error {
                    print("❌ Error enabling background delivery for \(type): \(error)")
                } else if success {
                    print("✅ Background delivery enabled for \(type)")
                }
            }
        }
        
        // Set up observer queries
        setupSleepObserver()
        setupHeartRateObserver()
        setupTemperatureObserver()
    }
    
    /// Disable background delivery (call when user revokes permission or app is being deallocated)
    func disableBackgroundDelivery() {
        guard isHealthKitAvailable else { return }
        
        let typesToObserve: [HKObjectType] = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
            HKObjectType.quantityType(forIdentifier: .bodyTemperature)!,
            HKObjectType.quantityType(forIdentifier: .heartRate)!,
            HKObjectType.quantityType(forIdentifier: .restingHeartRate)!,
            HKObjectType.quantityType(forIdentifier: .respiratoryRate)!
        ]
        
        for type in typesToObserve {
            healthStore.disableBackgroundDelivery(for: type) { success, error in
                if let error = error {
                    print("❌ Error disabling background delivery for \(type): \(error)")
                } else if success {
                    print("✅ Background delivery disabled for \(type)")
                }
            }
        }
        
        // Stop observer queries
        if let sleepQuery = sleepObserverQuery {
            healthStore.stop(sleepQuery)
        }
        if let heartQuery = heartRateObserverQuery {
            healthStore.stop(heartQuery)
        }
        if let tempQuery = temperatureObserverQuery {
            healthStore.stop(tempQuery)
        }
    }
    
    private func setupSleepObserver() {
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        
        sleepObserverQuery = HKObserverQuery(sampleType: sleepType, predicate: nil) { [weak self] query, completionHandler, error in
            if let error = error {
                print("❌ Sleep observer error: \(error)")
                completionHandler()
                return
            }
            
            DispatchQueue.main.async {
                print("🔔 New sleep data available")
                self?.hasNewSleepData = true
            }
            
            completionHandler()
        }
        
        if let query = sleepObserverQuery {
            healthStore.execute(query)
        }
    }
    
    private func setupHeartRateObserver() {
        guard let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate) else { return }
        
        heartRateObserverQuery = HKObserverQuery(sampleType: heartRateType, predicate: nil) { [weak self] query, completionHandler, error in
            if let error = error {
                print("❌ Heart rate observer error: \(error)")
                completionHandler()
                return
            }
            
            DispatchQueue.main.async {
                print("🔔 New heart rate data available")
                self?.hasNewHeartRateData = true
            }
            
            completionHandler()
        }
        
        if let query = heartRateObserverQuery {
            healthStore.execute(query)
        }
    }
    
    private func setupTemperatureObserver() {
        guard let tempType = HKObjectType.quantityType(forIdentifier: .bodyTemperature) else { return }
        
        temperatureObserverQuery = HKObserverQuery(sampleType: tempType, predicate: nil) { [weak self] query, completionHandler, error in
            if let error = error {
                print("❌ Temperature observer error: \(error)")
                completionHandler()
                return
            }
            
            DispatchQueue.main.async {
                print("🔔 New temperature data available")
                self?.hasNewTemperatureData = true
            }
            
            completionHandler()
        }
        
        if let query = temperatureObserverQuery {
            healthStore.execute(query)
        }
    }
}

// MARK: - Daily Sleep Data Model

struct DailySleepData: Identifiable {
    let id = UUID()
    let date: Date
    let totalSleepHours: Double
    let deepSleepHours: Double
    let remSleepHours: Double
    let lightSleepHours: Double
    let awakeHours: Double  // Actual awake time from HealthKit
    
    var formattedTotalSleep: String {
        let hours = Int(totalSleepHours)
        let minutes = Int((totalSleepHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var sleepQualityScore: Int {
        // Calculate quality based on sleep duration and stage distribution
        guard totalSleepHours > 0 else { return 0 }
        
        // Base score from total sleep (ideal is 7-9 hours)
        var score: Double = 0
        if totalSleepHours >= 7 && totalSleepHours <= 9 {
            score = 100
        } else if totalSleepHours >= 6 && totalSleepHours < 7 {
            score = 70
        } else if totalSleepHours > 9 && totalSleepHours <= 10 {
            score = 80
        } else if totalSleepHours >= 5 && totalSleepHours < 6 {
            score = 50
        } else {
            score = 30
        }
        
        // Adjust for sleep stage distribution if available
        let deepPercentage = deepSleepHours / totalSleepHours
        let remPercentage = remSleepHours / totalSleepHours
        
        // Ideal: ~20% deep, ~20-25% REM
        if deepPercentage >= 0.15 && deepPercentage <= 0.25 {
            score += 10
        }
        if remPercentage >= 0.18 && remPercentage <= 0.28 {
            score += 10
        }
        
        return min(100, max(0, Int(score)))
    }
    
    var sleepQualityDescription: String {
        switch sleepQualityScore {
        case 80...100: return "Excellent"
        case 60..<80: return "Good"
        case 40..<60: return "Fair"
        case 20..<40: return "Poor"
        default: return "Very Poor"
        }
    }
}
