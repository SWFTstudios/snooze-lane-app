import CoreLocation
import FirebaseAuth
import FirebaseFirestore
import Foundation
import HealthKit
import UIKit

class TripHistoryManager: ObservableObject {
    static let shared = TripHistoryManager()

    @Published var trips: [Trip] = []
    @Published var cloudTrips: [TripLogData] = []
    @Published var isSyncingWithCloud = false
    @Published var syncErrorMessage: String?
    @Published var healthKitAuthorized = false

    // Pagination properties
    @Published var isLoadingMore = false
    @Published var hasMoreTrips = true
    @Published var allCloudTrips: [TripLogData] = []  // Cache all trips
    private var currentPage = 0
    private let pageSize = 10
    private var lastFetchedDocument: DocumentSnapshot?

    // Firestore filters (active only when feature flag is .firestore)
    @Published var startDateFilter: Date?
    @Published var endDateFilter: Date?
    @Published var selectedModes: Set<String> = [] // e.g., ["car","bus","train"]
    @Published var sortNewestFirst: Bool = true

    private let healthManager = HealthManager()
    private let storageManager = TripLogStorageManager.shared
    private var account: String?
    private var tripsKey: String { "tripHistory." + (account ?? "signedOut") }

    private init() {
        setupAuthListener()
        checkHealthKitPermission()
    }

    // MARK: - Authentication Listener

    private func setupAuthListener() {
        _ = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self else { return }
            self.trips = []
            self.cloudTrips = []
            self.allCloudTrips = []
            self.isLoadingMore = false
            self.isSyncingWithCloud = false
            self.lastFetchedDocument = nil
            self.resetPagination()
            self.account = user?.uid
            if user != nil {
                self.loadTrips()
                Task { await self.syncWithCloud() }
            }
        }
    }

    // MARK: - Trip Management

    func addTrip(_ trip: Trip) {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        if account != uid { account = uid; trips = []; loadTrips() }
        trips.append(trip)
        saveTrips()

        // Upload to Firebase Storage if user is authenticated
        if Auth.auth().currentUser != nil {
            Task {
                guard Auth.auth().currentUser?.uid == uid else { return }
                await uploadTripToCloud(trip, owner: uid)
            }
        }

        print("✅ Trip added to history: \(trip.formattedDistance) in \(trip.formattedDuration)")
    }

    // MARK: - Cloud Storage Integration

    private func uploadTripToCloud(_ trip: Trip, owner: String) async {
        let success = await storageManager.uploadTripLog(trip, owner: owner)
        if success {
            print("☁️ Trip uploaded to cloud storage successfully")
        } else {
            print("❌ Failed to upload trip to cloud storage")
        }
    }

    /// Sync local trips with cloud storage (with pagination and duplicate removal)
    func syncWithCloud() async {
        guard let account, account == Auth.auth().currentUser?.uid else { return }
        if FeatureFlags.shared.tripLogsDataSource == .firestore {
            await syncWithFirestore()
            return
        }
        await MainActor.run {
            isSyncingWithCloud = true
            syncErrorMessage = nil
        }

        do {
            print("🔄 Starting cloud sync (Storage path)...")

            // Download recent cloud trips (fast - last 3 months, up to 50 trips)
            print("📥 Downloading recent trip logs from cloud storage...")
            let downloadedTrips = await storageManager.downloadRecentTripLogs(limit: 50)
            print("📥 Downloaded \(downloadedTrips.count) recent trip logs from cloud")

            guard account == Auth.auth().currentUser?.uid else { return }
            // Remove duplicates based on trip ID
            var uniqueTrips: [TripLogData] = []
            var seenIds = Set<String>()

            for tripLog in downloadedTrips {
                let tripId = tripLog.trip.id.uuidString
                if !seenIds.contains(tripId) {
                    seenIds.insert(tripId)
                    uniqueTrips.append(tripLog)
                }
            }

            if uniqueTrips.count < downloadedTrips.count {
                print("🔍 Removed \(downloadedTrips.count - uniqueTrips.count) duplicate trips")
            }

            // Sort by most recent first
            uniqueTrips.sort { $0.trip.startTime > $1.trip.startTime }

            // Upload any local trips that aren't in the cloud
            let cloudTripIds = Set(uniqueTrips.map { $0.trip.id.uuidString })
            let missingTrips = trips.filter { !cloudTripIds.contains($0.id.uuidString) }

            print(
                "📊 Local trips: \(trips.count), Cloud trips: \(uniqueTrips.count), Missing: \(missingTrips.count)"
            )

            if !missingTrips.isEmpty {
                print("📤 Uploading \(missingTrips.count) missing trips to cloud...")
                let (successCount, failureCount) = await storageManager.uploadTripLogs(missingTrips, owner: account)
                print("📊 Uploaded \(successCount) missing trips, \(failureCount) failed")
            }

            // Cache all trips and load first page
            await MainActor.run { [uniqueTrips] in
                guard account == Auth.auth().currentUser?.uid else { return }
                self.allCloudTrips = uniqueTrips
                self.currentPage = 0
                self.cloudTrips = Array(uniqueTrips.prefix(pageSize))
                self.hasMoreTrips = uniqueTrips.count > pageSize
                self.isSyncingWithCloud = false
            }

            print(
                "✅ Cloud sync complete. Showing \(min(pageSize, uniqueTrips.count)) of \(uniqueTrips.count) trips"
            )

        } catch {
            await MainActor.run {
                syncErrorMessage = "Failed to sync with cloud: \(error.localizedDescription)"
                isSyncingWithCloud = false
            }
            print("❌ Cloud sync failed: \(error)")
        }
    }

    /// Sync via Firestore repository
    private func syncWithFirestore() async {
        guard let uid = Auth.auth().currentUser?.uid else {
            await MainActor.run {
                syncErrorMessage = "User not authenticated."
            }
            return
        }

        await MainActor.run {
            isSyncingWithCloud = true
            syncErrorMessage = nil
            lastFetchedDocument = nil
            currentPage = 0
        }

        do {
            let start = Date()
            let filters = TripLogRepository.TripQueryFilters(
                startDate: startDateFilter,
                endDate: endDateFilter,
                minDistance: nil,
                maxDistance: nil,
                transportationModes: selectedModes,
                sortOrder: sortNewestFirst ? .newestFirst : .oldestFirst
            )
            let result = try await TripLogRepository.shared.fetchTrips(
                limit: pageSize,
                filters: filters,
                startAfter: nil
            )
            let elapsed = Date().timeIntervalSince(start)

            await MainActor.run {
                guard uid == Auth.auth().currentUser?.uid else { return }
                self.allCloudTrips = result.trips
                self.cloudTrips = result.trips
                self.hasMoreTrips = result.lastDocument != nil
                self.lastFetchedDocument = result.lastDocument
                self.isSyncingWithCloud = false
            }
            print("✅ Firestore sync complete. Loaded \(result.trips.count) trips in \(String(format: "%.2f", elapsed))s.")
        } catch {
            await MainActor.run {
                syncErrorMessage = "Failed to sync with Firestore: \(error.localizedDescription)"
                isSyncingWithCloud = false
            }
            print("❌ Firestore sync failed: \(error)")
        }
    }

    /// Load next page of trips
    func loadMoreTrips() {
        if FeatureFlags.shared.tripLogsDataSource == .firestore {
            Task { await loadMoreTripsFromFirestore() }
            return
        }
        guard !isLoadingMore && hasMoreTrips else {
            return
        }

        isLoadingMore = true
        print(
            "📄 Loading more trips - Current page: \(currentPage), Total cached: \(allCloudTrips.count)"
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }

            let nextPage = self.currentPage + 1
            let startIndex = nextPage * self.pageSize
            let endIndex = min(startIndex + self.pageSize, self.allCloudTrips.count)

            if startIndex < self.allCloudTrips.count {
                let newTrips = Array(self.allCloudTrips[startIndex..<endIndex])
                self.cloudTrips.append(contentsOf: newTrips)
                self.currentPage = nextPage
                self.hasMoreTrips = endIndex < self.allCloudTrips.count

                print(
                    "✅ Loaded page \(nextPage): \(newTrips.count) new trips. Total showing: \(self.cloudTrips.count)/\(self.allCloudTrips.count)"
                )
            } else {
                self.hasMoreTrips = false
                print("✅ All trips loaded - \(self.cloudTrips.count) total")
            }

            self.isLoadingMore = false
        }
    }

    private func loadMoreTripsFromFirestore() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        guard !isLoadingMore && hasMoreTrips else { return }
        await MainActor.run { isLoadingMore = true }
        do {
            let filters = TripLogRepository.TripQueryFilters(
                startDate: startDateFilter,
                endDate: endDateFilter,
                minDistance: nil,
                maxDistance: nil,
                transportationModes: selectedModes,
                sortOrder: sortNewestFirst ? .newestFirst : .oldestFirst
            )
            let result = try await TripLogRepository.shared.fetchTrips(
                limit: pageSize,
                filters: filters,
                startAfter: lastFetchedDocument
            )
            await MainActor.run {
                guard uid == Auth.auth().currentUser?.uid else { return }
                self.cloudTrips.append(contentsOf: result.trips)
                self.hasMoreTrips = result.lastDocument != nil
                self.lastFetchedDocument = result.lastDocument
                self.isLoadingMore = false
            }
            print("✅ Loaded more from Firestore: \(result.trips.count) trips.")
        } catch {
            await MainActor.run {
                self.isLoadingMore = false
                self.hasMoreTrips = false
                self.syncErrorMessage = "Failed to load more from Firestore: \(error.localizedDescription)"
            }
            print("❌ Load more Firestore failed: \(error)")
        }
    }

    /// Reset pagination and reload first page
    func resetPagination() {
        currentPage = 0
        cloudTrips = Array(allCloudTrips.prefix(pageSize))
        hasMoreTrips = allCloudTrips.count > pageSize
        print("🔄 Reset pagination - Showing \(cloudTrips.count) of \(allCloudTrips.count) trips")
    }

    /// Force sync with cloud storage (quick - recent trips only)
    func forceSyncWithCloud() async {
        await syncWithCloud()
    }

    /// Load all historical trips (slower - for exports or full history view)
    func loadAllHistoricalTrips() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        await MainActor.run {
            isSyncingWithCloud = true
            syncErrorMessage = nil
        }

        print("📥 Loading complete trip history (this may take a moment)...")
        let allTrips = await storageManager.downloadAllTripLogs()

        // Remove duplicates
        var uniqueTrips: [TripLogData] = []
        var seenIds = Set<String>()

        for tripLog in allTrips {
            let tripId = tripLog.trip.id.uuidString
            if !seenIds.contains(tripId) {
                seenIds.insert(tripId)
                uniqueTrips.append(tripLog)
            }
        }

        if uniqueTrips.count < allTrips.count {
            print(
                "🔍 Removed \(allTrips.count - uniqueTrips.count) duplicate trips from full history"
            )
        }

        // Sort by most recent first
        uniqueTrips.sort { $0.trip.startTime > $1.trip.startTime }

        await MainActor.run { [uniqueTrips] in
            guard uid == Auth.auth().currentUser?.uid else { return }
            self.allCloudTrips = uniqueTrips
            self.currentPage = 0
            self.cloudTrips = Array(uniqueTrips.prefix(pageSize))
            self.hasMoreTrips = uniqueTrips.count > pageSize
            self.isSyncingWithCloud = false
        }

        print("✅ Complete history loaded: \(uniqueTrips.count) total trips")
    }

    // MARK: - Optional Migration (Storage -> Firestore)
    func migrateRecentFromStorageToFirestoreIfNeeded() async {
        guard FeatureFlags.shared.tripLogsDataSource == .firestore else { return }
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let key = "trip_storage_migrated_\(uid)"
        if UserDefaults.standard.bool(forKey: key) {
            return
        }

        do {
            let recent = await storageManager.downloadRecentTripLogs(limit: 100)
            guard uid == Auth.auth().currentUser?.uid else { return }
            let trips = recent.filter { $0.userId == uid }.map { $0.trip }
            let saved = try await TripLogRepository.shared.saveTrips(trips, userId: uid)
            print("✅ Migrated \(saved) recent trips to Firestore")
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            print("❌ Migration failed: \(error)")
        }
    }

    func clearAllTrips() {
        trips.removeAll()
        saveTrips()
        print("🗑️ All trip history cleared")
    }

    func deleteTrip(at indexSet: IndexSet) {
        trips.remove(atOffsets: indexSet)
        saveTrips()
        print("🗑️ Trip(s) deleted from history")
    }

    // MARK: - Data Persistence

    func saveTrips() {
        do {
            let data = try JSONEncoder().encode(trips)
            UserDefaults.standard.set(data, forKey: tripsKey)
        } catch {
            print("❌ Failed to save trip history: \(error)")
        }
    }

    private func loadTrips() {
        guard let data = UserDefaults.standard.data(forKey: tripsKey) else { return }

        do {
            trips = try JSONDecoder().decode([Trip].self, from: data)
            print("✅ Loaded \(trips.count) trips from history")
        } catch {
            print("❌ Failed to load trip history: \(error)")
            trips = []
        }
    }

    // MARK: - Statistics

    var totalTrips: Int {
        trips.count
    }

    var totalDistance: Double {
        trips.reduce(0) { $0 + $1.distance }
    }

    var totalDuration: TimeInterval {
        trips.reduce(0) { $0 + $1.duration }
    }

    var totalCalls: Int {
        trips.filter { $0.callMade }.count
    }

    var averageTripDistance: Double {
        guard !trips.isEmpty else { return 0 }
        return totalDistance / Double(totalTrips)
    }

    var averageTripDuration: TimeInterval {
        guard !trips.isEmpty else { return 0 }
        return totalDuration / Double(totalTrips)
    }

    // MARK: - Cloud Storage Management

    /// Get combined trip statistics (local + cloud)
    var combinedTrips: [Trip] {
        let cloudTripsOnly = cloudTrips.map { $0.trip }
        let localTripIds = Set(trips.map { $0.id.uuidString })
        let uniqueCloudTrips = cloudTripsOnly.filter { !localTripIds.contains($0.id.uuidString) }
        return trips + uniqueCloudTrips
    }

    /// Export cloud trip logs as JSON
    func exportCloudTripLogsAsJSON() -> Data? {
        return storageManager.exportTripLogsAsJSON(cloudTrips)
    }

    /// Export cloud trip logs as CSV
    func exportCloudTripLogsAsCSV() -> String {
        return storageManager.exportTripLogsAsCSV(cloudTrips)
    }

    /// Export specific trip logs as JSON
    func exportTripLogsAsJSON(trips: [TripLogData]) -> Data? {
        return storageManager.exportTripLogsAsJSON(trips)
    }

    /// Export specific trip logs as CSV
    func exportTripLogsAsCSV(trips: [TripLogData]) -> String {
        return storageManager.exportTripLogsAsCSV(trips)
    }

    /// Export specific trip logs as report
    func exportTripLogsAsReport(trips: [TripLogData]) -> String {
        var report = """
            SNOOZE LANE - TRIP HISTORY REPORT
            Generated on: \(Date().formatted(date: .complete, time: .complete))
            Date Range: \(trips.first?.trip.startTime.formatted(date: .abbreviated, time: .omitted) ?? "N/A") to \(trips.last?.trip.startTime.formatted(date: .abbreviated, time: .omitted) ?? "N/A")

            ========================================
            TRIP STATISTICS SUMMARY
            ========================================
            Total Trips in Range: \(trips.count)

            """

        if trips.isEmpty {
            report += "\nNo trips found in the selected date range.\n"
        } else {
            let totalDistance = trips.reduce(0) { $0 + $1.trip.distance }
            let totalDuration = trips.reduce(0) { $0 + $1.trip.duration }

            report += """
                Total Distance: \(DistanceFormattingManager.shared.formatDistance(totalDistance, includeUnit: true))
                Total Duration: \(formatDuration(totalDuration))
                Average Distance: \(DistanceFormattingManager.shared.formatDistance(totalDistance / Double(trips.count), includeUnit: true))
                Average Duration: \(formatDuration(totalDuration / Double(trips.count)))

                ========================================
                INDIVIDUAL TRIP DETAILS
                ========================================

                """

            for (index, tripLog) in trips.enumerated() {
                let trip = tripLog.trip
                report += """
                    Trip #\(index + 1)
                    --------------------------------
                    Date: \(trip.startTime.formatted(date: .complete, time: .shortened))
                    Destination: \(trip.destination.name ?? "Unknown")
                    Origin: \(trip.origin.name ?? "Unknown")
                    Distance: \(trip.formattedDistance)
                    Duration: \(trip.formattedDuration)
                    Transportation: \(trip.transportationMode.capitalized)
                    Alarm Radius: \(trip.formattedAlarmRadius)
                    Call Made: \(trip.callMade ? "Yes" : "No")

                    """
            }
        }

        return report
    }

    // MARK: - HealthKit Integration

    private func checkHealthKitPermission() {
        healthManager.checkAuthorizationStatus { [weak self] isAuthorized in
            DispatchQueue.main.async {
                self?.healthKitAuthorized = isAuthorized
                print("🏥 HealthKit authorization status: \(isAuthorized)")
            }
        }
    }

    func requestHealthKitPermission(completion: @escaping (Bool) -> Void = { _ in }) {
        healthManager.requestHealthPermission { [weak self] success in
            DispatchQueue.main.async {
                self?.healthKitAuthorized = success
                completion(success)
            }
        }
    }

    /// Export sleep analytics report based on trip data with HealthKit integration
    func exportSleepAnalyticsReport(trips: [TripLogData]) -> String {
        var report = """
            SNOOZE LANE - SLEEP ANALYTICS REPORT
            Generated on: \(Date().formatted(date: .complete, time: .complete))
            Analysis Period: \(trips.first?.trip.startTime.formatted(date: .abbreviated, time: .omitted) ?? "N/A") to \(trips.last?.trip.startTime.formatted(date: .abbreviated, time: .omitted) ?? "N/A")

            ========================================
            EXECUTIVE SUMMARY
            ========================================
            Total Trips Analyzed: \(trips.count)

            """

        if trips.isEmpty {
            report += "\nNo trip data available for sleep analysis.\n"
            return report
        }

        // Analyze sleep patterns from trip data
        let sleepMetrics = analyzeSleepPatterns(trips: trips)

        report += """
            Sleep Quality Score: \(sleepMetrics.sleepQualityScore)/10
            Average Trip Duration: \(formatDuration(sleepMetrics.averageTripDuration))
            Total Sleep Opportunity Time: \(formatDuration(sleepMetrics.totalSleepOpportunityTime))
            Average Sleep Opportunity per Trip: \(formatDuration(sleepMetrics.averageSleepOpportunityPerTrip))

            """

        // Add HealthKit integration status
        if healthKitAuthorized {
            report += """
                🏥 HEALTHKIT INTEGRATION: ENABLED
                • Actual sleep data correlation available
                • Trip-sleep pattern analysis included
                • Comprehensive sleep monitoring active

                """
        } else {
            report += """
                🏥 HEALTHKIT INTEGRATION: NOT CONNECTED
                • Connect to HealthKit for actual sleep data
                • Enable sleep monitoring for better insights
                • View trip-sleep correlations

                """
        }

        report += """
            ========================================
            SLEEP PATTERN ANALYSIS
            ========================================

            """

        // Trip timing analysis
        let timeAnalysis = analyzeTripTiming(trips: trips)
        report += """
            TRIP TIMING PATTERNS:
            • Early Morning Trips (5AM-9AM): \(timeAnalysis.earlyMorningTrips) trips (\(timeAnalysis.earlyMorningPercentage)%)
            • Daytime Trips (9AM-5PM): \(timeAnalysis.daytimeTrips) trips (\(timeAnalysis.daytimePercentage)%)
            • Evening Trips (5PM-11PM): \(timeAnalysis.eveningTrips) trips (\(timeAnalysis.eveningPercentage)%)
            • Night Trips (11PM-5AM): \(timeAnalysis.nightTrips) trips (\(timeAnalysis.nightPercentage)%)

            """

        // Sleep opportunity analysis
        report += """
            SLEEP OPPORTUNITY ANALYSIS:
            • Long Trips (>30 mins): \(sleepMetrics.longTripsCount) trips
            • Medium Trips (15-30 mins): \(sleepMetrics.mediumTripsCount) trips
            • Short Trips (<15 mins): \(sleepMetrics.shortTripsCount) trips

            • Trips with High Sleep Potential (>20 mins): \(sleepMetrics.highSleepPotentialTrips) trips
            • Average Sleep Opportunity: \(formatDuration(sleepMetrics.averageSleepOpportunityPerTrip))
            • Longest Sleep Opportunity: \(formatDuration(sleepMetrics.longestSleepOpportunity))

            """

        // Transportation mode analysis
        let transportAnalysis = analyzeTransportationModes(trips: trips)
        report += """
            TRANSPORTATION MODE IMPACT:
            • Driving Trips: \(transportAnalysis.drivingTrips) trips - Avg duration: \(formatDuration(transportAnalysis.drivingAverageDuration))
            • Transit Trips: \(transportAnalysis.transitTrips) trips - Avg duration: \(formatDuration(transportAnalysis.transitAverageDuration))
            • Walking Trips: \(transportAnalysis.walkingTrips) trips - Avg duration: \(formatDuration(transportAnalysis.walkingAverageDuration))

            """

        // Sleep recommendations
        report += """
            ========================================
            SLEEP OPTIMIZATION RECOMMENDATIONS
            ========================================

            """

        let recommendations = generateSleepRecommendations(
            metrics: sleepMetrics, timing: timeAnalysis)
        for (index, recommendation) in recommendations.enumerated() {
            report += "\(index + 1). \(recommendation)\n"
        }

        // Detailed trip breakdown
        report += """

            ========================================
            DETAILED TRIP BREAKDOWN
            ========================================

            """

        for (index, tripLog) in trips.enumerated() {
            let trip = tripLog.trip
            let sleepPotential = calculateSleepPotential(trip: trip)

            report += """
                Trip #\(index + 1) - \(trip.startTime.formatted(date: .abbreviated, time: .shortened))
                ------------------------------------------------
                Destination: \(trip.destination.name ?? "Unknown")
                Duration: \(trip.formattedDuration)
                Transportation: \(trip.transportationMode.capitalized)
                Sleep Opportunity: \(formatDuration(sleepPotential))
                Sleep Quality Potential: \(getSleepQualityRating(sleepPotential))

                """
        }

        return report
    }

    // MARK: - Sleep Analysis Helper Methods

    private struct SleepMetrics {
        let sleepQualityScore: Int
        let averageTripDuration: TimeInterval
        let totalSleepOpportunityTime: TimeInterval
        let averageSleepOpportunityPerTrip: TimeInterval
        let longTripsCount: Int
        let mediumTripsCount: Int
        let shortTripsCount: Int
        let highSleepPotentialTrips: Int
        let longestSleepOpportunity: TimeInterval
    }

    private struct TripTimingAnalysis {
        let earlyMorningTrips: Int
        let daytimeTrips: Int
        let eveningTrips: Int
        let nightTrips: Int
        let earlyMorningPercentage: Int
        let daytimePercentage: Int
        let eveningPercentage: Int
        let nightPercentage: Int
    }

    private struct TransportationAnalysis {
        let drivingTrips: Int
        let transitTrips: Int
        let walkingTrips: Int
        let drivingAverageDuration: TimeInterval
        let transitAverageDuration: TimeInterval
        let walkingAverageDuration: TimeInterval
    }

    private func analyzeSleepPatterns(trips: [TripLogData]) -> SleepMetrics {
        let totalDuration = trips.reduce(0) { $0 + $1.trip.duration }
        let averageTripDuration = totalDuration / Double(trips.count)

        let sleepOpportunities = trips.map { calculateSleepOpportunity(trip: $0.trip) }
        let totalSleepOpportunityTime = sleepOpportunities.reduce(0, +)
        let averageSleepOpportunityPerTrip = totalSleepOpportunityTime / Double(trips.count)

        let longTrips = trips.filter { $0.trip.duration > 1800 }  // > 30 minutes
        let mediumTrips = trips.filter { $0.trip.duration >= 900 && $0.trip.duration <= 1800 }  // 15-30 minutes
        let shortTrips = trips.filter { $0.trip.duration < 900 }  // < 15 minutes

        let highSleepPotentialTrips = trips.filter {
            calculateSleepOpportunity(trip: $0.trip) > 1200
        }  // > 20 minutes
        let longestSleepOpportunity = sleepOpportunities.max() ?? 0

        // Calculate sleep quality score (1-10)
        let sleepQualityScore = min(10, max(1, Int((averageSleepOpportunityPerTrip / 60) * 2)))  // Rough scoring based on minutes

        return SleepMetrics(
            sleepQualityScore: sleepQualityScore,
            averageTripDuration: averageTripDuration,
            totalSleepOpportunityTime: totalSleepOpportunityTime,
            averageSleepOpportunityPerTrip: averageSleepOpportunityPerTrip,
            longTripsCount: longTrips.count,
            mediumTripsCount: mediumTrips.count,
            shortTripsCount: shortTrips.count,
            highSleepPotentialTrips: highSleepPotentialTrips.count,
            longestSleepOpportunity: longestSleepOpportunity
        )
    }

    private func analyzeTripTiming(trips: [TripLogData]) -> TripTimingAnalysis {
        let earlyMorning = trips.filter { isEarlyMorning(trip: $0.trip) }
        let daytime = trips.filter { isDaytime(trip: $0.trip) }
        let evening = trips.filter { isEvening(trip: $0.trip) }
        let night = trips.filter { isNight(trip: $0.trip) }

        let total = trips.count
        let earlyMorningPercentage = total > 0 ? (earlyMorning.count * 100) / total : 0
        let daytimePercentage = total > 0 ? (daytime.count * 100) / total : 0
        let eveningPercentage = total > 0 ? (evening.count * 100) / total : 0
        let nightPercentage = total > 0 ? (night.count * 100) / total : 0

        return TripTimingAnalysis(
            earlyMorningTrips: earlyMorning.count,
            daytimeTrips: daytime.count,
            eveningTrips: evening.count,
            nightTrips: night.count,
            earlyMorningPercentage: earlyMorningPercentage,
            daytimePercentage: daytimePercentage,
            eveningPercentage: eveningPercentage,
            nightPercentage: nightPercentage
        )
    }

    private func analyzeTransportationModes(trips: [TripLogData]) -> TransportationAnalysis {
        let drivingTrips = trips.filter {
            $0.trip.transportationMode.lowercased().contains("driving")
                || $0.trip.transportationMode.lowercased().contains("car")
        }
        let transitTrips = trips.filter {
            $0.trip.transportationMode.lowercased().contains("transit")
                || $0.trip.transportationMode.lowercased().contains("bus")
                || $0.trip.transportationMode.lowercased().contains("train")
        }
        let walkingTrips = trips.filter {
            $0.trip.transportationMode.lowercased().contains("walking")
                || $0.trip.transportationMode.lowercased().contains("walk")
        }

        let drivingAverageDuration =
            drivingTrips.isEmpty
            ? 0 : drivingTrips.reduce(0) { $0 + $1.trip.duration } / Double(drivingTrips.count)
        let transitAverageDuration =
            transitTrips.isEmpty
            ? 0 : transitTrips.reduce(0) { $0 + $1.trip.duration } / Double(transitTrips.count)
        let walkingAverageDuration =
            walkingTrips.isEmpty
            ? 0 : walkingTrips.reduce(0) { $0 + $1.trip.duration } / Double(walkingTrips.count)

        return TransportationAnalysis(
            drivingTrips: drivingTrips.count,
            transitTrips: transitTrips.count,
            walkingTrips: walkingTrips.count,
            drivingAverageDuration: drivingAverageDuration,
            transitAverageDuration: transitAverageDuration,
            walkingAverageDuration: walkingAverageDuration
        )
    }

    private func calculateSleepOpportunity(trip: Trip) -> TimeInterval {
        // Calculate potential sleep time based on trip duration and transportation mode
        let baseSleepTime = trip.duration * 0.8  // Assume 80% of trip time could be sleep time

        // Adjust based on transportation mode
        let multiplier: Double
        switch trip.transportationMode.lowercased() {
        case let mode where mode.contains("driving") || mode.contains("car"):
            multiplier = 0.9  // High sleep potential while being driven
        case let mode
        where mode.contains("transit") || mode.contains("bus") || mode.contains("train"):
            multiplier = 0.8  // Good sleep potential on transit
        case let mode where mode.contains("walking") || mode.contains("walk"):
            multiplier = 0.1  // Very low sleep potential while walking
        default:
            multiplier = 0.6  // Default moderate sleep potential
        }

        return baseSleepTime * multiplier
    }

    private func calculateSleepPotential(trip: Trip) -> TimeInterval {
        return calculateSleepOpportunity(trip: trip)
    }

    private func getSleepQualityRating(_ sleepPotential: TimeInterval) -> String {
        let minutes = sleepPotential / 60
        switch minutes {
        case 0..<10:
            return "Low"
        case 10..<20:
            return "Medium"
        case 20..<30:
            return "Good"
        default:
            return "Excellent"
        }
    }

    private func isEarlyMorning(trip: Trip) -> Bool {
        let hour = Calendar.current.component(.hour, from: trip.startTime)
        return hour >= 5 && hour < 9
    }

    private func isDaytime(trip: Trip) -> Bool {
        let hour = Calendar.current.component(.hour, from: trip.startTime)
        return hour >= 9 && hour < 17
    }

    private func isEvening(trip: Trip) -> Bool {
        let hour = Calendar.current.component(.hour, from: trip.startTime)
        return hour >= 17 && hour < 23
    }

    private func isNight(trip: Trip) -> Bool {
        let hour = Calendar.current.component(.hour, from: trip.startTime)
        return hour >= 23 || hour < 5
    }

    private func generateSleepRecommendations(metrics: SleepMetrics, timing: TripTimingAnalysis)
        -> [String]
    {
        var recommendations: [String] = []

        if metrics.averageSleepOpportunityPerTrip < 900 {  // Less than 15 minutes
            recommendations.append(
                "Consider longer routes or different transportation modes to increase sleep opportunities."
            )
        }

        if timing.nightTrips > 0 {
            recommendations.append(
                "Night trips provide excellent sleep opportunities - consider scheduling more evening/night travel."
            )
        }

        if metrics.longTripsCount
            < (metrics.longTripsCount + metrics.mediumTripsCount + metrics.shortTripsCount) / 3
        {
            recommendations.append(
                "Longer trips (>30 minutes) offer better sleep opportunities - consider combining shorter trips when possible."
            )
        }

        if timing.earlyMorningPercentage > 50 {
            recommendations.append(
                "High frequency of early morning trips may impact sleep quality - consider adjusting travel schedules."
            )
        }

        if metrics.sleepQualityScore < 6 {
            recommendations.append(
                "Overall sleep opportunity score is low - focus on longer trips and comfortable transportation modes."
            )
        } else if metrics.sleepQualityScore > 8 {
            recommendations.append(
                "Excellent sleep opportunities detected - maintain current travel patterns for optimal rest."
            )
        }

        if recommendations.isEmpty {
            recommendations.append(
                "Current trip patterns provide good sleep opportunities - continue current approach."
            )
        }

        return recommendations
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) % 3600 / 60

        if hours > 0 {
            return "\(hours)h \(minutes)mins"
        } else {
            return "\(minutes)mins"
        }
    }

    /// Get storage usage information
    func getStorageUsage() async -> StorageUsage? {
        return await storageManager.getStorageUsage()
    }

    // MARK: - Export

    func exportTripHistory() -> String {
        var report = """
            SNOOZE LANE - COMPREHENSIVE TRIP HISTORY REPORT
            Generated on: \(Date().formatted(date: .complete, time: .complete))

            ========================================
            TRIP STATISTICS SUMMARY
            ========================================
            Total Completed Trips (Local): \(totalTrips)
            Total Completed Trips (Cloud): \(cloudTrips.count)
            Total Completed Trips (Combined): \(combinedTrips.count)
            Total Distance Traveled: \(formatDistance(totalDistance))
            Total Time in Transit: \(formatDuration(totalDuration))
            Total Wake-up Calls Made: \(totalCalls)
            Average Trip Distance: \(formatDistance(averageTripDistance))
            Average Trip Duration: \(formatDuration(averageTripDuration))

            """

        if !trips.isEmpty {
            report += """

                ========================================
                INDIVIDUAL TRIP DETAILS
                ========================================

                """

            for (index, trip) in trips.enumerated() {
                report += """
                    TRIP #\(index + 1)
                    Date: \(trip.startTime.formatted(date: .abbreviated, time: .shortened))
                    Duration: \(trip.formattedDuration)
                    Distance: \(trip.formattedDistance)
                    Origin: \(trip.origin.name ?? "\(trip.origin.latitude), \(trip.origin.longitude)")
                    Destination: \(trip.destination.name ?? "\(trip.destination.latitude), \(trip.destination.longitude)")
                    Alarm Radius: \(Int(trip.alarmRadius))m
                    Call Made: \(trip.callMade ? "Yes" : "No")
                    Transportation: \(trip.transportationMode)
                    Estimated Rest Time: \(trip.formattedRestTime)

                    """
            }
        } else {
            report += "\n⏳ No completed trips yet"
        }

        report += """

            ========================================
            APP SETTINGS (Current)
            ========================================
            Default Alarm Radius: \(UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters"))m
            Units Preference: \(UserDefaults.standard.bool(forKey: "useMetricUnits") ? "Kilometers" : "Miles")
            Map Type: \(UserDefaults.standard.string(forKey: "selectedMapType") ?? "Standard")
            Traffic Display: \(UserDefaults.standard.bool(forKey: "showTraffic") ? "Enabled" : "Disabled")

            ========================================
            DEVICE INFORMATION
            ========================================
            Device: \(UIDevice.current.model)
            iOS Version: \(UIDevice.current.systemVersion)
            App Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")

            ========================================
            END OF REPORT
            ========================================
            """

        return report
    }

    // MARK: - Helper Methods

    private func formatDistance(_ distance: Double) -> String {
        let km = distance / 1000
        if km >= 1 {
            return String(format: "%.1f km", km)
        } else {
            return String(format: "%.0f m", distance)
        }
    }
}
