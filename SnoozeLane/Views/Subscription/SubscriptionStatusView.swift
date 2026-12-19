//
//  SubscriptionStatusView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import FirebaseAuth
import SwiftUI

struct SubscriptionStatusView: View {
  @EnvironmentObject private var subscriptionManager: SubscriptionManager
  @State private var showingUpgrade = false

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "ticket").foregroundStyle(Color.laneAccent)
      VStack(alignment: .leading, spacing: 3) {
        Text(subscriptionManager.tripLimitInfo?.message ?? "Checking trips…").font(
          .subheadline.bold())
        if subscriptionManager.tripLimitInfo?.nextResetDate != nil {
          Text("Resets at midnight").font(.caption).foregroundStyle(.secondary)
        }
      }
      Spacer()
      Button("Upgrade") { showingUpgrade = true }
        .font(.subheadline.bold()).frame(minHeight: 44)
    }
    .padding(.horizontal, 8).opalCard(cornerRadius: 20, padding: 8)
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
  @EnvironmentObject private var subscriptionManager: SubscriptionManager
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
