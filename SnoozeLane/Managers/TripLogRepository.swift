//
//  TripLogRepository.swift
//  SnoozeLane
//
//  Created for Firestore-backed trip logs with filtering/sorting.
//

import FirebaseAuth
import FirebaseFirestore
import Foundation
import UIKit

/// Repository responsible for reading/writing trip logs in Firestore under `Users/{uid}/Trips`.
final class TripLogRepository {
    static let shared = TripLogRepository()

    private let db = Firestore.firestore()

    private init() {}

    // MARK: - Types

    enum RepositoryError: LocalizedError {
        case unauthenticated
        case encodingFailed(Error)

        var errorDescription: String? {
            switch self {
            case .unauthenticated:
                return "User must be authenticated before accessing trip logs."
            case .encodingFailed(let error):
                return "Failed to encode trip data: \(error.localizedDescription)"
            }
        }
    }

    struct TripQueryFilters: Equatable {
        enum SortOrder: String, CaseIterable, Identifiable {
            case newestFirst
            case oldestFirst

            var id: String { rawValue }
            var firestoreDescending: Bool {
                switch self {
                case .newestFirst: return true
                case .oldestFirst: return false
                }
            }
        }

        var startDate: Date?
        var endDate: Date?
        var minDistance: Double?
        var maxDistance: Double?
        var transportationModes: Set<String>
        var sortOrder: SortOrder

        init(
            startDate: Date? = nil,
            endDate: Date? = nil,
            minDistance: Double? = nil,
            maxDistance: Double? = nil,
            transportationModes: Set<String> = [],
            sortOrder: SortOrder = .newestFirst
        ) {
            self.startDate = startDate
            self.endDate = endDate
            self.minDistance = minDistance
            self.maxDistance = maxDistance
            self.transportationModes = transportationModes
            self.sortOrder = sortOrder
        }

        fileprivate func normalizedTransportationModes() -> [String] {
            transportationModes.map { $0.lowercased() }
        }

        func matchesDistance(_ distance: Double) -> Bool {
            if let minDistance, distance < minDistance { return false }
            if let maxDistance, distance > maxDistance { return false }
            return true
        }
    }

    struct TripQueryResult {
        let trips: [TripLogData]
        let lastDocument: DocumentSnapshot?
        let fetchedCount: Int
    }

    // MARK: - Public API

    /// Save a single completed trip to Firestore (upsert by `tripId`)
    func saveTrip(
        _ trip: Trip,
        userId: String? = nil,
        deviceInfo: DeviceInfo? = nil
    ) async throws {
        _ = try await saveTrips([trip], userId: userId, deviceInfo: deviceInfo)
    }

    /// Save multiple trips (batched). Returns number saved.
    @discardableResult
    func saveTrips(
        _ trips: [Trip],
        userId: String? = nil,
        deviceInfo: DeviceInfo? = nil
    ) async throws -> Int {
        guard let resolvedUserId = userId ?? Auth.auth().currentUser?.uid else {
            throw RepositoryError.unauthenticated
        }
        guard !trips.isEmpty else { return 0 }

        let chunks = trips.chunked(into: 400)  // under Firestore batch limit
        var totalSaved = 0
        let timestamp = Date()

        for chunk in chunks {
            let batch = db.batch()
            for trip in chunk {
                let record = TripLogRecord(
                    trip: trip,
                    userId: resolvedUserId,
                    uploadedAt: timestamp,
                    deviceInfo: deviceInfo ?? defaultDeviceInfo()
                )
                let docRef = userTripsCollection(for: resolvedUserId).document(record.tripId)
                do {
                    try batch.setData(from: record, forDocument: docRef, merge: true)
                    totalSaved += 1
                } catch {
                    throw RepositoryError.encodingFailed(error)
                }
            }
            try await batch.commit()
        }

        return totalSaved
    }

    /// Fetch trips ordered by `startTime`, with optional filters and pagination.
    func fetchTrips(
        limit: Int = 25,
        filters: TripQueryFilters = TripQueryFilters(),
        startAfter: DocumentSnapshot? = nil,
        userId: String? = nil
    ) async throws -> TripQueryResult {
        guard let resolvedUserId = userId ?? Auth.auth().currentUser?.uid else {
            throw RepositoryError.unauthenticated
        }

        var query: Query = userTripsCollection(for: resolvedUserId)
            .order(
                by: "startTime",
                descending: filters.sortOrder.firestoreDescending
            )

        if let startDate = filters.startDate {
            query = query.whereField("startTime", isGreaterThanOrEqualTo: startDate)
        }
        if let endDate = filters.endDate {
            query = query.whereField("startTime", isLessThanOrEqualTo: endDate)
        }

        let normalizedModes = filters.normalizedTransportationModes()
        if !normalizedModes.isEmpty {
            query = query.whereField(
                "transportationModeLowercase",
                in: Array(normalizedModes.prefix(10))
            )
        }

        if let cursor = startAfter {
            query = query.start(afterDocument: cursor)
        }

        let snapshot = try await query.limit(to: limit).getDocuments()
        let decodedTrips: [TripLogData] = snapshot.documents.compactMap { document in
            do {
                let record = try document.data(as: TripLogRecord.self)
                return record.toTripLogData()
            } catch {
                print("❌ Failed to decode TripLogRecord \(document.documentID): \(error)")
                return nil
            }
        }

        // Distance inequality is client-side (Firestore only allows one inequality in a query).
        let distanceFiltered = decodedTrips.filter { filters.matchesDistance($0.trip.distance) }

        return TripQueryResult(
            trips: distanceFiltered,
            lastDocument: snapshot.documents.last,
            fetchedCount: snapshot.documents.count
        )
    }

    /// Count trips on server (aggregate query)
    func remoteTripCount(userId: String? = nil) async throws -> Int {
        guard let resolvedUserId = userId ?? Auth.auth().currentUser?.uid else {
            throw RepositoryError.unauthenticated
        }
        let aggregateQuery = userTripsCollection(for: resolvedUserId).count
        let snapshot = try await aggregateQuery.getAggregation(source: .server)
        return Int(truncating: snapshot.count)
    }

    // MARK: - Helpers

    private func userTripsCollection(for userId: String) -> CollectionReference {
        db.collection("Users").document(userId).collection("Trips")
    }

    private func defaultDeviceInfo() -> DeviceInfo {
        DeviceInfo(
            model: UIDevice.current.model,
            systemVersion: UIDevice.current.systemVersion,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                ?? "Unknown",
            identifier: UIDevice.current.identifierForVendor?.uuidString ?? "Unknown"
        )
    }
}

// MARK: - TripLogRecord

/// Firestore storage model for a trip, includes flattened fields for efficient querying.
private struct TripLogRecord: Codable {
    let tripId: String
    let userId: String
    let trip: Trip
    let uploadedAt: Date
    let deviceInfo: DeviceInfo

    // Flattened fields for querying.
    let startTime: Date
    let endTime: Date
    let distanceMeters: Double
    let durationSeconds: Double
    let transportationMode: String
    let transportationModeLowercase: String
    let callMade: Bool
    let alarmRadiusMeters: Double

    init(
        trip: Trip,
        userId: String,
        uploadedAt: Date,
        deviceInfo: DeviceInfo
    ) {
        self.trip = trip
        self.userId = userId
        self.uploadedAt = uploadedAt
        self.deviceInfo = deviceInfo
        self.tripId = trip.id.uuidString

        self.startTime = trip.startTime
        self.endTime = trip.endTime
        self.distanceMeters = trip.distance
        self.durationSeconds = trip.duration
        self.transportationMode = trip.transportationMode
        self.transportationModeLowercase = trip.transportationMode.lowercased()
        self.callMade = trip.callMade
        self.alarmRadiusMeters = trip.alarmRadius
    }

    func toTripLogData() -> TripLogData {
        TripLogData(
            trip: trip,
            userId: userId,
            uploadedAt: uploadedAt,
            deviceInfo: deviceInfo
        )
    }
}

// MARK: - Small utilities

extension Array {
    fileprivate func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [] }
        var chunks: [[Element]] = []
        var index = 0
        while index < count {
            let end = Swift.min(index + size, count)
            chunks.append(Array(self[index..<end]))
            index = end
        }
        return chunks
    }
}
