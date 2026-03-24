//
//  StoreKitSubscriptionView.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import StoreKit
import SwiftUI

struct StoreKitSubscriptionView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var subscriptionManager = SubscriptionManager.shared
    @StateObject private var storeKitManager = StoreKitManager.shared
    @State private var selectedPlan: SubscriptionPlan = .monthly
    @State private var showingTerms = false
    @State private var showingPrivacy = false
    @State private var showingRestoreAlert = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    VStack(spacing: 16) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.yellow)

                        Text("Choose Your Plan")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Text("Unlock unlimited trips and premium features")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top)

                    // Subscription Plans
                    VStack(spacing: 16) {
                        ForEach(SubscriptionPlan.allCases, id: \.self) { plan in
                            SubscriptionPlanCard(
                                plan: plan,
                                isSelected: selectedPlan == plan,
                                onSelect: { selectedPlan = plan }
                            )
                        }
                    }

                    // Purchase Button
                    Button(action: purchaseSubscription) {
                        HStack {
                            if subscriptionManager.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            }

                            Text(
                                subscriptionManager.isLoading
                                    ? "Processing..." : "Start Subscription"
                            )
                            .font(.headline)
                            .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(
                                colors: [Color.orange, Color("MainOrange")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                    }
                    .disabled(subscriptionManager.isLoading)

                    // Restore Purchases Button
                    Button(action: restorePurchases) {
                        Text("Restore Purchases")
                            .font(.subheadline)
                            .foregroundColor(.blue)
                            .underline()
                    }
                    .disabled(subscriptionManager.isLoading)

                    // Legal Links
                    VStack(spacing: 8) {
                        HStack(spacing: 20) {
                            Button("Terms of Service") {
                                showingTerms = true
                            }
                            .font(.caption)
                            .foregroundColor(.blue)

                            Button("Privacy Policy") {
                                showingPrivacy = true
                            }
                            .font(.caption)
                            .foregroundColor(.blue)
                        }

                        Text(
                            "Subscriptions auto-renew unless cancelled at least 24 hours before the end of the current period. Manage subscriptions in your Apple ID settings."
                        )
                        .font(.caption2)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    }
                    .padding(.top)

                    Spacer(minLength: 20)
                }
                .padding()
            }
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Cancel") {
                    dismiss()
                }
                .foregroundColor(.white)
            )
            .alert("Purchase Successful", isPresented: $subscriptionManager.showPaymentSuccessAlert)
            {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text("Your subscription has been activated successfully!")
            }
            .alert("Purchase Cancelled", isPresented: $subscriptionManager.showPaymentCancelAlert) {
                Button("OK") {}
            } message: {
                Text("Your purchase was cancelled.")
            }
            .alert("Restore Successful", isPresented: $showingRestoreAlert) {
                Button("OK") {}
            } message: {
                Text("Your purchases have been restored successfully!")
            }
            .sheet(isPresented: $showingTerms) {
                TermsOfServiceView()
            }
            .sheet(isPresented: $showingPrivacy) {
                PrivacyPolicyView()
            }
        }
        .onAppear {
            Task {
                await storeKitManager.loadProducts()
            }
        }
    }

    private func purchaseSubscription() {
        Task {
            await subscriptionManager.purchaseSubscription(plan: selectedPlan)
        }
    }

    private func restorePurchases() {
        Task {
            await subscriptionManager.restorePurchases()
            await MainActor.run {
                showingRestoreAlert = true
            }
        }
    }
}

// MARK: - Subscription Plan Card

struct SubscriptionPlanCard: View {
    let plan: SubscriptionPlan
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.displayName)
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Text(plan.description)
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(plan.priceFormatted)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        if let savings = plan.savings {
                            Text(savings)
                                .font(.caption)
                                .foregroundColor(.green)
                        }
                    }
                }

                // Features
                VStack(alignment: .leading, spacing: 4) {
                    FeatureRow(
                        icon: "checkmark.circle.fill", text: "30 trips per month", color: .green)
                    FeatureRow(
                        icon: "checkmark.circle.fill", text: "Priority support", color: .green)
                    FeatureRow(
                        icon: "checkmark.circle.fill", text: "Advanced analytics", color: .green)
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.blue.opacity(0.2) : Color.white.opacity(0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(
                                isSelected ? Color.blue : Color.white.opacity(0.2),
                                lineWidth: isSelected ? 2 : 1)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Feature Row

struct FeatureRow: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(color)

            Text(text)
                .font(.caption)
                .foregroundColor(.white)

            Spacer()
        }
    }
}

// MARK: - Terms of Service View

struct TermsOfServiceView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Terms of Service")
                        .font(.title)
                        .fontWeight(.bold)
                        .padding(.bottom)

                    Group {
                        Text("1. Subscription Terms")
                            .font(.headline)
                            .fontWeight(.semibold)

                        Text("By subscribing to SnoozeLane, you agree to the following terms:")

                        Text(
                            "• Subscriptions automatically renew unless cancelled at least 24 hours before the end of the current period"
                        )
                        Text(
                            "• Your account will be charged for renewal within 24 hours prior to the end of the current period"
                        )
                        Text(
                            "• You can manage and cancel your subscriptions by going to your Apple ID Account Settings after purchase"
                        )

                        Text("2. Usage Rights")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .padding(.top)

                        Text("• Commuter Plan: 30 trips per month")
                        Text("• Work Warrior Plan: Unlimited trips")
                        Text("• Light Pack: 20 trips (one-time purchase)")

                        Text("3. Refund Policy")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .padding(.top)

                        Text(
                            "Refunds are handled through Apple's standard refund process. Contact Apple Support for refund requests."
                        )
                    }
                    .font(.body)

                    Spacer()
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                }
            )
        }
    }
}

// MARK: - Privacy Policy View

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Privacy Policy")
                        .font(.title)
                        .fontWeight(.bold)
                        .padding(.bottom)

                    Group {
                        Text("1. Information We Collect")
                            .font(.headline)
                            .fontWeight(.semibold)

                        Text("We collect the following information:")
                        Text("• Trip data (start/end locations, duration, distance)")
                        Text("• Subscription status and purchase history")
                        Text("• Device information for app functionality")

                        Text("2. How We Use Your Information")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .padding(.top)

                        Text("• To provide trip tracking and alarm services")
                        Text("• To manage your subscription")
                        Text("• To improve app functionality")

                        Text("3. Data Security")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .padding(.top)

                        Text(
                            "Your data is encrypted and stored securely using Firebase. We do not share your personal information with third parties."
                        )

                        Text("4. Contact Us")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .padding(.top)

                        Text("For privacy questions, contact us at privacy@snoozelane.com")
                    }
                    .font(.body)

                    Spacer()
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                }
            )
        }
    }
}

#Preview {
    StoreKitSubscriptionView()
}
