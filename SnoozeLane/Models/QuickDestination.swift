import CoreLocation
import Foundation
import MapKit
import SwiftUI

struct QuickDestination: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var icon: String
    var colorHex: String
    var category: QuickDestinationCategory

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    
    var color: Color {
        Color(hex: colorHex) ?? .blue
    }

    init(
        id: String = UUID().uuidString, title: String, subtitle: String, latitude: Double,
        longitude: Double, icon: String, colorHex: String, category: QuickDestinationCategory
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.icon = icon
        self.colorHex = colorHex
        self.category = category
    }
}

enum QuickDestinationCategory: String, CaseIterable, Codable {
    case home = "home"
    case work = "work"
    case gym = "gym"
    case grocery = "grocery"
    case coffee = "coffee"
    case restaurant = "restaurant"
    case gas = "gas"
    case hospital = "hospital"
    case school = "school"
    case airport = "airport"
    case other = "other"

    var displayName: String {
        switch self {
        case .home: return "Home"
        case .work: return "Work"
        case .gym: return "Gym"
        case .grocery: return "Grocery"
        case .coffee: return "Coffee Shop"
        case .restaurant: return "Restaurant"
        case .gas: return "Gas Station"
        case .hospital: return "Hospital"
        case .school: return "School"
        case .airport: return "Airport"
        case .other: return "Other"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .work: return "briefcase.fill"
        case .gym: return "dumbbell.fill"
        case .grocery: return "cart.fill"
        case .coffee: return "cup.and.saucer.fill"
        case .restaurant: return "fork.knife"
        case .gas: return "fuelpump.fill"
        case .hospital: return "cross.case.fill"
        case .school: return "graduationcap.fill"
        case .airport: return "airplane"
        case .other: return "mappin.circle.fill"
        }
    }

    var color: String {
        switch self {
        case .home: return "#007AFF"  // Blue
        case .work: return "#34C759"  // Green
        case .gym: return "#AF52DE"  // Purple
        case .grocery: return "#FF9500"  // Orange
        case .coffee: return "#8B4513"  // Brown
        case .restaurant: return "#FF6B6B"  // Red
        case .gas: return "#FFD700"  // Gold
        case .hospital: return "#FF1493"  // Pink
        case .school: return "#4B0082"  // Indigo
        case .airport: return "#00CED1"  // Cyan
        case .other: return "#FF3B30"  // Red
        }
    }
}

extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a: UInt64
        let r: UInt64
        let g: UInt64
        let b: UInt64
        switch hex.count {
        case 3:  // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:  // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
