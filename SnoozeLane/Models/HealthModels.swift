//
//  HealthModels.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/29/25.
//

import Foundation
import SwiftUI

// MARK: - Health Data Models
struct SleepData {
    let totalSleepTime: String
    let deepSleepTime: String
    let remSleepTime: String
    let lightSleepTime: String
    let sleepQuality: String
    let sleepQualityScore: Int

    init(
        totalSleep: TimeInterval, deepSleep: TimeInterval, remSleep: TimeInterval,
        lightSleep: TimeInterval
    ) {
        self.totalSleepTime = Self.formatDuration(totalSleep)
        self.deepSleepTime = Self.formatDuration(deepSleep)
        self.remSleepTime = Self.formatDuration(remSleep)
        self.lightSleepTime = Self.formatDuration(lightSleep)

        let qualityScore = Self.calculateSleepQuality(
            deepSleep: deepSleep, remSleep: remSleep, lightSleep: lightSleep)
        self.sleepQualityScore = qualityScore
        self.sleepQuality = Self.getSleepQualityDescription(score: qualityScore)
    }

    private static func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration.truncatingRemainder(dividingBy: 3600)) / 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    private static func calculateSleepQuality(
        deepSleep: TimeInterval, remSleep: TimeInterval, lightSleep: TimeInterval
    ) -> Int {
        let totalSleep = deepSleep + remSleep + lightSleep

        if totalSleep == 0 {
            return 0
        }

        // Calculate quality score based on sleep stage distribution
        let deepSleepPercentage = deepSleep / totalSleep
        let remSleepPercentage = remSleep / totalSleep
        let lightSleepPercentage = lightSleep / totalSleep

        // Ideal sleep distribution: 20% deep, 25% REM, 55% light
        let deepScore = max(0, 100 - abs(deepSleepPercentage - 0.20) * 500)
        let remScore = max(0, 100 - abs(remSleepPercentage - 0.25) * 500)
        let lightScore = max(0, 100 - abs(lightSleepPercentage - 0.55) * 500)

        let averageScore = (deepScore + remScore + lightScore) / 3
        return min(100, max(0, Int(averageScore)))
    }

    private static func getSleepQualityDescription(score: Int) -> String {
        switch score {
        case 80...100:
            return "Excellent"
        case 60..<80:
            return "Good"
        case 40..<60:
            return "Fair"
        case 20..<40:
            return "Poor"
        default:
            return "Very Poor"
        }
    }
}

// MARK: - Awake Time Data Model
struct AwakeTimeData: Identifiable {
    let id = UUID()
    let date: Date
    let awakeHours: Double
    let screenTimeHours: Double
    let tripTimeHours: Double
    
    var formattedAwakeTime: String {
        let hours = Int(awakeHours)
        let minutes = Int((awakeHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var awakeTimePercentage: Double {
        // Assuming 16 hours of potential awake time (24 - 8 hours sleep)
        return min(1.0, awakeHours / 16.0)
    }
}

// MARK: - Combined Daily Data for Dashboard
struct DashboardDayData: Identifiable {
    let id = UUID()
    let date: Date
    let sleepHours: Double
    let awakeHours: Double
    let sleepQualityScore: Int
    let tripCount: Int
    let tripDurationHours: Double
    
    var formattedSleep: String {
        let hours = Int(sleepHours)
        let minutes = Int((sleepHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var formattedAwake: String {
        let hours = Int(awakeHours)
        let minutes = Int((awakeHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var dayOfWeek: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
    
    var shortDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Lifetime Statistics Model
struct LifetimeStatistics {
    let totalSleepHours: Double
    let averageSleepHours: Double
    let totalAwakeHours: Double
    let averageAwakeHours: Double
    let totalDaysTracked: Int
    let bestNightHours: Double
    let bestNightDate: Date?
    let worstNightHours: Double
    let worstNightDate: Date?
    let averageQualityScore: Int
    let sleepConsistencyScore: Double
    let currentStreak: Int
    let longestStreak: Int
    
    var formattedTotalSleep: String {
        let hours = Int(totalSleepHours)
        return "\(hours)"
    }
    
    var formattedAverageSleep: String {
        let hours = Int(averageSleepHours)
        let minutes = Int((averageSleepHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var formattedBestNight: String {
        let hours = Int(bestNightHours)
        let minutes = Int((bestNightHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
    
    var consistencyDescription: String {
        switch sleepConsistencyScore {
        case 0.8...1.0: return "Very Consistent"
        case 0.6..<0.8: return "Consistent"
        case 0.4..<0.6: return "Variable"
        default: return "Inconsistent"
        }
    }
    
    var qualityDescription: String {
        switch averageQualityScore {
        case 80...100: return "Excellent"
        case 60..<80: return "Good"
        case 40..<60: return "Fair"
        case 20..<40: return "Poor"
        default: return "Very Poor"
        }
    }
    
    static var empty: LifetimeStatistics {
        LifetimeStatistics(
            totalSleepHours: 0,
            averageSleepHours: 0,
            totalAwakeHours: 0,
            averageAwakeHours: 0,
            totalDaysTracked: 0,
            bestNightHours: 0,
            bestNightDate: nil,
            worstNightHours: 0,
            worstNightDate: nil,
            averageQualityScore: 0,
            sleepConsistencyScore: 0,
            currentStreak: 0,
            longestStreak: 0
        )
    }
}

// MARK: - Time Range Enum
enum DashboardTimeRange: String, CaseIterable, Identifiable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case year = "Year"
    case lifetime = "Lifetime"
    
    var id: String { rawValue }
    
    var days: Int? {
        switch self {
        case .day: return 1
        case .week: return 7
        case .month: return 30
        case .year: return 365
        case .lifetime: return nil
        }
    }
    
    var title: String { rawValue }
    
    var icon: String {
        switch self {
        case .day: return "sun.max.fill"
        case .week: return "calendar.badge.clock"
        case .month: return "calendar"
        case .year: return "calendar.circle"
        case .lifetime: return "infinity"
        }
    }
}

// MARK: - Sleep Quality Level
enum SleepQualityLevel: String, CaseIterable {
    case excellent = "Excellent"
    case good = "Good"
    case fair = "Fair"
    case poor = "Poor"
    case veryPoor = "Very Poor"
    
    var color: Color {
        switch self {
        case .excellent: return .green
        case .good: return .blue
        case .fair: return .yellow
        case .poor: return .orange
        case .veryPoor: return .red
        }
    }
    
    var icon: String {
        switch self {
        case .excellent: return "star.fill"
        case .good: return "star.leadinghalf.filled"
        case .fair: return "star"
        case .poor: return "star.slash"
        case .veryPoor: return "exclamationmark.triangle"
        }
    }
    
    static func from(score: Int) -> SleepQualityLevel {
        switch score {
        case 80...100: return .excellent
        case 60..<80: return .good
        case 40..<60: return .fair
        case 20..<40: return .poor
        default: return .veryPoor
        }
    }
}

// MARK: - Graph Data Point
struct GraphDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let sleepValue: Double
    let awakeValue: Double
    let label: String
    
    var normalizedSleep: Double {
        // Normalize to 0-1 range based on 12 hours max
        return min(1.0, sleepValue / 12.0)
    }
    
    var normalizedAwake: Double {
        // Normalize to 0-1 range based on 16 hours max
        return min(1.0, awakeValue / 16.0)
    }
}

// MARK: - Additional Health Data Models

struct TemperatureSample: Identifiable {
    let id = UUID()
    let date: Date
    let temperature: Double // in Fahrenheit
    
    var celsius: Double {
        return (temperature - 32) * 5 / 9
    }
}

struct HeartRateSample: Identifiable {
    let id = UUID()
    let date: Date
    let bpm: Double // beats per minute
}

struct RespiratoryRateSample: Identifiable {
    let id = UUID()
    let date: Date
    let breathsPerMinute: Double
}
