import FirebaseAuth
import FirebaseFirestore
import Foundation
import SwiftUI

@MainActor
final class QuickDestinationsManager: ObservableObject {
    @Published private(set) var quickDestinations: [QuickDestination] = []
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncDate: Date?
    private var listener: ListenerRegistration?
    private let db: Firestore
    private let userDefaults = UserDefaults.standard
    private var owner: String?
    private var quickDestinationsKey: String { "savedQuickDestinations." + (owner ?? "signedOut") }
    private let maxDestinations = 4

    static let shared = QuickDestinationsManager()

    init() {
        db = Firestore.firestore()
        _ = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                guard let self else { return }
                self.listener?.remove()
                guard Auth.auth().currentUser?.uid == user?.uid else { return }
                self.owner = user?.uid
                self.quickDestinations = []
                if user != nil {
                    self.loadLocalQuickDestinations()
                    self.syncWithFirebase()
                }
            }
        }
    }

    deinit {
        listener?.remove()
    }

    // MARK: - Public Methods

    func addQuickDestination(_ destination: QuickDestination) async throws {
        guard let owner, owner == Auth.auth().currentUser?.uid else { throw QuickDestinationError.firebaseError }
        guard quickDestinations.count < maxDestinations else {
            throw QuickDestinationError.maxDestinationsReached
        }
        
        // Add to local array
        quickDestinations.append(destination)

        // Save locally
        saveLocalQuickDestinations()

        // Save to Firebase if user is logged in
        if let userId = Auth.auth().currentUser?.uid {
            try await saveQuickDestinationToFirebase(destination, userId: userId)
        }
    }

    func updateQuickDestination(_ destination: QuickDestination) async throws {
        guard let owner, owner == Auth.auth().currentUser?.uid else { throw QuickDestinationError.firebaseError }
        // Update in local array
        if let index = quickDestinations.firstIndex(where: { $0.id == destination.id }) {
            quickDestinations[index] = destination

            // Save locally
            saveLocalQuickDestinations()

            // Update in Firebase if user is logged in
            if let userId = Auth.auth().currentUser?.uid {
                try await saveQuickDestinationToFirebase(destination, userId: userId)
            }
        }
    }

    func deleteQuickDestination(_ destination: QuickDestination) async throws {
        guard let owner, owner == Auth.auth().currentUser?.uid else { throw QuickDestinationError.firebaseError }
        // Remove from local array
        quickDestinations.removeAll { $0.id == destination.id }

        // Save locally
        saveLocalQuickDestinations()

        // Remove from Firebase if user is logged in
        if let userId = Auth.auth().currentUser?.uid {
            try await removeQuickDestinationFromFirebase(destination.id, userId: userId)
        }
    }

    func getQuickDestination(by id: String) -> QuickDestination? {
        return quickDestinations.first { $0.id == id }
    }

    func getQuickDestinations(by category: QuickDestinationCategory) -> [QuickDestination] {
        return quickDestinations.filter { $0.category == category }
    }
    
    func isAtMaxCapacity() -> Bool {
        return quickDestinations.count >= maxDestinations
    }

    func reorderDestinations(_ destinations: [QuickDestination]) {
        guard let owner, owner == Auth.auth().currentUser?.uid,
              Set(destinations.map(\.id)) == Set(quickDestinations.map(\.id)) else { return }
        quickDestinations = destinations
        saveLocalQuickDestinations()

        let batch = db.batch()
        let collection = db.collection("users").document(owner).collection("quickDestinations")
        for (index, stop) in destinations.enumerated() {
            batch.updateData(["position":index], forDocument:collection.document(stop.id))
        }
        batch.commit { [weak self] error in
            if error != nil { Task { @MainActor in self?.syncNow() } }
        }
    }

    // MARK: - Private Methods

    private func loadLocalQuickDestinations() {
        if let data = userDefaults.data(forKey: quickDestinationsKey),
            let decoded = try? JSONDecoder().decode([QuickDestination].self, from: data)
        {
            quickDestinations = decoded
        }
    }

    private func saveLocalQuickDestinations() {
        if let encoded = try? JSONEncoder().encode(quickDestinations) {
            userDefaults.set(encoded, forKey: quickDestinationsKey)
        }
    }

    private nonisolated static func precedes(_ left: QueryDocumentSnapshot, _ right: QueryDocumentSnapshot) -> Bool {
        let a = left.data()["position"] as? Int ?? Int.max
        let b = right.data()["position"] as? Int ?? Int.max
        return a == b ? left.documentID < right.documentID : a < b
    }

    private func syncWithFirebase() {
        guard let userId = Auth.auth().currentUser?.uid else { return }

        // Listen for real-time updates
        listener = db.collection("users").document(userId).collection("quickDestinations")
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self, self.owner == userId, let snapshot = snapshot else {
                    print(
                        "Error fetching quick destinations: \(error?.localizedDescription ?? "Unknown error")"
                    )
                    return
                }

                // Update local quick destinations from Firebase
                var newQuickDestinations: [QuickDestination] = []
                for document in snapshot.documents.sorted(by: Self.precedes) {
                    let data = document.data()
                    if let destination = self.quickDestinationFromFirebaseData(
                        data, id: document.documentID)
                    {
                        newQuickDestinations.append(destination)
                    }
                }

                // A confirmed empty server result also clears stops deleted on another device.
                if !snapshot.metadata.isFromCache || !newQuickDestinations.isEmpty {
                    self.quickDestinations = newQuickDestinations
                    self.saveLocalQuickDestinations()
                    self.lastSyncDate = Date()
                }
            }
    }
    
    func syncNow() {
        Task {
            await performManualSync()
        }
    }
    
    private func performManualSync() async {
        guard let userId = Auth.auth().currentUser?.uid else { return }
        
        isSyncing = true
        defer { isSyncing = false }
        
        do {
            // Fetch from Firebase
            let snapshot = try await db.collection("users").document(userId).collection("quickDestinations").getDocuments()
            
            var newQuickDestinations: [QuickDestination] = []
            for document in snapshot.documents.sorted(by: Self.precedes) {
                let data = document.data()
                if let destination = quickDestinationFromFirebaseData(data, id: document.documentID) {
                    newQuickDestinations.append(destination)
                }
            }
            
            guard owner == userId, Auth.auth().currentUser?.uid == userId else { return }
            if !snapshot.metadata.isFromCache || !newQuickDestinations.isEmpty {
                quickDestinations = newQuickDestinations
                saveLocalQuickDestinations()
            }
            
            lastSyncDate = Date()
        } catch {
            print("Manual sync failed: \(error.localizedDescription)")
        }
    }

    private func quickDestinationFromFirebaseData(_ data: [String: Any], id: String)
        -> QuickDestination?
    {
        guard let title = data["title"] as? String,
            let subtitle = data["subtitle"] as? String,
            let latitude = data["latitude"] as? Double,
            let longitude = data["longitude"] as? Double,
            let icon = data["icon"] as? String,
            let colorHex = data["colorHex"] as? String,
            let categoryRaw = data["category"] as? String,
            let category = QuickDestinationCategory(rawValue: categoryRaw)
        else {
            return nil
        }

        return QuickDestination(
            id: id,
            title: title,
            subtitle: subtitle,
            latitude: latitude,
            longitude: longitude,
            icon: icon,
            colorHex: colorHex,
            category: category
        )
    }

    private func saveQuickDestinationToFirebase(_ destination: QuickDestination, userId: String)
        async throws
    {
        try await db.collection("users").document(userId).collection("quickDestinations")
            .document(destination.id).setData([
                "title": destination.title,
                "position": quickDestinations.firstIndex(where: { $0.id == destination.id }) ?? 0,
                "subtitle": destination.subtitle,
                "latitude": destination.latitude,
                "longitude": destination.longitude,
                "icon": destination.icon,
                "colorHex": destination.colorHex,
                "category": destination.category.rawValue,
            ])
    }

    private func removeQuickDestinationFromFirebase(_ destinationId: String, userId: String)
        async throws
    {
        try await db.collection("users").document(userId).collection("quickDestinations")
            .document(destinationId).delete()
    }

}

// MARK: - Errors

enum QuickDestinationError: Error, LocalizedError {
    case maxDestinationsReached
    case destinationNotFound
    case invalidCoordinates
    case firebaseError

    var errorDescription: String? {
        switch self {
        case .maxDestinationsReached:
            return "Maximum of 4 quick destinations allowed"
        case .destinationNotFound:
            return "Quick destination not found"
        case .invalidCoordinates:
            return "Invalid coordinates provided"
        case .firebaseError:
            return "Failed to sync with cloud storage"
        }
    }
}
