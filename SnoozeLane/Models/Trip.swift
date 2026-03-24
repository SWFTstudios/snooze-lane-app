import CoreLocation
import Foundation

struct Trip: Codable, Identifiable {
    let id: UUID
    let startTime: Date
    let endTime: Date
    let origin: TripLocation
    let destination: TripLocation
    let distance: Double  // in meters
    let duration: TimeInterval  // in seconds
    let alarmRadius: Double  // in meters
    let callMade: Bool
    let transportationMode: String
    let estimatedRestTime: TimeInterval?  // in seconds

    init(
        startTime: Date, endTime: Date, origin: TripLocation, destination: TripLocation,
        distance: Double, duration: TimeInterval, alarmRadius: Double, callMade: Bool,
        transportationMode: String, estimatedRestTime: TimeInterval? = nil
    ) {
        self.id = UUID()
        self.startTime = startTime
        self.endTime = endTime
        self.origin = origin
        self.destination = destination
        self.distance = distance
        self.duration = duration
        self.alarmRadius = alarmRadius
        self.callMade = callMade
        self.transportationMode = transportationMode
        self.estimatedRestTime = estimatedRestTime
    }

    var formattedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) % 3600 / 60
        let seconds = Int(duration) % 60

        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }

    var formattedDurationShort: String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) % 3600 / 60

        if hours > 0 {
            return "\(hours)h \(minutes)mins"
        } else {
            return "\(minutes)mins"
        }
    }

    var formattedDistance: String {
        return DistanceFormattingManager.shared.formatDistanceForDisplay(distance)
    }

    var formattedRestTime: String {
        guard let restTime = estimatedRestTime else { return "N/A" }
        let minutes = Int(restTime) / 60
        return "\(minutes)m"
    }

    var formattedAlarmRadius: String {
        return DistanceFormattingManager.shared.formatAlarmRadius(alarmRadius)
    }
}

struct TripLocation: Codable {
    let latitude: Double
    let longitude: Double
    let name: String?

    init(coordinate: CLLocationCoordinate2D, name: String? = nil) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.name = name
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
