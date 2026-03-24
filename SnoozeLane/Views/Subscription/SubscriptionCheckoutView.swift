//
//  SubscriptionCheckoutView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import StoreKit
import SwiftUI

struct SubscriptionCheckoutView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var selectedPlan: SubscriptionPlan = .monthly
    @State private var accessCode: String = ""
    @State private var showingAccessCodeField = false
    @State private var isValidatingCode = false
    @State private var codeValidationMessage = ""
    @State private var isProcessing = false
    @State private var showCheckoutError = false
    @State private var checkoutErrorMessage: String?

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

                        Text("Subscribe for $3.99/month or enter a premium access code below")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top)

                    // Access Code Section (coupon / premium access code)
                    VStack(spacing: 12) {
                        Button(action: {
                            showingAccessCodeField.toggle()
                        }) {
                            HStack {
                                Image(systemName: "key.fill")
                                    .foregroundColor(.blue)
                                Text("Have a Premium Access Code?")
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                Spacer()
                                Image(
                                    systemName: showingAccessCodeField
                                        ? "chevron.up" : "chevron.down"
                                )
                                .foregroundColor(.gray)
                            }
                            .padding()
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(12)
                        }

                        if showingAccessCodeField {
                            VStack(spacing: 12) {
                                Text("Enter code (e.g. SNOOZE-XXXXXXXX)")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.7))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                TextField("Enter access code", text: $accessCode)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                    .autocapitalization(.allCharacters)
                                    .disableAutocorrection(true)

                                if !codeValidationMessage.isEmpty {
                                    Text(codeValidationMessage)
                                        .font(.caption)
                                        .foregroundColor(isValidatingCode ? .blue : .green)
                                }

                                Button(action: validateAccessCode) {
                                    HStack {
                                        if isValidatingCode {
                                            ProgressView()
                                                .progressViewStyle(
                                                    CircularProgressViewStyle(tint: .white)
                                                )
                                                .scaleEffect(0.8)
                                        }
                                        Text("Validate Code")
                                    }
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(accessCode.isEmpty ? Color.gray : Color.blue)
                                    .cornerRadius(12)
                                }
                                .disabled(accessCode.isEmpty || isValidatingCode)
                            }
                            .padding()
                            .background(Color.white.opacity(0.05))
                            .cornerRadius(12)
                        }
                    }

                    // Subscription Plans
                    VStack(spacing: 16) {
                        Text("Subscription Plans")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        // Monthly Plan
                        SubscriptionPlanCard(
                            plan: .monthly,
                            isSelected: selectedPlan == .monthly,
                            onSelect: { selectedPlan = .monthly }
                        )

                        // Annual Plan (Best Value)
                        SubscriptionPlanCard(
                            plan: .annual,
                            isSelected: selectedPlan == .annual,
                            onSelect: { selectedPlan = .annual }
                        )
                    }

                    // Premium Benefits
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Premium Benefits")
                            .font(.headline)
                            .foregroundColor(.white)

                        PremiumBenefitRow(
                            icon: "infinity",
                            title: "Unlimited Trips",
                            description: "No more waiting - take as many trips as you need"
                        )

                        PremiumBenefitRow(
                            icon: "bolt.fill",
                            title: "Priority Support",
                            description: "Get help faster when you need it"
                        )

                        PremiumBenefitRow(
                            icon: "star.fill",
                            title: "Premium Features",
                            description: "Access to upcoming premium-only features"
                        )

                        PremiumBenefitRow(
                            icon: "checkmark.circle.fill",
                            title: "No Ads",
                            description: "Enjoy an ad-free experience"
                        )
                    }
                    .padding()
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(12)

                    // Continue Button
                    Button(action: proceedWithSubscription) {
                        HStack {
                            if isProcessing {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .black))
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "crown.fill")
                                    .foregroundColor(.black)
                            }
                            Text(isProcessing ? "Processing..." : "Continue")
                                .foregroundColor(.black)
                        }
                        .font(.headline)
                        .fontWeight(.semibold)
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
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.black.opacity(0.2), lineWidth: 1)
                        )
                    }
                    .disabled(isProcessing)

                    // Terms and Privacy
                    VStack(spacing: 8) {
                        Text("By continuing, you agree to our Terms of Service and Privacy Policy")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                            .multilineTextAlignment(.center)

                        HStack(spacing: 16) {
                            Button("Terms") {
                                // Open terms
                            }
                            .font(.caption)
                            .foregroundColor(.blue)

                            Button("Privacy") {
                                // Open privacy policy
                            }
                            .font(.caption)
                            .foregroundColor(.blue)
                        }
                    }
                }
                .padding()
            }
            .opalBackground()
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
            .alert(
                "Payment Successful! 🎉", isPresented: $subscriptionManager.showPaymentSuccessAlert
            ) {
                Button("Great!") {
                    subscriptionManager.showPaymentSuccessAlert = false
                    dismiss()
                }
            } message: {
                Text(
                    "Your subscription is now active! You have unlimited access to all premium features."
                )
            }
            .alert("Payment Cancelled", isPresented: $subscriptionManager.showPaymentCancelAlert) {
                Button("OK") {
                    subscriptionManager.showPaymentCancelAlert = false
                }
            } message: {
                Text("Your payment was cancelled. You can try again anytime.")
            }
            .alert("Checkout Error", isPresented: $showCheckoutError) {
                Button("OK") {
                    showCheckoutError = false
                    checkoutErrorMessage = nil
                    subscriptionManager.errorMessage = nil
                }
            } message: {
                Text(checkoutErrorMessage ?? "Something went wrong. Please try again.")
            }
        }
    }

    private func validateAccessCode() {
        guard !accessCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            codeValidationMessage = "Please enter an access code"
            return
        }

        isValidatingCode = true
        codeValidationMessage = "Validating access code..."

        let trimmedCode = accessCode.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()

        Task {
            do {
                let isValid = try await subscriptionManager.validatePremiumAccessCode(trimmedCode)

                await MainActor.run {
                    isValidatingCode = false

                    if isValid {
                        codeValidationMessage = "✅ Premium access granted! Proceeding..."

                        // Small delay for UX
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            grantPremiumAccess(code: trimmedCode)
                        }
                    } else {
                        codeValidationMessage = "❌ Invalid access code. Please try again."
                    }
                }
            } catch {
                await MainActor.run {
                    isValidatingCode = false

                    if let subscriptionError = error as? SubscriptionError {
                        switch subscriptionError {
                        case .accessCodeAlreadyUsed:
                            codeValidationMessage = "❌ This access code has already been used."
                        case .accessCodeExpired:
                            codeValidationMessage = "❌ This access code has expired."
                        case .invalidAccessCode:
                            codeValidationMessage = "❌ Invalid access code. Please try again."
                        default:
                            codeValidationMessage =
                                "❌ Error validating access code. Please try again."
                        }
                    } else {
                        codeValidationMessage = "❌ Error validating access code. Please try again."
                    }
                }
            }
        }
    }

    private func grantPremiumAccess(code: String) {
        isProcessing = true

        Task {
            // Grant premium access using the subscription manager
            await subscriptionManager.grantPremiumAccess(code: code)

            await MainActor.run {
                isProcessing = false
                dismiss()
            }
        }
    }

    private func proceedWithSubscription() {
        isProcessing = true
        showCheckoutError = false
        checkoutErrorMessage = nil
        subscriptionManager.errorMessage = nil

        Task {
            await subscriptionManager.purchaseSubscription(plan: selectedPlan)

            await MainActor.run {
                isProcessing = false
                if let error = subscriptionManager.errorMessage {
                    checkoutErrorMessage = error
                    showCheckoutError = true
                } else {
                    dismiss()
                }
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
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(plan.displayName)
                            .font(.headline)
                            .foregroundColor(.white)

                        if plan == .annual {
                            Text("BEST VALUE")
                                .font(.caption)
                                .fontWeight(.bold)
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.green)
                                .cornerRadius(4)
                        }

                        Spacer()
                    }

                    HStack(alignment: .bottom, spacing: 4) {
                        Text(plan.priceFormatted)
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Text("/\(plan == .monthly ? "month" : "year")")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.7))
                    }

                    if let savings = plan.savings {
                        Text(savings)
                            .font(.caption)
                            .foregroundColor(.green)
                    }

                    Text(plan.description)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(isSelected ? .green : .gray)
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(isSelected ? 0.15 : 0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? Color.green : Color.clear, lineWidth: 2)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Premium Benefit Row
struct PremiumBenefitRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(.yellow)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.white)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
            }

            Spacer()
        }
    }
}

#Preview {
    SubscriptionCheckoutView()
}
