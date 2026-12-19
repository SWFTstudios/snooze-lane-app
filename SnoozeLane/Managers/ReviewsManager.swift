import Foundation
import FirebaseFirestore
import FirebaseAuth
import Combine

class ReviewsManager: ObservableObject {
    @Published var reviews: [Review] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let db = Firestore.firestore()
    private var listenerRegistration: ListenerRegistration?
    
    init(moderating: Bool = false) {
        if moderating, Auth.auth().currentUser != nil {
            startListening()
        }
    }
    
    deinit {
        stopListening()
    }
    
    // MARK: - Public Methods
    
    /// Submit a new review to Firebase
    @MainActor
    func submitReview(reviewText: String, rating: Int) async -> Bool {
        print("🔥 ReviewsManager.submitReview() called")
        print("🔥 reviewText: '\(reviewText)'")
        print("🔥 rating: \(rating)")
        
        guard let user = Auth.auth().currentUser else {
            print("❌ No authenticated user found")
            await MainActor.run {
                self.errorMessage = "User not authenticated"
            }
            return false
        }
        
        print("✅ User authenticated: \(user.uid)")
        print("✅ User phone: \(user.phoneNumber ?? "Unknown")")
        
        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
            print("🔥 Set isLoading = true")
        }
        
        do {
            print("🔥 Creating Review object...")
            let review = Review(
                userId: user.uid,
                userPhoneNumber: user.phoneNumber ?? "Unknown",
                reviewText: reviewText,
                rating: rating,
                deviceInfo: UIDevice.current.model,
                iOSVersion: UIDevice.current.systemVersion,
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
            )
            
            print("🔥 Review object created: \(review)")
            print("🔥 Attempting to add document to Firestore...")
            
            try await db.collection("Reviews").document().setData(Firestore.Encoder().encode(review))
            
            print("✅ Document successfully added to Firestore!")
            
            await MainActor.run {
                self.isLoading = false
                print("🔥 Set isLoading = false")
                print("✅ Review submitted successfully")
            }
            
            return true
            
        } catch {
            print("❌ Error adding document to Firestore: \(error)")
            print("❌ Error details: \(error.localizedDescription)")
            
            await MainActor.run {
                self.isLoading = false
                self.errorMessage = "Failed to submit review: \(error.localizedDescription)"
                print("🔥 Set isLoading = false")
                print("❌ Review submission failed: \(error.localizedDescription)")
            }
            return false
        }
    }
    
    /// Fetch all reviews (admin function)
    func fetchAllReviews() async {
        await MainActor.run {
            self.isLoading = true
            self.errorMessage = nil
        }
        
        do {
            let snapshot = try await db.collection("Reviews")
                .order(by: "timestamp", descending: true)
                .getDocuments()
            
            let fetchedReviews = snapshot.documents.compactMap { document -> Review? in
                try? document.data(as: Review.self)
            }
            
            await MainActor.run {
                self.reviews = fetchedReviews
                self.isLoading = false
                print("✅ Fetched \(fetchedReviews.count) reviews")
            }
            
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.errorMessage = "Failed to fetch reviews: \(error.localizedDescription)"
                print("❌ Failed to fetch reviews: \(error.localizedDescription)")
            }
        }
    }
    
    /// Update review status (admin function)
    func updateReviewStatus(reviewId: String, newStatus: Review.ReviewStatus) async -> Bool {
        do {
            try await db.collection("Reviews").document(reviewId).updateData([
                "status": newStatus.rawValue
            ])
            
            // Refresh the reviews list
            await fetchAllReviews()
            
            print("✅ Review status updated to \(newStatus.rawValue)")
            return true
            
        } catch {
            print("❌ Failed to update review status: \(error.localizedDescription)")
            return false
        }
    }
    
    /// Delete a review (admin function)
    func deleteReview(reviewId: String) async -> Bool {
        do {
            try await db.collection("Reviews").document(reviewId).delete()
            
            // Refresh the reviews list
            await fetchAllReviews()
            
            print("✅ Review deleted successfully")
            return true
            
        } catch {
            print("❌ Failed to delete review: \(error.localizedDescription)")
            return false
        }
    }
    
    /// Export reviews as formatted text
    func exportReviewsAsText() -> String {
        var exportText = """
        SNOOZE LANE - REVIEWS EXPORT
        Generated on: \(Date().formatted(date: .complete, time: .complete))
        Total Reviews: \(reviews.count)
        
        ========================================
        
        """
        
        for (index, review) in reviews.enumerated() {
            exportText += """
            REVIEW #\(index + 1)
            ========================================
            ID: \(review.id ?? "Unknown")
            User: \(review.userPhoneNumber)
            Rating: \(review.ratingStars)
            Status: \(review.status.displayName)
            Date: \(review.formattedDate)
            Device: \(review.deviceInfo)
            iOS Version: \(review.iOSVersion)
            App Version: \(review.appVersion)
            
            Review Text:
            \(review.reviewText)
            
            ========================================
            
            """
        }
        
        return exportText
    }
    
    // MARK: - Private Methods
    
    private func startListening() {
        guard Auth.auth().currentUser != nil else { return }
        
        listenerRegistration = db.collection("Reviews")
            .order(by: "timestamp", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                
                if let error = error {
                    print("❌ Reviews listener error: \(error.localizedDescription)")
                    return
                }
                
                guard let snapshot = snapshot else { return }
                
                let fetchedReviews = snapshot.documents.compactMap { document -> Review? in
                    try? document.data(as: Review.self)
                }
                
                DispatchQueue.main.async {
                    self.reviews = fetchedReviews
                    print("✅ Reviews updated: \(fetchedReviews.count) reviews")
                }
            }
    }
    
    private func stopListening() {
        listenerRegistration?.remove()
        listenerRegistration = nil
    }
}
