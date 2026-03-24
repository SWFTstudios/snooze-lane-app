//
//  SubscriptionUpgradeView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import FirebaseAuth
import SwiftUI

struct SubscriptionUpgradeView: View {
    @StateObject private var subscriptionManager = SubscriptionManager()
    @Environment(\.dismiss) private var dismiss
    @State private var isUpgrading = false

    var body: some View {
        NavigationView {
            ZStack {
                // Opal dark background
                OpalBackgroundView(showGlow: true)

                ScrollView {
                    VStack(spacing: 24) {
                        // Header
                        VStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color("MainOrange").opacity(0.2),
                                                Color("MainOrange").opacity(0.1),
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 100, height: 100)

                                Image(systemName: "crown.fill")
                                    .font(.system(size: 50))
                                    .foregroundColor(Color("MainOrange"))
                            }

                            Text("Upgrade to Premium")
                                .font(.largeTitle)
                                .fontWeight(.bold)
                                .foregroundColor(.white)

                            Text("Unlock unlimited trips and premium features")
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 20)

                        // Current Status
                        if let tripInfo = subscriptionManager.tripLimitInfo {
                            VStack(spacing: 12) {
                                Text("Current Plan")
                                    .font(.headline)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)

                                HStack {
                                    Image(
                                        systemName: subscriptionManager.currentSubscription?
                                            .subscriptionType != .free ? "crown.fill" : "clock"
                                    )
                                    .foregroundColor(Color("MainOrange"))

                                    Text(tripInfo.message)
                                        .font(.subheadline)
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(
                                            LinearGradient(
                                                colors: [
                                                    Color.white.opacity(0.08),
                                                    Color.white.opacity(0.04),
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(
                                                    LinearGradient(
                                                        colors: [
                                                            Color("MainOrange").opacity(0.6),
                                                            Color("MainOrange").opacity(0.3),
                                                        ],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    ),
                                                    lineWidth: 1
                                                )
                                        )
                                )
                            }
                        }

                        // Premium Benefits
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Premium Benefits")
                                .font(.headline)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)

                            VStack(spacing: 12) {
                                BenefitRow(
                                    icon: "infinity",
                                    title: "Unlimited Trips",
                                    description: "Make as many trips as you need"
                                )

                                BenefitRow(
                                    icon: "bolt.fill",
                                    title: "Priority Support",
                                    description: "Get help faster when you need it"
                                )

                                BenefitRow(
                                    icon: "star.fill",
                                    title: "Premium Features",
                                    description: "Access to upcoming premium-only features"
                                )

                                BenefitRow(
                                    icon: "checkmark.circle.fill",
                                    title: "No Ads",
                                    description: "Enjoy an ad-free experience"
                                )
                            }
                        }

                        // Pricing
                        VStack(spacing: 16) {
                            Text("One-Time Purchase")
                                .font(.headline)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)

                            HStack {
                                Text("$4.99")
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Lifetime Access")
                                        .font(.headline)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)

                                    Text("No recurring charges")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.7))
                                }

                                Spacer()
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color("MainOrange").opacity(0.2),
                                                Color("MainOrange").opacity(0.1),
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color("MainOrange"), lineWidth: 2)
                                    )
                            )
                        }

                        // Upgrade Button
                        VStack(spacing: 12) {
                            Button(action: upgradeToPremium) {
                                HStack {
                                    if isUpgrading {
                                        ProgressView()
                                            .progressViewStyle(
                                                CircularProgressViewStyle(tint: .white)
                                            )
                                            .scaleEffect(0.8)
                                    } else {
                                        Image(systemName: "crown.fill")
                                    }

                                    Text(isUpgrading ? "Upgrading..." : "Upgrade to Premium")
                                        .fontWeight(.semibold)
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color("MainOrange"), Color("MainOrange").opacity(0.8),
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(12)
                                .shadow(
                                    color: Color("MainOrange").opacity(0.3), radius: 8, x: 0, y: 4)
                            }
                            .disabled(
                                isUpgrading
                                    || subscriptionManager.currentSubscription?.subscriptionType
                                        != .free
                            )

                            if subscriptionManager.currentSubscription?.subscriptionType != .free {
                                Text("You already have Premium access! 🎉")
                                    .font(.caption)
                                    .foregroundColor(Color("MainOrange"))
                                    .fontWeight(.medium)
                            }
                        }

                        // Terms
                        Text(
                            "Payment will be charged to your Apple ID account. Purchase is final and cannot be refunded."
                        )
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                        Spacer(minLength: 20)
                    }
                    .padding()
                }
            }
            .navigationTitle("Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
            .preferredColorScheme(.dark)
        }
        .onAppear {
            Task {
                subscriptionManager.loadSubscription()
            }
        }
    }

    private func upgradeToPremium() {
        isUpgrading = true

        Task {
            // Default to commuter monthly plan
            await subscriptionManager.upgradeToCommuter(plan: .monthly)
            isUpgrading = false

            if subscriptionManager.errorMessage == nil {
                dismiss()
            }
        }
    }
}

struct BenefitRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color("MainOrange").opacity(0.2))
                    .frame(width: 40, height: 40)

                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(Color("MainOrange"))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
            }

            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color("MainOrange").opacity(0.2), lineWidth: 1)
                )
        )
    }
}

#Preview {
    SubscriptionUpgradeView()
}
