//
//  LocationGeocodingManager.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import Foundation
import CoreLocation
import UIKit

class LocationGeocodingManager: ObservableObject {
    static let shared = LocationGeocodingManager()
    
    private let geocoder = CLGeocoder()
    private var cache: [String: String] = [:]
    
    private init() {}
    
    /// Get address from coordinates with caching
    func getAddress(from coordinate: CLLocationCoordinate2D) async -> String {
        let cacheKey = "\(coordinate.latitude),\(coordinate.longitude)"
        
        // Check cache first
        if let cachedAddress = cache[cacheKey] {
            return cachedAddress
        }
        
        // Perform reverse geocoding
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            
            if let placemark = placemarks.first {
                let address = formatAddress(from: placemark)
                
                // Cache the result
                cache[cacheKey] = address
                
                print("📍 Reverse geocoded: \(coordinate.latitude), \(coordinate.longitude) -> \(address)")
                return address
            }
        } catch {
            print("❌ Reverse geocoding failed: \(error)")
        }
        
        // Fallback to coordinates if geocoding fails
        let fallbackAddress = String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
        cache[cacheKey] = fallbackAddress
        return fallbackAddress
    }
    
    /// Get address from CLLocation
    func getAddress(from location: CLLocation) async -> String {
        return await getAddress(from: location.coordinate)
    }
    
    /// Format address from CLPlacemark
    private func formatAddress(from placemark: CLPlacemark) -> String {
        var addressComponents: [String] = []
        
        // Street number and name
        if let subThoroughfare = placemark.subThoroughfare,
           let thoroughfare = placemark.thoroughfare {
            addressComponents.append("\(subThoroughfare) \(thoroughfare)")
        } else if let thoroughfare = placemark.thoroughfare {
            addressComponents.append(thoroughfare)
        }
        
        // City
        if let locality = placemark.locality {
            addressComponents.append(locality)
        }
        
        // State
        if let administrativeArea = placemark.administrativeArea {
            addressComponents.append(administrativeArea)
        }
        
        // If we have components, join them with ", "
        if !addressComponents.isEmpty {
            return addressComponents.joined(separator: ", ")
        }
        
        // Fallback to name or country
        if let name = placemark.name {
            return name
        }
        
        if let country = placemark.country {
            return country
        }
        
        // Ultimate fallback
        return "Unknown Location"
    }
    
    /// Clear cache (useful for testing or memory management)
    func clearCache() {
        cache.removeAll()
        print("🗑️ Location geocoding cache cleared")
    }
    
    /// Get cache size for debugging
    var cacheSize: Int {
        return cache.count
    }
}
