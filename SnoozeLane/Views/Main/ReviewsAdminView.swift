import SwiftUI
import Firebase

struct ReviewsAdminView: View {
    @StateObject private var reviewsManager = ReviewsManager(moderating: true)
    @State private var selectedStatusFilter: Review.ReviewStatus? = nil
    @State private var searchText = ""
    @State private var showingExportSheet = false
    @State private var exportText = ""
    
    var filteredReviews: [Review] {
        var reviews = reviewsManager.reviews
        
        // Apply status filter
        if let statusFilter = selectedStatusFilter {
            reviews = reviews.filter { $0.status == statusFilter }
        }
        
        // Apply search filter
        if !searchText.isEmpty {
            reviews = reviews.filter { review in
                review.reviewText.localizedCaseInsensitiveContains(searchText) ||
                review.userPhoneNumber.localizedCaseInsensitiveContains(searchText) ||
                review.deviceInfo.localizedCaseInsensitiveContains(searchText)
            }
        }
        
        return reviews
    }
    
    var body: some View {
        NavigationStack {
            VStack {
                if reviewsManager.isLoading {
                    ProgressView("Loading Reviews...")
                        .padding()
                } else if let errorMessage = reviewsManager.errorMessage {
                    Text("Error: \(errorMessage)")
                        .foregroundColor(.red)
                        .padding()
                } else {
                    List {
                        Section("Filters") {
                            Picker("Status", selection: $selectedStatusFilter) {
                                Text("All").tag(nil as Review.ReviewStatus?)
                                ForEach(Review.ReviewStatus.allCases, id: \.self) { status in
                                    Text(status.displayName).tag(status as Review.ReviewStatus?)
                                }
                            }
                            .pickerStyle(.segmented)
                            
                            TextField("Search reviews...", text: $searchText)
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                        
                        Section("Reviews (\(filteredReviews.count))") {
                            if filteredReviews.isEmpty {
                                ContentUnavailableView("No matching reviews", systemImage: "line.3.horizontal.decrease.circle", description: Text("Try a different status or search term."))
                                    .foregroundColor(.gray)
                            } else {
                                ForEach(filteredReviews) { review in
                                    ReviewRow(review: review, reviewsManager: reviewsManager)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Reviews Admin")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Refresh") {
                        Task {
                            await reviewsManager.fetchAllReviews()
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Export") {
                        exportText = reviewsManager.exportReviewsAsText()
                        showingExportSheet = true
                    }
                }
            }
            .onAppear {
                Task {
                    await reviewsManager.fetchAllReviews()
                }
            }
            .sheet(isPresented: $showingExportSheet) {
                ShareSheet(activityItems: [exportText])
            }
        }
    }
}

struct ReviewRow: View {
    let review: Review
    @ObservedObject var reviewsManager: ReviewsManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(review.userPhoneNumber)
                    .font(.headline)
                Spacer()
                Text(review.ratingStars)
            }
            Text(review.reviewText)
                .font(.body)
            Text("Status: \(review.status.displayName) | \(review.formattedDate)")
                .font(.caption)
                .foregroundColor(.gray)
            Text("Device: \(review.deviceInfo) (iOS \(review.iOSVersion), App \(review.appVersion))")
                .font(.caption2)
                .foregroundColor(.gray)
            
            HStack {
                Menu("Update Status") {
                    ForEach(Review.ReviewStatus.allCases, id: \.self) { status in
                        Button(status.displayName) {
                            Task {
                                if let id = review.id {
                                    _ = await reviewsManager.updateReviewStatus(reviewId: id, newStatus: status)
                                }
                            }
                        }
                    }
                }
                Button("Delete", role: .destructive) {
                    Task {
                        if let id = review.id {
                            _ = await reviewsManager.deleteReview(reviewId: id)
                        }
                    }
                }
            }
            .font(.caption)
        }
        .padding(.vertical, 4)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let activityVC = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        return activityVC
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
