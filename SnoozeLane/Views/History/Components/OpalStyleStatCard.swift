//
//  OpalStyleStatCard.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 1/1/26.
//

import SwiftUI

// MARK: - Opal Style Stat Card
struct OpalStyleStatCard: View {
    let title: String
    let value: String
    let subtitle: String?
    let icon: String
    let iconColor: Color
    let progress: Double?
    let progressLabel: String?
    
    init(
        title: String,
        value: String,
        subtitle: String? = nil,
        icon: String,
        iconColor: Color,
        progress: Double? = nil,
        progressLabel: String? = nil
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.icon = icon
        self.iconColor = iconColor
        self.progress = progress
        self.progressLabel = progressLabel
    }
    
    var body: some View {
        VStack(spacing: 12) {
            // Glowing Icon
            ZStack {
                // Outer glow
                Circle()
                    .fill(iconColor.opacity(0.3))
                    .frame(width: 60, height: 60)
                    .blur(radius: 10)
                
                // Inner circle
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [iconColor.opacity(0.8), iconColor.opacity(0.4)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                
                // Icon
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
            }
            .padding(.top, 8)
            
            // Value
            Text(value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            
            // Title
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(iconColor)
                .tracking(1.5)
            
            // Progress indicator (if provided)
            if let progress = progress, let progressLabel = progressLabel {
                VStack(spacing: 6) {
                    // Progress bar background
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            // Background track
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.white.opacity(0.1))
                                .frame(height: 6)
                            
                            // Progress fill
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        colors: [iconColor, iconColor.opacity(0.6)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geometry.size.width * min(1.0, max(0, progress)), height: 6)
                        }
                    }
                    .frame(height: 6)
                    
                    // Progress label
                    HStack {
                        Image(systemName: progressIconForProgress(progress))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.6))
                        
                        Text(progressLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            } else if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
    
    private func progressIconForProgress(_ progress: Double) -> String {
        if progress >= 0.8 {
            return "checkmark.circle.fill"
        } else if progress >= 0.5 {
            return "circle.lefthalf.filled"
        } else {
            return "circle"
        }
    }
}

// MARK: - Compact Stat Card (for 2x2 grid)
struct CompactStatCard: View {
    let title: String
    let value: String
    let icon: String
    let iconColor: Color
    
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                // Small glowing icon
                ZStack {
                    Circle()
                        .fill(iconColor.opacity(0.25))
                        .frame(width: 36, height: 36)
                        .blur(radius: 6)
                    
                    Circle()
                        .fill(iconColor.opacity(0.5))
                        .frame(width: 28, height: 28)
                    
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                }
                
                Spacer()
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }
}

// MARK: - Large Hero Stat Card
struct HeroStatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let gradientColors: [Color]
    
    var body: some View {
        VStack(spacing: 16) {
            // Animated glow effect
            ZStack {
                // Multiple glow layers for depth
                ForEach(0..<3) { i in
                    Circle()
                        .fill(gradientColors[0].opacity(0.2 - Double(i) * 0.05))
                        .frame(width: 80 + CGFloat(i * 20), height: 80 + CGFloat(i * 20))
                        .blur(radius: CGFloat(10 + i * 5))
                }
                
                // Icon circle
                Circle()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 64, height: 64)
                    .shadow(color: gradientColors[0].opacity(0.5), radius: 10)
                
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
            }
            
            // Large value display
            Text(value)
                .font(.system(size: 48, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            
            // Title with glow effect
            Text(title.uppercased())
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(gradientColors[0])
                .tracking(2)
            
            // Subtitle
            Text(subtitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(
                            LinearGradient(
                                colors: [gradientColors[0].opacity(0.3), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
        )
    }
}

// MARK: - Preview
#Preview {
    ScrollView {
        VStack(spacing: 16) {
            // Hero Card
            HeroStatCard(
                title: "Sleep Streak",
                value: "42",
                subtitle: "Days with 7+ hours",
                icon: "flame.fill",
                gradientColors: [.orange, .red]
            )
            
            // Grid of compact cards
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                CompactStatCard(
                    title: "Avg Sleep",
                    value: "7h 23m",
                    icon: "bed.double.fill",
                    iconColor: .blue
                )
                
                CompactStatCard(
                    title: "Quality",
                    value: "Good",
                    icon: "star.fill",
                    iconColor: .yellow
                )
                
                CompactStatCard(
                    title: "Best Night",
                    value: "9h 12m",
                    icon: "moon.stars.fill",
                    iconColor: .purple
                )
                
                CompactStatCard(
                    title: "Consistency",
                    value: "85%",
                    icon: "chart.line.uptrend.xyaxis",
                    iconColor: .green
                )
            }
            
            // Full stat card with progress
            OpalStyleStatCard(
                title: "Focus Hours",
                value: "597",
                icon: "hourglass",
                iconColor: .purple,
                progress: 0.605,
                progressLabel: "605/1,000 hours"
            )
        }
        .padding()
    }
    .background(Color(white: 0.1))
}

