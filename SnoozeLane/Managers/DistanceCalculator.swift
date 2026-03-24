//
//  DistanceCalculator.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import Foundation
import CoreLocation
import MapKit

class DistanceCalculator: ObservableObject {
    static let shared = DistanceCalculator()
    
    private init() {}
    
    /// Calculate route-based distance between two points using MapKit
    func calculateRouteDistance(from origin: CLLocation, to destination: CLLocation, transportationMode: String = "car") async -> Double {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        
        // Set transportation type based on mode
        switch transportationMode.lowercased() {
        case "walking", "walk":
            request.transportType = .walking
        case "cycling", "bike", "bicycle":
            request.transportType = .walking // MapKit doesn't have cycling, use walking as approximation
        case "transit", "public":
            request.transportType = .transit
        default:
            request.transportType = .automobile
        }
        
        do {
            let directions = MKDirections(request: request)
            let response = try await directions.calculate()
            
            if let route = response.routes.first {
                let distanceInMeters = route.distance
                print("🗺️ Route distance calculated: \(distanceInMeters)m via \(transportationMode)")
                return distanceInMeters
            }
        } catch {
            print("❌ Route calculation failed: \(error)")
        }
        
        // Fallback to straight-line distance if route calculation fails
        let straightLineDistance = origin.distance(from: destination)
        print("📏 Using straight-line distance as fallback: \(straightLineDistance)m")
        return straightLineDistance
    }
    
    /// Calculate cumulative distance traveled along a path of locations
    func calculatePathDistance(locations: [CLLocation]) -> Double {
        guard locations.count >= 2 else { return 0.0 }
        
        var totalDistance: Double = 0.0
        
        for i in 1..<locations.count {
            let distance = locations[i].distance(from: locations[i-1])
            totalDistance += distance
        }
        
        print("🛤️ Path distance calculated: \(totalDistance)m from \(locations.count) points")
        return totalDistance
    }
    
    /// Calculate distance with validation and multiple fallback methods
    func calculateValidatedDistance(from origin: CLLocation, to destination: CLLocation, transportationMode: String = "car") async -> Double {
        // Method 1: Try route-based calculation
        let routeDistance = await calculateRouteDistance(from: origin, to: destination, transportationMode: transportationMode)
        
        // Validate the route distance (should be reasonable)
        let straightLineDistance = origin.distance(from: destination)
        
        // If route distance is too small compared to straight line, something went wrong
        if routeDistance < straightLineDistance * 0.8 {
            print("⚠️ Route distance seems too small, using straight-line distance")
            return straightLineDistance
        }
        
        // If route distance is extremely large, use straight-line as fallback
        if routeDistance > straightLineDistance * 10 {
            print("⚠️ Route distance seems too large, using straight-line distance")
            return straightLineDistance
        }
        
        return routeDistance
    }
    
    /// Get distance with proper formatting for display
    func getFormattedDistance(_ distance: Double) -> String {
        let km = distance / 1000
        if km >= 1 {
            return String(format: "%.1f km", km)
        } else {
            return String(format: "%.0f m", distance)
        }
    }
    
    /// Validate if a distance value is reasonable
    func isValidDistance(_ distance: Double) -> Bool {
        return distance > 0 && distance < 10000 // Reasonable range: 0 to 10km
    }
}
