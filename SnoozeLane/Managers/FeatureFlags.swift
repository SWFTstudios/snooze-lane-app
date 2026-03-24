//
//  FeatureFlags.swift
//  SnoozeLane
//
//  Centralized feature flags for runtime switches.
//

import Foundation

enum TripLogsDataSource: String {
    case storage
    case firestore
}

final class FeatureFlags {
    static let shared = FeatureFlags()
    private init() {}

    private let tripLogsDataSourceKey = "feature_trip_logs_data_source"

    var tripLogsDataSource: TripLogsDataSource {
        get {
            if let raw = UserDefaults.standard.string(forKey: tripLogsDataSourceKey),
                let value = TripLogsDataSource(rawValue: raw)
            {
                return value
            }
            return .storage
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: tripLogsDataSourceKey)
        }
    }
}
