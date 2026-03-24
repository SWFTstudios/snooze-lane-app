//
//  TripLimitView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import FirebaseAuth
import SwiftUI

struct TripLimitView: View {
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var showingUpgrade = false
    @State private var timeUntilReset: TimeInterval = 0
    @State private var timer: Timer?

    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            // Icon
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: 60))
                .foregroundColor(.orange)

            // Title
            Text("Trip Limit Reached")
                .font(.title)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)

            // Message
            VStack(spacing: 12) {
                if let tripInfo = subscriptionManager.tripLimitInfo {
                    Text(tripInfo.message)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)

                    if let resetDate = tripInfo.nextResetDate {
                        VStack(spacing: 8) {
                            Text("Next free trip at midnight")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Text(formatTimeRemaining(timeUntilReset))
                                .font(.headline)
                                .fontWeight(.semibold)
                                .foregroundColor(.blue)
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                    } else {
                        VStack(spacing: 8) {
                            Text("You've used today's free trip")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Text("Next free trip at midnight")
                                .font(.headline)
                                .fontWeight(.semibold)
                                .foregroundColor(.orange)
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                    }
                }
            }

            // Options
            VStack(spacing: 16) {
                // Upgrade Button
                Button(action: { showingUpgrade = true }) {
                    HStack {
                        Image(systemName: "crown.fill")
                        Text("Upgrade to Premium")
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(
                        LinearGradient(
                            colors: [.yellow, .orange],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
                }

                // Wait Option
                Button(action: onDismiss) {
                    Text("Wait until midnight for next free trip")
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                }
            }

            // Premium Benefits Preview
            VStack(alignment: .leading, spacing: 12) {
                Text("With Premium:")
                    .font(.headline)
                    .fontWeight(.semibold)

                HStack {
                    Image(systemName: "infinity")
                        .foregroundColor(.yellow)
                    Text("Unlimited trips")
                        .font(.subheadline)
                }

                HStack {
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.yellow)
                    Text("No waiting")
                        .font(.subheadline)
                }

                HStack {
                    Image(systemName: "star.fill")
                        .foregroundColor(.yellow)
                    Text("Premium features")
                        .font(.subheadline)
                }
            }
            .padding()
            .background(Color.yellow.opacity(0.1))
            .cornerRadius(12)
        }
        .padding(24)
        .onAppear {
            startTimer()
            loadSubscriptionData()
        }
        .onDisappear {
            timer?.invalidate()
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionCheckoutView()
        }
    }

    private func loadSubscriptionData() {
        Task {
            subscriptionManager.loadSubscription()
            updateTimeRemaining()
        }
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            updateTimeRemaining()
        }
    }

    private func updateTimeRemaining() {
        guard let tripInfo = subscriptionManager.tripLimitInfo,
            let resetDate = tripInfo.nextResetDate
        else {
            timeUntilReset = 0
            return
        }

        timeUntilReset = resetDate.timeIntervalSinceNow
        if timeUntilReset <= 0 {
            timeUntilReset = 0
            timer?.invalidate()
            loadSubscriptionData()  // Refresh subscription data
        }
    }

    private func formatTimeRemaining(_ timeInterval: TimeInterval) -> String {
        let hours = Int(timeInterval) / 3600
        let minutes = Int(timeInterval) % 3600 / 60
        let seconds = Int(timeInterval) % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
}

#Preview {
    TripLimitView(onDismiss: {})
}
