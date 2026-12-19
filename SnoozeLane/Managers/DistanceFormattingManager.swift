//
//  DistanceFormattingManager.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import Foundation
import SwiftUI

enum DistanceUnit: String, CaseIterable, Codable {
    case meters = "meters"
    case kilometers = "kilometers"
    case feet = "feet"
    case miles = "miles"
    
    var displayName: String {
        switch self {
        case .meters:
            return "Meters"
        case .kilometers:
            return "Kilometers"
        case .feet:
            return "Feet"
        case .miles:
            return "Miles"
        }
    }
    
    var shortName: String {
        switch self {
        case .meters:
            return "m"
        case .kilometers:
            return "km"
        case .feet:
            return "ft"
        case .miles:
            return "mi"
        }
    }
}

class DistanceFormattingManager: ObservableObject {
    static let shared = DistanceFormattingManager()
    
    @Published var selectedUnit: DistanceUnit {
        didSet {
            UserDefaults.standard.set(selectedUnit.rawValue, forKey: "selectedDistanceUnit")
        }
    }
    
    private init() {
        // Load saved unit preference or default to kilometers
        if let savedUnit = UserDefaults.standard.string(forKey: "selectedDistanceUnit"),
           let unit = DistanceUnit(rawValue: savedUnit) {
            self.selectedUnit = unit
        } else {
            // Check for legacy useMetricUnits preference for backward compatibility
            let useMetricUnits = UserDefaults.standard.bool(forKey: "useMetricUnits")
            self.selectedUnit = useMetricUnits ? .kilometers : .miles
            
            // Migrate to new system
            UserDefaults.standard.set(selectedUnit.rawValue, forKey: "selectedDistanceUnit")
            UserDefaults.standard.removeObject(forKey: "useMetricUnits")
        }
    }
    
    /// Convert distance from meters to the selected unit
    func convertDistance(_ distanceInMeters: Double) -> Double {
        switch selectedUnit {
        case .meters:
            return distanceInMeters
        case .kilometers:
            return distanceInMeters / 1000.0
        case .feet:
            return distanceInMeters * 3.28084
        case .miles:
            return distanceInMeters * 0.000621371
        }
    }
    
    /// Format distance with proper unit and decimal places
    func formatDistance(_ distanceInMeters: Double, includeUnit: Bool = true) -> String {
        let convertedDistance = convertDistance(distanceInMeters)
        
        switch selectedUnit {
        case .meters:
            if convertedDistance >= 1000 {
                // Show in km if over 1000m
                let km = convertedDistance / 1000.0
                let formattedKm = String(format: "%.1f km", km)
                return includeUnit ? formattedKm : String(format: "%.1f", km)
            } else {
                let formattedM = String(format: "%.0f m", convertedDistance)
                return includeUnit ? formattedM : String(format: "%.0f", convertedDistance)
            }
        case .kilometers:
            let formatted = String(format: "%.1f km", convertedDistance)
            return includeUnit ? formatted : String(format: "%.1f", convertedDistance)
        case .feet:
            if convertedDistance >= 5280 {
                // Show in miles if over 5280ft
                let miles = convertedDistance / 5280.0
                let formattedMiles = String(format: "%.1f mi", miles)
                return includeUnit ? formattedMiles : String(format: "%.1f", miles)
            } else {
                let formatted = String(format: "%.0f ft", convertedDistance)
                return includeUnit ? formatted : String(format: "%.0f", convertedDistance)
            }
        case .miles:
            let formatted = String(format: "%.1f mi", convertedDistance)
            return includeUnit ? formatted : String(format: "%.1f", convertedDistance)
        }
    }
    
    /// Format distance for display in trip statistics (always with unit)
    func formatDistanceForDisplay(_ distanceInMeters: Double) -> String {
        return formatDistance(distanceInMeters, includeUnit: true)
    }
    
    /// Format distance for alarm radius display
    func formatAlarmRadius(_ radiusInMeters: Double) -> String {
        switch selectedUnit {
        case .kilometers, .miles:
            let value = convertDistance(radiusInMeters)
            if value > 0 && value < 0.01 { return "<0.01 " + selectedUnit.shortName }
            return String(format: "%.2f %@", value, selectedUnit.shortName)
        case .feet, .meters:
            return String(format: "%.0f %@", convertDistance(radiusInMeters), selectedUnit.shortName)
        }
    }
    
    /// Convert distance from selected unit back to meters (for settings)
    func convertToMeters(_ distance: Double) -> Double {
        switch selectedUnit {
        case .meters:
            return distance
        case .kilometers:
            return distance * 1000.0
        case .feet:
            return distance / 3.28084
        case .miles:
            return distance / 0.000621371
        }
    }
    
    /// Get appropriate step size for sliders based on unit
    func getSliderStepSize() -> Double {
        switch selectedUnit {
        case .meters:
            return 50.0
        case .kilometers:
            return 0.05
        case .feet:
            return 100.0
        case .miles:
            return 0.1
        }
    }
    
    /// Get minimum value for sliders based on unit
    func getSliderMinimum() -> Double {
        switch selectedUnit {
        case .meters:
            return 100.0
        case .kilometers:
            return 0.1
        case .feet:
            return 300.0
        case .miles:
            return 0.1
        }
    }
    
    /// Get maximum value for sliders based on unit
    func getSliderMaximum() -> Double {
        switch selectedUnit {
        case .meters:
            return 5000.0
        case .kilometers:
            return 5.0
        case .feet:
            return 16000.0
        case .miles:
            return 3.0
        }
    }
    
    /// Get current slider value converted from meters
    func getSliderValue(from meters: Double) -> Double {
        return convertDistance(meters)
    }
    
    /// Convert slider value back to meters
    func getMeters(from sliderValue: Double) -> Double {
        return convertToMeters(sliderValue)
    }
}
