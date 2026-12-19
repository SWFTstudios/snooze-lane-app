import SwiftUI

struct WalkthroughScreen: View {
  @AppStorage("hasCompletedWalkthrough") private var finished = false
  @State private var page = 0

  private let steps = [
    (
      "mappin.and.ellipse", "Choose your stop",
      "Search for a station or address, or touch and hold the map to drop a pin."
    ),
    (
      "circle.dashed", "Set your wake-up radius",
      "Choose how far from your stop you want to wake up. Give yourself more room on faster routes."
    ),
    (
      "bell.badge.fill", "Stay connected",
      "Allow precise location and notification sounds. Keep Snoozelane running during your trip. A wake-up call also needs a network connection."
    ),
  ]

  var body: some View {
    VStack(spacing: 16) {
      HStack {
        Label("Snoozelane", systemImage: "moon.stars.fill").font(.headline)
        Spacer()
        Button("Skip") { finished = true }.frame(minHeight: 44)
      }
      TabView(selection: $page) {
        ForEach(steps.indices, id: \.self) { index in
          let step = steps[index]
          ScrollView {
            VStack(spacing: 24) {
              Image(systemName: step.0).font(.system(size: 56, weight: .medium))
                .foregroundStyle(Color.laneAccent)
                .frame(width: 152, height: 152)
                .background(Color.laneAccent.opacity(0.12), in: Circle())
                .padding(26)
                .overlay(Circle().strokeBorder(Color.laneAccent.opacity(0.25)))
                .padding(.vertical, 16)
                .accessibilityHidden(true)
              Text(step.1).font(.largeTitle.bold())
              Text(step.2).font(.title3).foregroundStyle(.secondary).lineSpacing(4)
            }
            .multilineTextAlignment(.center).padding(.bottom, 46)
          }.tag(index)
        }
      }.tabViewStyle(.page)
      Button(page == steps.count - 1 ? "Open map" : "Continue") {
        if page == steps.count - 1 { finished = true } else { withAnimation { page += 1 } }
      }.buttonStyle(OpalButtonStyle())
    }
    .padding(24).opalBackground(showGlow: true)
  }
}
