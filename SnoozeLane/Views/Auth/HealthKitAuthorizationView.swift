//
//  HealthKitAuthorizationView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 10/7/25.
//

import HealthKit
import SwiftUI

struct HealthKitAuthorizationView: View {
    @ObservedObject var healthManager: HealthManager
    @Binding var isPresented: Bool
    @State private var showSimulatorWarning = false
    @State private var isRequesting = false

    var isRunningOnSimulator: Bool {
        #if targetEnvironment(simulator)
            return true
        #else
            return false
        #endif
    }

    var body: some View {
        NavigationView {
            ScrollView {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 16) {
                    Image(systemName: "heart.text.square")
                        .font(.system(size: 60))
                        .foregroundColor(.red)

                    Text("Enable Health Data")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    Text(
                            "SnoozeLane uses your sleep data to provide personalized insights and track your rest patterns."
                    )
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                }
                    .padding(.top, 20)

                    // Benefits - focused on sleep
                VStack(alignment: .leading, spacing: 12) {
                    HealthBenefitRow(
                        icon: "moon.zzz.fill",
                        title: "Sleep Analysis",
                        description: "Track deep, REM, and light sleep stages"
                    )

                    HealthBenefitRow(
                            icon: "bed.double.fill",
                            title: "Sleep Duration",
                            description: "Monitor your total sleep time each night"
                    )

                    HealthBenefitRow(
                        icon: "chart.line.uptrend.xyaxis",
                        title: "Trend Analysis",
                            description: "Identify patterns in your sleep over weeks and months"
                        )

                        HealthBenefitRow(
                            icon: "star.fill",
                            title: "Sleep Quality",
                            description: "Get personalized sleep quality scores and insights"
                    )
                }
                .padding(.horizontal)

                // Simulator Warning
                if isRunningOnSimulator {
                    VStack(spacing: 8) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Running on Simulator")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(.orange)
                        }
                        Text(
                                "HealthKit has limited functionality in simulators. Use a real device to access actual sleep data."
                        )
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    }
                    .padding()
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }

                    // HealthKit Not Available Warning
                    if !healthManager.isHealthKitAvailable && !isRunningOnSimulator {
                        VStack(spacing: 8) {
                            HStack {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.red)
                                Text("HealthKit Not Available")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.red)
                            }
                            Text(
                                "This device does not support HealthKit. Sleep tracking features require an iPhone with the Health app."
                            )
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        }
                        .padding()
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }

                    Spacer(minLength: 20)

                // Authorization Status
                VStack(spacing: 16) {
                    // Always show "Access Required" when the view is shown, even if previously authorized
                    // This ensures users re-grant access when sync is re-enabled
                    if healthManager.isHealthKitAvailable {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Health Data Access Required")
                                .font(.headline)
                                .foregroundColor(.orange)
                        }
                        .padding()
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(12)
                    }

                    // Action Button - Always show "Enable Health Data" to force re-authorization
                    Button(action: {
                            requestPermission()
                        }) {
                            HStack {
                                if isRequesting {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        } else {
                                    Image(systemName: "heart.fill")
                                }
                                Text("Enable Health Data")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.red)
                        .cornerRadius(12)
                    }
                        .disabled(isRequesting || !healthManager.isHealthKitAvailable)

                    // Manual refresh button for cases where auto-detection doesn't work
                        if !healthManager.isAuthorized && healthManager.isHealthKitAvailable {
                        Button(action: {
                            healthManager.refreshAuthorizationStatus()

                                // If authorized after refresh, dismiss after a short delay
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                    if healthManager.isAuthorized {
                                    isPresented = false
                                }
                            }
                        }) {
                            HStack {
                                Image(systemName: "arrow.clockwise")
                                    Text("Refresh Status")
                            }
                            .font(.subheadline)
                            .foregroundColor(.blue)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(12)
                        }
                    }
                }
                .padding(.horizontal)

                // Privacy Note
                VStack(spacing: 8) {
                    Text("Privacy & Security")
                        .font(.headline)
                        .foregroundColor(.secondary)

                    Text(
                            "Your health data stays on your device and is never shared with third parties. We only use this data to provide you with personalized sleep insights."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                }
                .padding(.horizontal)
                    .padding(.bottom, 20)
                }
                .padding()
            }
            .navigationTitle("Health Access")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // Reset authorization status when view appears to force re-authorization
                healthManager.resetAuthorizationStatus()
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if isRunningOnSimulator || !healthManager.isHealthKitAvailable {
                        Button("Skip") {
                            isPresented = false
                        }
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(healthManager.isAuthorized ? "Done" : "Maybe Later") {
                        isPresented = false
                    }
                }
            }
            .alert("HealthKit Not Available", isPresented: $showSimulatorWarning) {
                Button("OK") {
                    showSimulatorWarning = false
                }
                Button("Skip for Now") {
                    isPresented = false
                }
            } message: {
                Text(
                    "HealthKit is not fully functional in the iOS Simulator. To test real HealthKit integration, please run the app on a physical iPhone with sleep data in the Health app."
                )
            }
        }
    }
    
    private func requestPermission() {
        if isRunningOnSimulator {
            showSimulatorWarning = true
            return
        }
        
        guard healthManager.isHealthKitAvailable else { return }
        
        isRequesting = true
        
        healthManager.requestHealthPermission { success in
            isRequesting = false
            
            // Refresh the authorization status after a delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                healthManager.refreshAuthorizationStatus()
                
                // If authorized now, dismiss the view
                if healthManager.isAuthorized {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        isPresented = false
                    }
                }
            }
        }
    }
}

struct HealthBenefitRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.red)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
    }
}

#Preview {
        HealthKitAuthorizationView(
            healthManager: HealthManager(),
            isPresented: .constant(true)
        )
}
