//
//  SleepAwakeGraphView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 1/1/26.
//

import SwiftUI

struct SleepAwakeGraphView: View {
    let dataPoints: [GraphDataPoint]
    let timeRange: DashboardTimeRange
    let showAwakeTime: Bool
    
    @State private var selectedPoint: GraphDataPoint?
    @State private var animationProgress: CGFloat = 0
    
    private var responsiveChartHeight: CGFloat {
        switch timeRange {
        case .day, .week:
            return 200
        case .month:
            return 220
        case .year, .lifetime:
            return 240
        }
    }
    
    private let sleepGradient = LinearGradient(
        colors: [
            Color(red: 0.29, green: 0.56, blue: 0.89), // #4A90E2
            Color(red: 0.53, green: 0.81, blue: 0.92)  // #87CEEB
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    
    private let awakeGradient = LinearGradient(
        colors: [
            Color(red: 1.0, green: 0.42, blue: 0.42),  // #FF6B6B
            Color(red: 1.0, green: 0.63, blue: 0.48)   // #FFA07A
        ],
        startPoint: .top,
        endPoint: .bottom
    )
    
    init(dataPoints: [GraphDataPoint], timeRange: DashboardTimeRange, showAwakeTime: Bool = true) {
        self.dataPoints = dataPoints
        self.timeRange = timeRange
        self.showAwakeTime = showAwakeTime
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Sleep Patterns")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                
                Spacer()
                
                // Legend
                HStack(spacing: 16) {
                    LegendItem(color: Color(red: 0.29, green: 0.56, blue: 0.89), label: "Sleep")
                    if showAwakeTime {
                        LegendItem(color: Color(red: 1.0, green: 0.42, blue: 0.42), label: "Awake")
                    }
                }
            }
            
            // Graph
            GeometryReader { geometry in
                chartContent(geometry: geometry)
            }
            .frame(height: responsiveChartHeight)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) {
                animationProgress = 1
            }
        }
        .onChange(of: dataPoints.count) { _, _ in
            animationProgress = 0
            withAnimation(.easeOut(duration: 0.8)) {
                animationProgress = 1
            }
        }
    }
    
    private func chartSpacing(for width: CGFloat) -> CGFloat {
        let availableWidth = width - 40 // Account for y-axis labels
        let barCount = CGFloat(max(1, dataPoints.count))
        
        // Calculate optimal bar width based on time range and available space
        let optimalBarWidth: CGFloat = {
            switch timeRange {
            case .day:
                return min(12, availableWidth / max(barCount, 1) * 0.6) // Smaller bars for hourly data
            case .week:
                return min(20, availableWidth / max(barCount, 1) * 0.7) // Standard bars for daily data
            case .month:
                return min(16, availableWidth / max(barCount, 1) * 0.65) // Slightly smaller for 30 days
            case .year:
                return min(8, availableWidth / max(barCount, 1) * 0.5) // Smaller bars for monthly data
            case .lifetime:
                return min(6, availableWidth / max(barCount, 1) * 0.4) // Very small bars for many months
            }
        }()
        
        let totalBarWidth = optimalBarWidth * barCount
        let spacing = barCount > 1 ? (availableWidth - totalBarWidth) / (barCount - 1) : 0
        return max(2, min(spacing, 12)) // Minimum 2px, maximum 12px spacing
    }
    
    private func barWidth(for width: CGFloat) -> CGFloat {
        let barCount = CGFloat(max(1, dataPoints.count))
        let availableWidth = width - 40
        
        switch timeRange {
        case .day:
            return min(12, availableWidth / max(barCount, 1) * 0.6)
        case .week:
            return min(20, availableWidth / max(barCount, 1) * 0.7)
        case .month:
            return min(16, availableWidth / max(barCount, 1) * 0.65)
        case .year:
            return min(8, availableWidth / max(barCount, 1) * 0.5)
        case .lifetime:
            return min(6, availableWidth / max(barCount, 1) * 0.4)
        }
    }
    
    @ViewBuilder
    private func chartContent(geometry: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            // Y-axis grid lines
            yAxisGrid
            
            // Chart area - scrollable when needed
            chartArea(geometry: geometry)
            
            // Selected point tooltip
            if let selected = selectedPoint {
                TooltipView(point: selected, showAwake: showAwakeTime)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
    
    private var yAxisGrid: some View {
        VStack(spacing: 0) {
            ForEach([12, 9, 6, 3, 0], id: \.self) { hours in
                HStack {
                    Text("\(hours)h")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.white.opacity(0.4))
                        .frame(width: 24, alignment: .trailing)
                    
                    Rectangle()
                        .fill(Color.white.opacity(0.1))
                        .frame(height: 1)
                }
                if hours > 0 {
                    Spacer()
                }
            }
        }
        .padding(.leading, 4)
    }
    
    @ViewBuilder
    private func chartArea(geometry: GeometryProxy) -> some View {
        let barW = barWidth(for: geometry.size.width)
        let spacing = chartSpacing(for: geometry.size.width)
        let totalWidth = (barW * CGFloat(dataPoints.count)) + (spacing * CGFloat(max(0, dataPoints.count - 1))) + 40
        let needsScroll = totalWidth > geometry.size.width
        let maxHeight = geometry.size.height - 40
        
        if needsScroll {
            ScrollView(.horizontal, showsIndicators: false) {
                chartBars(barWidth: barW, spacing: spacing, maxHeight: maxHeight)
            }
        } else {
            chartBars(barWidth: barW, spacing: spacing, maxHeight: maxHeight)
        }
    }
    
    private func chartBars(barWidth: CGFloat, spacing: CGFloat, maxHeight: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(Array(dataPoints.enumerated()), id: \.element.id) { index, point in
                chartBar(for: point, barWidth: barWidth, maxHeight: maxHeight)
            }
        }
        .padding(.leading, 32)
        .padding(.trailing, 8)
    }
    
    private func barHeight(for value: Double, maxHeight: CGFloat) -> CGFloat {
        // Scale to max 12 hours
        let normalizedValue = min(1.0, value / 12.0)
        return CGFloat(normalizedValue) * maxHeight * animationProgress
    }
    
    @ViewBuilder
    private func chartBar(for point: GraphDataPoint, barWidth: CGFloat, maxHeight: CGFloat) -> some View {
        VStack(spacing: 4) {
            // Bars container
            ZStack(alignment: .bottom) {
                // Sleep bar
                SleepBar(
                    height: barHeight(for: point.sleepValue, maxHeight: maxHeight),
                    gradient: sleepGradient,
                    animationProgress: animationProgress,
                    width: barWidth
                )
                
                // Awake bar (overlay, slightly offset)
                if showAwakeTime && point.awakeValue > 0 {
                    AwakeBar(
                        height: barHeight(for: min(point.awakeValue, 16), maxHeight: maxHeight) * 0.3,
                        gradient: awakeGradient,
                        animationProgress: animationProgress,
                        width: barWidth * 0.5
                    )
                    .offset(x: 2)
                }
            }
            .frame(height: maxHeight)
            
            // Label
            Text(point.label)
                .font(.system(size: timeRange == .day ? 8 : 10, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .frame(height: 16)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: barWidth)
        .onTapGesture {
            withAnimation(.spring(response: 0.3)) {
                selectedPoint = selectedPoint?.id == point.id ? nil : point
            }
        }
    }
}

// MARK: - Sleep Bar
private struct SleepBar: View {
    let height: CGFloat
    let gradient: LinearGradient
    let animationProgress: CGFloat
    let width: CGFloat
    
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(gradient)
            .frame(width: max(4, width), height: max(0, height))
            .shadow(color: Color(red: 0.29, green: 0.56, blue: 0.89).opacity(0.4), radius: 4, y: 2)
    }
}

// MARK: - Awake Bar
private struct AwakeBar: View {
    let height: CGFloat
    let gradient: LinearGradient
    let animationProgress: CGFloat
    let width: CGFloat
    
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(gradient.opacity(0.7))
            .frame(width: max(2, width), height: max(0, height))
            .shadow(color: Color(red: 1.0, green: 0.42, blue: 0.42).opacity(0.3), radius: 3, y: 1)
    }
}

// MARK: - Legend Item
private struct LegendItem: View {
    let color: Color
    let label: String
    
    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
        }
    }
}

// MARK: - Tooltip View
private struct TooltipView: View {
    let point: GraphDataPoint
    let showAwake: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(point.label)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
            
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color(red: 0.29, green: 0.56, blue: 0.89))
                        .frame(width: 6, height: 6)
                    Text(formatHours(point.sleepValue))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                }
                
                if showAwake {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(red: 1.0, green: 0.42, blue: 0.42))
                            .frame(width: 6, height: 6)
                        Text(formatHours(point.awakeValue))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.8))
        )
        .position(x: 100, y: 40)
    }
    
    private func formatHours(_ hours: Double) -> String {
        let h = Int(hours)
        let m = Int((hours - Double(h)) * 60)
        return "\(h)h \(m)m"
    }
}

// MARK: - Area Chart Alternative
struct SleepAreaChartView: View {
    let dataPoints: [GraphDataPoint]
    
    @State private var animationProgress: CGFloat = 0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Weekly Sleep Trend")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
            
            GeometryReader { geometry in
                ZStack {
                    // Gradient area
                    Path { path in
                        guard dataPoints.count > 1 else { return }
                        
                        let stepX = geometry.size.width / CGFloat(dataPoints.count - 1)
                        let maxHeight = geometry.size.height
                        
                        path.move(to: CGPoint(x: 0, y: maxHeight))
                        
                        for (index, point) in dataPoints.enumerated() {
                            let x = stepX * CGFloat(index)
                            let normalizedY = min(1.0, point.sleepValue / 12.0) * animationProgress
                            let y = maxHeight - (normalizedY * maxHeight)
                            
                            if index == 0 {
                                path.addLine(to: CGPoint(x: x, y: y))
                            } else {
                                let prevX = stepX * CGFloat(index - 1)
                                let controlX = (prevX + x) / 2
                                path.addCurve(
                                    to: CGPoint(x: x, y: y),
                                    control1: CGPoint(x: controlX, y: path.currentPoint?.y ?? y),
                                    control2: CGPoint(x: controlX, y: y)
                                )
                            }
                        }
                        
                        path.addLine(to: CGPoint(x: geometry.size.width, y: maxHeight))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.29, green: 0.56, blue: 0.89).opacity(0.6),
                                Color(red: 0.29, green: 0.56, blue: 0.89).opacity(0.1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    
                    // Line on top
                    Path { path in
                        guard dataPoints.count > 1 else { return }
                        
                        let stepX = geometry.size.width / CGFloat(dataPoints.count - 1)
                        let maxHeight = geometry.size.height
                        
                        for (index, point) in dataPoints.enumerated() {
                            let x = stepX * CGFloat(index)
                            let normalizedY = min(1.0, point.sleepValue / 12.0) * animationProgress
                            let y = maxHeight - (normalizedY * maxHeight)
                            
                            if index == 0 {
                                path.move(to: CGPoint(x: x, y: y))
                            } else {
                                let prevX = stepX * CGFloat(index - 1)
                                let controlX = (prevX + x) / 2
                                path.addCurve(
                                    to: CGPoint(x: x, y: y),
                                    control1: CGPoint(x: controlX, y: path.currentPoint?.y ?? y),
                                    control2: CGPoint(x: controlX, y: y)
                                )
                            }
                        }
                    }
                    .stroke(
                        Color(red: 0.29, green: 0.56, blue: 0.89),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )
                    
                    // Data points
                    ForEach(Array(dataPoints.enumerated()), id: \.element.id) { index, point in
                        let stepX = geometry.size.width / CGFloat(max(1, dataPoints.count - 1))
                        let x = stepX * CGFloat(index)
                        let normalizedY = min(1.0, point.sleepValue / 12.0) * animationProgress
                        let y = geometry.size.height - (normalizedY * geometry.size.height)
                        
                        Circle()
                            .fill(Color.white)
                            .frame(width: 8, height: 8)
                            .shadow(color: Color(red: 0.29, green: 0.56, blue: 0.89), radius: 4)
                            .position(x: x, y: y)
                    }
                }
            }
            .frame(height: 160)
            
            // X-axis labels
            HStack {
                ForEach(dataPoints) { point in
                    Text(point.label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white.opacity(0.08))
        )
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) {
                animationProgress = 1
            }
        }
    }
}

// MARK: - Preview
#Preview {
    ScrollView {
        VStack(spacing: 24) {
            SleepAwakeGraphView(
                dataPoints: [
                    GraphDataPoint(date: Date(), sleepValue: 7.5, awakeValue: 8, label: "Mon"),
                    GraphDataPoint(date: Date(), sleepValue: 6.2, awakeValue: 10, label: "Tue"),
                    GraphDataPoint(date: Date(), sleepValue: 8.1, awakeValue: 7, label: "Wed"),
                    GraphDataPoint(date: Date(), sleepValue: 7.8, awakeValue: 9, label: "Thu"),
                    GraphDataPoint(date: Date(), sleepValue: 5.5, awakeValue: 12, label: "Fri"),
                    GraphDataPoint(date: Date(), sleepValue: 9.2, awakeValue: 6, label: "Sat"),
                    GraphDataPoint(date: Date(), sleepValue: 8.0, awakeValue: 8, label: "Sun")
                ],
                timeRange: .week
            )
            
            SleepAreaChartView(
                dataPoints: [
                    GraphDataPoint(date: Date(), sleepValue: 7.5, awakeValue: 8, label: "Mon"),
                    GraphDataPoint(date: Date(), sleepValue: 6.2, awakeValue: 10, label: "Tue"),
                    GraphDataPoint(date: Date(), sleepValue: 8.1, awakeValue: 7, label: "Wed"),
                    GraphDataPoint(date: Date(), sleepValue: 7.8, awakeValue: 9, label: "Thu"),
                    GraphDataPoint(date: Date(), sleepValue: 5.5, awakeValue: 12, label: "Fri"),
                    GraphDataPoint(date: Date(), sleepValue: 9.2, awakeValue: 6, label: "Sat"),
                    GraphDataPoint(date: Date(), sleepValue: 8.0, awakeValue: 8, label: "Sun")
                ]
            )
        }
        .padding()
    }
    .background(Color(white: 0.1))
}

