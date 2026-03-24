//
//  SubscriptionStatusView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import FirebaseAuth
import SwiftUI

struct SubscriptionStatusView: View {
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var showingUpgrade = false

    var body: some View {
        HStack(spacing: 12) {
            // Status Icon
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
                    .frame(width: 32, height: 32)

                Image(
                    systemName: subscriptionManager.currentSubscription?.subscriptionType != .free
                        ? "crown.fill" : "clock.fill"
                )
                .foregroundColor(Color("MainOrange"))
                .font(.system(size: 16, weight: .semibold))
            }

            // Status Text
            VStack(alignment: .leading, spacing: 3) {
                if let tripInfo = subscriptionManager.tripLimitInfo {
                    Text(tripInfo.message)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)

                    if let resetDate = tripInfo.nextResetDate,
                        subscriptionManager.currentSubscription!.subscriptionType == .free
                    {
                        Text("Next free trip at midnight")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color("MainOrange").opacity(0.8))
                    }
                } else {
                    Text("Loading...")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                }
            }

            Spacer()

            // Upgrade Button (only show for free users)
            if subscriptionManager.currentSubscription?.subscriptionType == .free {
                Button(action: { showingUpgrade = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Upgrade")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        LinearGradient(
                            colors: [
                                Color("MainOrange"),
                                Color("MainOrange").opacity(0.8),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(10)
                    .shadow(color: Color("MainOrange").opacity(0.3), radius: 4, x: 0, y: 2)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.08))
                .background(
                    .ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: 16)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color("GlowOrange").opacity(0.6),
                            Color("MainOrange").opacity(0.3),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        )
        .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
        .shadow(color: Color("MainOrange").opacity(0.15), radius: 4, x: 0, y: 2)
        .onAppear {
            Task {
                subscriptionManager.loadSubscription()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .subscriptionUpdated)) { _ in
            Task {
                subscriptionManager.loadSubscription()
            }
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionCheckoutView()
        }
    }
}

struct CompactSubscriptionStatusView: View {
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var showingUpgrade = false

    var body: some View {
        Button(action: { showingUpgrade = true }) {
            HStack(spacing: 6) {
                Image(
                    systemName: subscriptionManager.currentSubscription?.subscriptionType != .free
                        ? "crown.fill" : "clock"
                )
                .foregroundColor(
                    subscriptionManager.currentSubscription?.subscriptionType != .free
                        ? .yellow : .blue
                )
                .font(.caption)

                if let tripInfo = subscriptionManager.tripLimitInfo {
                    Text(tripInfo.remainingTrips == Int.max ? "∞" : "\(tripInfo.remainingTrips)")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.systemGray6))
            )
        }
        .onAppear {
            Task {
                subscriptionManager.loadSubscription()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .subscriptionUpdated)) { _ in
            Task {
                subscriptionManager.loadSubscription()
            }
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionCheckoutView()
        }
    }
}

#Preview("Full Status") {
    VStack {
        SubscriptionStatusView()
        Spacer()
    }
    .padding()
}

#Preview("Compact Status") {
    VStack {
        CompactSubscriptionStatusView()
        Spacer()
    }
    .padding()
}
