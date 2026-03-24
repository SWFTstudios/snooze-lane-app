//
//  TimeRangePillSelector.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 1/1/26.
//

import SwiftUI

struct TimeRangePillSelector: View {
    @Binding var selectedRange: DashboardTimeRange
    let onSelectionChanged: ((DashboardTimeRange) -> Void)?
    
    @Namespace private var animation
    
    init(selectedRange: Binding<DashboardTimeRange>, onSelectionChanged: ((DashboardTimeRange) -> Void)? = nil) {
        self._selectedRange = selectedRange
        self.onSelectionChanged = onSelectionChanged
    }
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(DashboardTimeRange.allCases) { range in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedRange = range
                        }
                        onSelectionChanged?(range)
                    } label: {
                        Text(range.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(selectedRange == range ? .black : .white.opacity(0.7))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .fixedSize()
                            .background {
                                if selectedRange == range {
                                    Capsule()
                                        .fill(Color.white)
                                        .matchedGeometryEffect(id: "pill", in: animation)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
        }
        .background(
            Capsule()
                .fill(Color.white.opacity(0.1))
        )
    }
}

// MARK: - Segmented Pill Selector (Alternative Style)
struct SegmentedPillSelector: View {
    @Binding var selectedRange: DashboardTimeRange
    let onSelectionChanged: ((DashboardTimeRange) -> Void)?
    
    init(selectedRange: Binding<DashboardTimeRange>, onSelectionChanged: ((DashboardTimeRange) -> Void)? = nil) {
        self._selectedRange = selectedRange
        self.onSelectionChanged = onSelectionChanged
    }
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(DashboardTimeRange.allCases) { range in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedRange = range
                    }
                    onSelectionChanged?(range)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: range.icon)
                            .font(.system(size: 16, weight: .medium))
                        
                        Text(range.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(selectedRange == range ? .white : .white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        selectedRange == range
                            ? Color.white.opacity(0.15)
                            : Color.clear
                    )
                }
                .buttonStyle(.plain)
                
                if range != DashboardTimeRange.allCases.last {
                    Rectangle()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 1)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.08))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Compact Inline Selector
struct InlineTimeSelector: View {
    @Binding var selectedRange: DashboardTimeRange
    
    var body: some View {
        HStack(spacing: 16) {
            ForEach(DashboardTimeRange.allCases) { range in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedRange = range
                    }
                } label: {
                    HStack(spacing: 6) {
                        if selectedRange == range {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 6, height: 6)
                        }
                        
                        Text(range.title)
                            .font(.system(size: 14, weight: selectedRange == range ? .semibold : .regular))
                            .foregroundColor(selectedRange == range ? .white : .white.opacity(0.5))
                    }
                }
                .buttonStyle(.plain)
            }
            
            Spacer()
        }
    }
}

// MARK: - Navigation Style Selector
struct NavigationTimeSelector: View {
    @Binding var selectedRange: DashboardTimeRange
    let displayText: String
    
    var body: some View {
        HStack {
            // Previous button
            Button {
                withAnimation {
                    moveToPreviousRange()
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
            
            Spacer()
            
            // Center display
            VStack(spacing: 2) {
                Text(displayText)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                
                Text(selectedRange.title)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
            }
            
            Spacer()
            
            // Next button
            Button {
                withAnimation {
                    moveToNextRange()
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.06))
        )
    }
    
    private func moveToPreviousRange() {
        guard let currentIndex = DashboardTimeRange.allCases.firstIndex(of: selectedRange),
              currentIndex > 0 else { return }
        selectedRange = DashboardTimeRange.allCases[currentIndex - 1]
    }
    
    private func moveToNextRange() {
        guard let currentIndex = DashboardTimeRange.allCases.firstIndex(of: selectedRange),
              currentIndex < DashboardTimeRange.allCases.count - 1 else { return }
        selectedRange = DashboardTimeRange.allCases[currentIndex + 1]
    }
}

// MARK: - Preview
#Preview {
    VStack(spacing: 32) {
        Text("Pill Selector")
            .font(.caption)
            .foregroundColor(.gray)
        
        TimeRangePillSelector(selectedRange: .constant(.week))
        
        Text("Segmented Selector")
            .font(.caption)
            .foregroundColor(.gray)
        
        SegmentedPillSelector(selectedRange: .constant(.month))
        
        Text("Inline Selector")
            .font(.caption)
            .foregroundColor(.gray)
        
        InlineTimeSelector(selectedRange: .constant(.lifetime))
        
        Text("Navigation Selector")
            .font(.caption)
            .foregroundColor(.gray)
        
        NavigationTimeSelector(
            selectedRange: .constant(.week),
            displayText: "7 Last Days"
        )
    }
    .padding()
    .background(Color(white: 0.1))
}

