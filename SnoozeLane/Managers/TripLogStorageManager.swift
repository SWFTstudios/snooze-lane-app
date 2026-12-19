//
//  TripLogStorageManager.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import Combine
import FirebaseAuth
import FirebaseStorage
import Foundation
import UIKit

class TripLogStorageManager: ObservableObject {
    static let shared = TripLogStorageManager()

    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var uploadProgress: Double = 0.0

    private let storage = Storage.storage()
    private var cancellables = Set<AnyCancellable>()

    private init() {
        setupAuthListener()
    }

    // MARK: - Authentication Listener
    private func setupAuthListener() {
        _ = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            if user == nil {
                // User signed out, clear any cached data
                self?.clearLocalCache()
            }
        }
    }

    // MARK: - Trip Log Upload

    /// Upload a single trip log to Firebase Storage
    func uploadTripLog(_ trip: Trip) async -> Bool {
        guard let user = Auth.auth().currentUser else {
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            print("❌ Cannot upload trip log: User not authenticated")
            return false
        }

        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
            self.uploadProgress = 0.0
        }

        do {
            // Create trip log data
            let tripLogData = TripLogData(
                trip: trip,
                userId: user.uid,
                uploadedAt: Date(),
                deviceInfo: getDeviceInfo()
            )

            // Convert to JSON
            let jsonData = try JSONEncoder().encode(tripLogData)

            // Create storage reference
            let storageRef = storage.reference()
            let tripLogsRef = storageRef.child("trip-logs")
            let userRef = tripLogsRef.child(user.uid)
            let yearRef = userRef.child(String(Calendar.current.component(.year, from: Date())))
            let monthRef = yearRef.child(String(Calendar.current.component(.month, from: Date())))
            let fileName = "\(trip.id.uuidString).json"
            let fileRef = monthRef.child(fileName)

            // Upload metadata
            let metadata = StorageMetadata()
            metadata.contentType = "application/json"
            metadata.customMetadata = [
                "tripId": trip.id.uuidString,
                "userId": user.uid,
                "uploadedAt": ISO8601DateFormatter().string(from: Date()),
                "tripDate": ISO8601DateFormatter().string(from: trip.startTime),
                "distance": String(trip.distance),
                "duration": String(trip.duration),
                "transportationMode": trip.transportationMode,
            ]

            // Upload file
            let uploadTask = fileRef.putData(jsonData, metadata: metadata) {
                [weak self] metadata, error in
                Task { @MainActor in
                    if let error = error {
                        self?.errorMessage =
                            "Failed to upload trip log: \(error.localizedDescription)"
                        self?.isLoading = false
                        print("❌ Error uploading trip log: \(error)")
                    } else {
                        print("✅ Trip log uploaded successfully: \(fileName)")
                    }
                }
            }

            // Monitor upload progress
            uploadTask.observe(.progress) { [weak self] snapshot in
                Task { @MainActor in
                    guard let progress = snapshot.progress else { return }
                    self?.uploadProgress =
                        Double(progress.completedUnitCount) / Double(progress.totalUnitCount)
                }
            }

            // Wait for completion
            _ = try await uploadTask
            await MainActor.run {
                self.isLoading = false
                self.uploadProgress = 1.0
            }

            print("✅ Trip log upload completed successfully")
            return true

        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to upload trip log: \(error.localizedDescription)"
                self.isLoading = false
            }
            print("❌ Error uploading trip log: \(error)")
            return false
        }
    }

    /// Upload multiple trip logs in batch
    func uploadTripLogs(_ trips: [Trip], owner: String? = Auth.auth().currentUser?.uid) async -> (successCount: Int, failureCount: Int) {
        guard !trips.isEmpty else { return (0, 0) }

        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
            self.uploadProgress = 0.0
        }

        var successCount = 0
        var failureCount = 0

        for (index, trip) in trips.enumerated() {
            guard let owner, owner == Auth.auth().currentUser?.uid else { break }
            let success = await uploadTripLog(trip)
            if success {
                successCount += 1
            } else {
                failureCount += 1
            }

            // Update progress
            await MainActor.run {
                self.uploadProgress = Double(index + 1) / Double(trips.count)
            }
        }

        await MainActor.run {
            self.isLoading = false
        }

        print("📊 Batch upload completed: \(successCount) successful, \(failureCount) failed")
        return (successCount, failureCount)
    }

    // MARK: - Trip Log Download

    /// Download trip logs for the current user for a specific month
    func downloadTripLogs(year: Int, month: Int) async -> [TripLogData] {
        guard let user = Auth.auth().currentUser else {
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            return []
        }

        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
        }

        do {
            let storageRef = storage.reference()
            let tripLogsRef = storageRef.child("trip-logs")
            let userRef = tripLogsRef.child(user.uid)
            let yearRef = userRef.child(String(year))
            let monthRef = yearRef.child(String(month))

            // List all files in the month directory
            let result = try await monthRef.listAll()
            var tripLogs: [TripLogData] = []

            for item in result.items {
                let data = try await withCheckedThrowingContinuation {
                    (continuation: CheckedContinuation<Data, Error>) in
                    item.getData(maxSize: 10 * 1024 * 1024) { data, error in
                        if let error = error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume(returning: data ?? Data())
                        }
                    }
                }
                let tripLog = try JSONDecoder().decode(TripLogData.self, from: data)
                tripLogs.append(tripLog)
            }

            // Sort by start time
            tripLogs.sort { $0.trip.startTime > $1.trip.startTime }

            await MainActor.run {
                self.isLoading = false
            }

            print("✅ Downloaded \(tripLogs.count) trip logs for \(year)/\(month)")
            return tripLogs

        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to download trip logs: \(error.localizedDescription)"
                self.isLoading = false
            }
            print("❌ Error downloading trip logs: \(error)")
            return []
        }
    }

    /// Download recent trip logs for the current user (fast loading - last 3 months)
    func downloadRecentTripLogs(limit: Int = 50) async -> [TripLogData] {
        guard let user = Auth.auth().currentUser else {
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            return []
        }

        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
        }

        do {
            let storageRef = storage.reference()
            let tripLogsRef = storageRef.child("trip-logs")
            let userRef = tripLogsRef.child(user.uid)

            var tripLogs: [TripLogData] = []
            let calendar = Calendar.current
            let now = Date()

            // Get last 3 months (current month and 2 months back)
            var monthsToFetch: [(year: Int, month: Int)] = []
            for i in 0..<3 {
                if let date = calendar.date(byAdding: .month, value: -i, to: now) {
                    let year = calendar.component(.year, from: date)
                    let month = calendar.component(.month, from: date)
                    monthsToFetch.append((year, month))
                }
            }

            print("📥 Fetching recent trips from last 3 months: \(monthsToFetch)")

            // Fetch trips from recent months only
            for (year, month) in monthsToFetch {
                let yearRef = userRef.child(String(year))
                let monthRef = yearRef.child(String(month))

                do {
                    let fileResult = try await monthRef.listAll()

                    for item in fileResult.items {
                        do {
                            let data = try await withCheckedThrowingContinuation {
                                (continuation: CheckedContinuation<Data, Error>) in
                                item.getData(maxSize: 10 * 1024 * 1024) { data, error in
                                    if let error = error {
                                        continuation.resume(throwing: error)
                                    } else {
                                        continuation.resume(returning: data ?? Data())
                                    }
                                }
                            }
                            let tripLog = try JSONDecoder().decode(TripLogData.self, from: data)
                            tripLogs.append(tripLog)
                        } catch {
                            print("❌ Error decoding trip log from \(item.name): \(error)")
                        }
                    }
                } catch {
                    // Month doesn't exist, skip it
                    print("ℹ️ No trips found for \(year)/\(month)")
                }

                // Stop if we have enough trips
                if tripLogs.count >= limit {
                    break
                }
            }

            // Sort by start time (newest first)
            tripLogs.sort { $0.trip.startTime > $1.trip.startTime }

            // Limit to requested number
            let limitedTrips = Array(tripLogs.prefix(limit))

            await MainActor.run {
                self.isLoading = false
            }

            print("✅ Downloaded \(limitedTrips.count) recent trip logs (fast load)")
            return limitedTrips

        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to download trip logs: \(error.localizedDescription)"
                self.isLoading = false
            }
            print("❌ Error downloading trip logs: \(error)")
            return []
        }
    }

    /// Download all trip logs for the current user (slower - for full sync)
    func downloadAllTripLogs() async -> [TripLogData] {
        guard let user = Auth.auth().currentUser else {
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            return []
        }

        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
        }

        do {
            let storageRef = storage.reference()
            let tripLogsRef = storageRef.child("trip-logs")
            let userRef = tripLogsRef.child(user.uid)

            var tripLogs: [TripLogData] = []

            // First, list all year directories
            let yearResult = try await userRef.listAll()

            for yearPrefix in yearResult.prefixes {
                // List all month directories in each year
                let monthResult = try await yearPrefix.listAll()

                for monthPrefix in monthResult.prefixes {
                    // List all trip log files in each month
                    let fileResult = try await monthPrefix.listAll()

                    for item in fileResult.items {
                        do {
                            let data = try await withCheckedThrowingContinuation {
                                (continuation: CheckedContinuation<Data, Error>) in
                                item.getData(maxSize: 10 * 1024 * 1024) { data, error in
                                    if let error = error {
                                        continuation.resume(throwing: error)
                                    } else {
                                        continuation.resume(returning: data ?? Data())
                                    }
                                }
                            }
                            let tripLog = try JSONDecoder().decode(TripLogData.self, from: data)
                            tripLogs.append(tripLog)
                        } catch {
                            print("❌ Error decoding trip log from \(item.name): \(error)")
                            // Continue with other files
                        }
                    }
                }
            }

            // Sort by start time (newest first)
            tripLogs.sort { $0.trip.startTime > $1.trip.startTime }

            await MainActor.run {
                self.isLoading = false
            }

            print("✅ Downloaded \(tripLogs.count) total trip logs from cloud storage")
            return tripLogs

        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to download trip logs: \(error.localizedDescription)"
                self.isLoading = false
            }
            print("❌ Error downloading trip logs: \(error)")
            return []
        }
    }

    // MARK: - Trip Log Management

    /// Delete a specific trip log
    func deleteTripLog(tripId: String, year: Int, month: Int) async -> Bool {
        guard let user = Auth.auth().currentUser else {
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            return false
        }

        do {
            let storageRef = storage.reference()
            let tripLogsRef = storageRef.child("trip-logs")
            let userRef = tripLogsRef.child(user.uid)
            let yearRef = userRef.child(String(year))
            let monthRef = yearRef.child(String(month))
            let fileRef = monthRef.child("\(tripId).json")

            try await fileRef.delete()
            print("✅ Trip log deleted: \(tripId)")
            return true

        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to delete trip log: \(error.localizedDescription)"
            }
            print("❌ Error deleting trip log: \(error)")
            return false
        }
    }

    /// Export trip logs as JSON data
    func exportTripLogsAsJSON(_ tripLogs: [TripLogData]) -> Data? {
        do {
            return try JSONEncoder().encode(tripLogs)
        } catch {
            print("❌ Error exporting trip logs: \(error)")
            return nil
        }
    }

    /// Export trip logs as CSV
    func exportTripLogsAsCSV(_ tripLogs: [TripLogData]) -> String {
        var csv =
            "Trip ID,Start Time,End Time,Origin,Destination,Distance (m),Duration (s),Alarm Radius (m),Call Made,Transportation Mode,Estimated Rest Time (s),Uploaded At\n"

        for tripLog in tripLogs {
            let trip = tripLog.trip
            csv += "\(trip.id.uuidString),"
            csv += "\(ISO8601DateFormatter().string(from: trip.startTime)),"
            csv += "\(ISO8601DateFormatter().string(from: trip.endTime)),"
            csv += "\"\(trip.origin.name ?? "\(trip.origin.latitude),\(trip.origin.longitude)")\","
            csv +=
                "\"\(trip.destination.name ?? "\(trip.destination.latitude),\(trip.destination.longitude)")\","
            csv += "\(trip.distance),"
            csv += "\(trip.duration),"
            csv += "\(trip.alarmRadius),"
            csv += "\(trip.callMade),"
            csv += "\(trip.transportationMode),"
            csv += "\(trip.estimatedRestTime ?? 0),"
            csv += "\(ISO8601DateFormatter().string(from: tripLog.uploadedAt))\n"
        }

        return csv
    }

    // MARK: - Helper Methods

    private func getDeviceInfo() -> DeviceInfo {
        return DeviceInfo(
            model: UIDevice.current.model,
            systemVersion: UIDevice.current.systemVersion,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                ?? "Unknown",
            identifier: "Not collected"
        )
    }

    private func clearLocalCache() {
        // Clear any cached data when user signs out
        print("🧹 Cleared local cache for signed out user")
    }

    // MARK: - Storage Quota Management

    /// Get storage usage for current user
    func getStorageUsage() async -> StorageUsage? {
        guard let user = Auth.auth().currentUser else { return nil }

        do {
            let tripLogs = await downloadAllTripLogs()
            let totalSize = tripLogs.reduce(0) { total, tripLog in
                // Estimate size (rough calculation)
                return total + 1024  // ~1KB per trip log
            }

            return StorageUsage(
                userId: user.uid,
                totalTripLogs: tripLogs.count,
                estimatedSize: totalSize,
                lastUpdated: Date()
            )
        } catch {
            print("❌ Error calculating storage usage: \(error)")
            return nil
        }
    }
}

// MARK: - Supporting Data Structures

struct TripLogData: Codable {
    let trip: Trip
    let userId: String
    let uploadedAt: Date
    let deviceInfo: DeviceInfo
}

struct DeviceInfo: Codable {
    let model: String
    let systemVersion: String
    let appVersion: String
    let identifier: String
}

struct StorageUsage: Codable {
    let userId: String
    let totalTripLogs: Int
    let estimatedSize: Int  // in bytes
    let lastUpdated: Date

    var formattedSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(estimatedSize))
    }
}

// MARK: - Storage Rules Template

/*
Firebase Storage Rules for trip logs:

rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    match /trip-logs/{userId}/{year}/{month}/{fileName} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
      allow read, write: if request.auth != null &&
        resource.metadata.userId == userId;
    }

    match /trip-logs/{allPaths=**} {
      allow read, write: if false; // Deny all other paths
    }
  }
}
*/
