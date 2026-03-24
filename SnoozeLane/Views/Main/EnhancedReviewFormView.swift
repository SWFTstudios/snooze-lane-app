import SwiftUI
import Firebase

struct EnhancedReviewFormView: View {
    @Binding var reviewText: String
    @Binding var isSubmitting: Bool
    let onDismiss: () -> Void
    @Environment(\.dismiss) private var dismiss
    
    @StateObject private var reviewsManager = ReviewsManager()
    @State private var selectedRating: Int = 5
    @State private var showSuccessAlert = false
    @State private var showErrorAlert = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 50))
                        .foregroundColor(.yellow)
                    
                    Text("Write a Review")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    Text("Share your thoughts about SnoozeLane. Your feedback helps us improve!")
                        .font(.body)
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                
                // Rating Selection
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your Rating")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal)
                    
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { rating in
                            Button(action: {
                                selectedRating = rating
                            }) {
                                Image(systemName: rating <= selectedRating ? "star.fill" : "star")
                                    .font(.title2)
                                    .foregroundColor(rating <= selectedRating ? .yellow : .gray)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal)
                }
                
                // Review Text Field
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your Review")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal)
                    
                    TextEditor(text: $reviewText)
                        .frame(minHeight: 120)
                        .padding(12)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.blue.opacity(0.5), lineWidth: 2)
                        )
                        .foregroundColor(.black)
                        .padding(.horizontal)
                }
                
                // Submit Button
                Button(action: {
                    print("🔵 Submit button tapped!")
                    submitReview()
                }) {
                    HStack {
                        if isSubmitting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "paperplane.fill")
                        }
                        Text(isSubmitting ? "Sending..." : "Submit Review")
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(canSave ? Color.orange : Color.gray)
                    .cornerRadius(12)
                }
                .disabled(!canSave)
                .padding(.horizontal)
                .onChange(of: isSubmitting) { newValue in
                    print("🔄 isSubmitting changed to: \(newValue)")
                }
                .onChange(of: showSuccessAlert) { newValue in
                    print("🔄 showSuccessAlert changed to: \(newValue)")
                }
                .onChange(of: showErrorAlert) { newValue in
                    print("🔄 showErrorAlert changed to: \(newValue)")
                }
                
                Spacer()
            }
            .padding(.top, 20)
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .alert("Review Submitted!", isPresented: $showSuccessAlert) {
                Button("OK") {
                    dismiss()
                    onDismiss()
                }
            } message: {
                Text("Thank you for your feedback! Your review has been submitted successfully.")
            }
            .alert("Submission Failed", isPresented: $showErrorAlert) {
                Button("OK") { }
            } message: {
                Text(reviewsManager.errorMessage ?? "An unknown error occurred. Please try again.")
            }
        }
    }
    
    private var canSave: Bool {
        !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSubmitting
    }
    
    private func submitReview() {
        print("🔵 submitReview() called")
        print("🔵 reviewText: '\(reviewText)'")
        print("🔵 selectedRating: \(selectedRating)")
        print("🔵 canSave: \(canSave)")
        
        guard !reviewText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { 
            print("❌ Review text is empty, returning early")
            return 
        }
        
        print("✅ Starting review submission...")
        isSubmitting = true
        
        Task {
            print("🔄 Task started for review submission")
            let success = await reviewsManager.submitReview(
                reviewText: reviewText.trimmingCharacters(in: .whitespacesAndNewlines),
                rating: selectedRating
            )
            
            print("🔄 Review submission completed with success: \(success)")
            
            await MainActor.run {
                print("🔄 MainActor.run executing")
                isSubmitting = false
                print("🔄 isSubmitting set to false")
                
                if success {
                    print("✅ Showing success alert")
                    showSuccessAlert = true
                } else {
                    print("❌ Showing error alert")
                    showErrorAlert = true
                }
                print("🔄 Alert state - showSuccessAlert: \(showSuccessAlert), showErrorAlert: \(showErrorAlert)")
            }
        }
        
        print("🔄 submitReview() function completed")
    }
}
