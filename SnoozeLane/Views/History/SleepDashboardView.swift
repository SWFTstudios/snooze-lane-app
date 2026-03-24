//
//  SleepDashboardView.swift
//  SnoozeLane
//
//  Opal-inspired Sleep Dashboard with beautiful visualizations
//

import HealthKit
import SwiftUI
import UIKit

struct SleepDashboardView: View {
    @StateObject private var tripHistoryManager = TripHistoryManager.shared
    @StateObject private var healthManager = HealthManager()
    @StateObject private var preferencesManager = UserPreferencesManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var dashboardData: [DashboardDayData] = []
    @State private var graphData: [GraphDataPoint] = []
    @State private var lifetimeStats: LifetimeStatistics = .empty
    @State private var isLoading = true
    @State private var selectedTimeRange: DashboardTimeRange = .week
    @State private var showingHealthPermissionSheet = false
    @State private var animateCards = false

    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                backgroundGradient

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        // Header Section
                        headerSection

                        // Time Range Selector
                        TimeRangePillSelector(
                            selectedRange: $selectedTimeRange,
                            onSelectionChanged: { _ in
                                loadDashboardData()
                            }
                        )
                        .padding(.horizontal)

                        if isLoading {
                            loadingView
                        } else if !healthManager.isAuthorized
                            || !preferencesManager.healthKitEnabled
                        {
                            healthPermissionCard
                        } else if dashboardData.isEmpty {
                            noDataView
                        } else {
                            // Main Dashboard Content
                            dashboardContent
                        }
                    }
                    .padding(.vertical, 20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(content: {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                }

                ToolbarItem(placement: .principal) {
                    Text("Sleep Analytics")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    healthKitStatusBadge
                }
            })
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showingHealthPermissionSheet) {
            HealthKitAuthorizationView(
                healthManager: healthManager,
                isPresented: $showingHealthPermissionSheet
            )
        }
        .onAppear {
            // Only load data if HealthKit is enabled
            if preferencesManager.healthKitEnabled {
                loadDashboardData()
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.3)) {
                animateCards = true
            }
        }
        .onChange(of: healthManager.isAuthorized) { _, newValue in
            // Only reload if HealthKit sync is enabled
            if newValue && preferencesManager.healthKitEnabled {
                loadDashboardData()
            }
        }
        .onChange(of: preferencesManager.healthKitEnabled) { _, newValue in
            if newValue {
                // User manually re-enabled HealthKit sync - load data
                loadDashboardData()
            } else {
                // Clear data when HealthKit is disabled
                dashboardData = []
                lifetimeStats = .empty
                graphData = []
            }
        }
    }

    // MARK: - Background

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.08, green: 0.09, blue: 0.12),
                Color(red: 0.05, green: 0.06, blue: 0.09),
                Color(red: 0.03, green: 0.04, blue: 0.06),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    // MARK: - Header Section

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greetingText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))

                    Text("Your Sleep Summary")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)
                }

                Spacer()
            }
        }
        .padding(.horizontal, 20)
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good Morning"
        case 12..<17: return "Good Afternoon"
        case 17..<21: return "Good Evening"
        default: return "Good Night"
        }
    }

    // MARK: - HealthKit Status Badge

    private var healthKitStatusBadge: some View {
        Button {
            // If sync is disabled, open Settings
            if !preferencesManager.healthKitEnabled {
                if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settingsURL)
                }
            } else {
                // HealthKit sync is enabled - always show permission sheet to re-request if needed
                showingHealthPermissionSheet = true
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(
                        (healthManager.isAuthorized && preferencesManager.healthKitEnabled)
                            ? Color.green : Color.orange
                    )
                    .frame(width: 8, height: 8)

                Image(
                    systemName: (healthManager.isAuthorized && preferencesManager.healthKitEnabled)
                        ? "heart.fill" : "heart"
                )
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(
                    (healthManager.isAuthorized && preferencesManager.healthKitEnabled)
                        ? .green : .orange)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.1))
            .clipShape(Capsule())
        }
    }

    // MARK: - Loading View

    private var loadingView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 4)
                    .frame(width: 60, height: 60)

                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .frame(width: 60, height: 60)
                    .rotationEffect(.degrees(-90))
                    .animation(
                        .linear(duration: 1).repeatForever(autoreverses: false), value: isLoading)
            }

            Text("Loading sleep data...")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }

    // MARK: - Health Permission Card

    private var healthPermissionCard: some View {
        VStack(spacing: 24) {
            // Animated icon
            ZStack {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Color.red.opacity(0.15 - Double(i) * 0.04))
                        .frame(width: 100 + CGFloat(i * 30), height: 100 + CGFloat(i * 30))
                        .blur(radius: CGFloat(5 + i * 5))
                }

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.red, Color.pink],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 80, height: 80)
                    .shadow(color: Color.red.opacity(0.4), radius: 15)

                Image(systemName: "heart.text.square")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(.white)
            }

            VStack(spacing: 12) {
                Text("Connect to Health")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)

                Text(
                    preferencesManager.healthKitEnabled
                        ? "HealthKit sync is enabled. Please authorize access to view your sleep data."
                        : "HealthKit sync is disabled. Go to Settings to enable HealthKit sync and authorize access to view your sleep data."
                )
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            }

            Button {
                if preferencesManager.healthKitEnabled {
                    // HealthKit sync is enabled, show permission sheet
                    showingHealthPermissionSheet = true
                } else {
                    // HealthKit sync is disabled, open Settings app
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsURL)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: preferencesManager.healthKitEnabled ? "heart.fill" : "gear")
                    Text(
                        preferencesManager.healthKitEnabled
                            ? "Enable Health Data" : "Go to Settings")
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: preferencesManager.healthKitEnabled
                            ? [Color.red, Color.pink] : [Color.orange, Color.orange.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(14)
                .shadow(
                    color: (preferencesManager.healthKitEnabled ? Color.red : Color.orange).opacity(
                        0.4), radius: 10, y: 5)
            }
        }
        .padding(32)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
    }

    // MARK: - No Data View

    private var noDataView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.15))
                    .frame(width: 100, height: 100)
                    .blur(radius: 20)

                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            VStack(spacing: 8) {
                Text("No Sleep Data Yet")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)

                Text(
                    "Start tracking your sleep with Apple Health or a compatible device to see your patterns here."
                )
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.06))
        )
        .padding(.horizontal, 20)
    }

    // MARK: - Dashboard Content

    private var dashboardContent: some View {
        VStack(spacing: 20) {
            // Hero Stats Cards (2x1 layout)
            HStack(spacing: 12) {
                // Sleep Hours Card
                HeroStatCard(
                    title: "Sleep",
                    value: lifetimeStats.formattedAverageSleep,
                    subtitle: "Daily Average",
                    icon: "bed.double.fill",
                    gradientColors: [
                        Color(red: 0.29, green: 0.56, blue: 0.89),
                        Color(red: 0.53, green: 0.81, blue: 0.92),
                    ]
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)

                // Awake Time Card
                HeroStatCard(
                    title: "Awake",
                    value: formatAwakeTime(lifetimeStats.averageAwakeHours),
                    subtitle: "Daily Average",
                    icon: "sun.max.fill",
                    gradientColors: [
                        Color(red: 1.0, green: 0.42, blue: 0.42),
                        Color(red: 1.0, green: 0.63, blue: 0.48),
                    ]
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
            }
            .padding(.horizontal, 20)

            // Statistics Grid (2x2)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                CompactStatCard(
                    title: "Quality",
                    value: lifetimeStats.qualityDescription,
                    icon: "star.fill",
                    iconColor: qualityColor(for: lifetimeStats.averageQualityScore)
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
                .animation(.easeOut(duration: 0.5).delay(0.1), value: animateCards)

                CompactStatCard(
                    title: "Consistency",
                    value: "\(Int(lifetimeStats.sleepConsistencyScore * 100))%",
                    icon: "chart.line.uptrend.xyaxis",
                    iconColor: .green
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
                .animation(.easeOut(duration: 0.5).delay(0.15), value: animateCards)

                CompactStatCard(
                    title: "Best Night",
                    value: lifetimeStats.formattedBestNight,
                    icon: "moon.stars.fill",
                    iconColor: .purple
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
                .animation(.easeOut(duration: 0.5).delay(0.2), value: animateCards)

                CompactStatCard(
                    title: "Days Tracked",
                    value: "\(lifetimeStats.totalDaysTracked)",
                    icon: "calendar",
                    iconColor: .cyan
                )
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
                .animation(.easeOut(duration: 0.5).delay(0.25), value: animateCards)
            }
            .padding(.horizontal, 20)

            // Sleep Streak Card (if applicable)
            if lifetimeStats.currentStreak > 0 {
                streakCard
                    .padding(.horizontal, 20)
            }

            // Sleep Pattern Graph
            SleepAwakeGraphView(
                dataPoints: graphData,
                timeRange: selectedTimeRange,
                showAwakeTime: true
            )
            .padding(.horizontal, 20)
            .opacity(animateCards ? 1 : 0)
            .offset(y: animateCards ? 0 : 20)
            .animation(.easeOut(duration: 0.5).delay(0.3), value: animateCards)

            // Insights Section
            insightsSection
                .padding(.horizontal, 20)

            // Spacer for bottom padding
            Spacer(minLength: 40)
        }
    }

    // MARK: - Streak Card

    private var streakCard: some View {
        HStack(spacing: 16) {
            // Flame icon with glow
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.2))
                    .frame(width: 56, height: 56)
                    .blur(radius: 10)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.orange, .red],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: "flame.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("\(lifetimeStats.currentStreak)")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    Text("Day Streak")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                }

                Text("7+ hours of sleep per night")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.white.opacity(0.5))
            }

            Spacer()

            // Best streak badge
            if lifetimeStats.longestStreak > lifetimeStats.currentStreak {
                VStack(spacing: 2) {
                    Text("Best")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))

                    Text("\(lifetimeStats.longestStreak)")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            LinearGradient(
                                colors: [Color.orange.opacity(0.3), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
        )
    }

    // MARK: - Insights Section

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Insights")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)

            VStack(spacing: 12) {
                InsightRow(
                    icon: "lightbulb.fill",
                    iconColor: .yellow,
                    title: "Sleep Pattern",
                    description: generateSleepInsight()
                )

                InsightRow(
                    icon: "star.fill",
                    iconColor: .purple,
                    title: "Quality Trend",
                    description: generateQualityInsight()
                )

                if !tripHistoryManager.cloudTrips.isEmpty {
                    InsightRow(
                        icon: "car.fill",
                        iconColor: .orange,
                        title: "Travel Impact",
                        description: generateTravelInsight()
                    )
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.06))
        )
    }

    // MARK: - Data Loading

    private func loadDashboardData() {
        isLoading = true
        healthManager.refreshAuthorizationStatus()

        // Only load data if HealthKit is enabled
        guard preferencesManager.healthKitEnabled else {
            DispatchQueue.main.async {
                self.dashboardData = []
                self.lifetimeStats = .empty
                self.graphData = []
                self.isLoading = false
            }
            return
        }

        healthManager.fetchDashboardData(
            for: selectedTimeRange,
            tripData: tripHistoryManager.cloudTrips
        ) { data in
            DispatchQueue.main.async {
                self.dashboardData = data
                self.lifetimeStats = self.healthManager.calculateLifetimeStatistics(from: data)
                self.graphData = self.healthManager.createGraphDataPoints(
                    from: data, for: self.selectedTimeRange)
                self.isLoading = false
            }
        }
    }

    // MARK: - Helper Methods

    private func formatAwakeTime(_ hours: Double) -> String {
        let h = Int(hours)
        let m = Int((hours - Double(h)) * 60)
        return "\(h)h \(m)m"
    }

    private func qualityColor(for score: Int) -> Color {
        switch score {
        case 80...100: return .green
        case 60..<80: return .blue
        case 40..<60: return .yellow
        default: return .red
        }
    }

    private func generateSleepInsight() -> String {
        guard !dashboardData.isEmpty else {
            return "Start tracking to receive personalized insights."
        }

        let avg = lifetimeStats.averageSleepHours
        if avg < 6.5 {
            return
                "Your average sleep is below the recommended 7-9 hours. Try to prioritize rest for better health."
        } else if avg > 9.0 {
            return "You're getting plenty of sleep! Your rest patterns support excellent recovery."
        } else {
            return "Great job! Your sleep duration is within the healthy range of 7-9 hours."
        }
    }

    private func generateQualityInsight() -> String {
        let score = lifetimeStats.averageQualityScore
        if score >= 80 {
            return "Excellent sleep quality! Keep maintaining your current habits."
        } else if score >= 60 {
            return "Good quality. Consider consistent bedtimes to improve further."
        } else {
            return "Try reducing screen time before bed to improve sleep quality."
        }
    }

    private func generateTravelInsight() -> String {
        let tripsWithLowSleep = dashboardData.filter { $0.sleepHours < 7.0 && $0.tripCount > 0 }
        let totalTripDays = dashboardData.filter { $0.tripCount > 0 }

        guard !totalTripDays.isEmpty else {
            return "No recent trips recorded."
        }

        let lowSleepRatio = Double(tripsWithLowSleep.count) / Double(totalTripDays.count)

        if lowSleepRatio > 0.5 {
            return "Travel days often affect your sleep. Use rest features during trips."
        } else {
            return "Your trips are well-balanced with sleep. Keep it up!"
        }
    }
}

// MARK: - Insight Row

private struct InsightRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.2))
                    .frame(width: 36, height: 36)

                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(iconColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)

                Text(description)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(.white.opacity(0.6))
                    .lineSpacing(3)
            }

            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.04))
        )
    }
}

// MARK: - Preview

#Preview {
    SleepDashboardView()
}
