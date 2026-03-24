import Foundation
import FirebaseFirestore

struct Review: Identifiable, Codable {
    @DocumentID var id: String?
    let userId: String
    let userPhoneNumber: String
    let reviewText: String
    let rating: Int // 1-5 stars
    let deviceInfo: String
    let iOSVersion: String
    let appVersion: String
    let timestamp: Date
    let status: ReviewStatus
    
    enum ReviewStatus: String, Codable, CaseIterable {
        case pending = "pending"
        case reviewed = "reviewed"
        case resolved = "resolved"
        case flagged = "flagged"
        
        var displayName: String {
            switch self {
            case .pending: return "Pending"
            case .reviewed: return "Reviewed"
            case .resolved: return "Resolved"
            case .flagged: return "Flagged"
            }
        }
        
        var color: String {
            switch self {
            case .pending: return "orange"
            case .reviewed: return "blue"
            case .resolved: return "green"
            case .flagged: return "red"
            }
        }
    }
    
    init(userId: String, userPhoneNumber: String, reviewText: String, rating: Int, deviceInfo: String, iOSVersion: String, appVersion: String) {
        self.userId = userId
        self.userPhoneNumber = userPhoneNumber
        self.reviewText = reviewText
        self.rating = max(1, min(5, rating)) // Ensure rating is between 1-5
        self.deviceInfo = deviceInfo
        self.iOSVersion = iOSVersion
        self.appVersion = appVersion
        self.timestamp = Date()
        self.status = .pending
    }
    
    // Computed properties for display
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
    
    var ratingStars: String {
        return String(repeating: "⭐", count: rating)
    }
}
