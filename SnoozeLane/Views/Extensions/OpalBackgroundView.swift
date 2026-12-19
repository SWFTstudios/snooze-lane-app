import SwiftUI

extension Color {
  static let laneInk = Color(red: 0.045, green: 0.065, blue: 0.12)
  static let laneSurface = Color(red: 0.095, green: 0.13, blue: 0.205)
  static let laneAccent = Color(red: 1, green: 0.64, blue: 0.37)
  static let laneMint = Color(red: 0.47, green: 0.92, blue: 0.8)
}

struct OpalBackgroundView: View {
  var showGlow = false
  var glowColor: Color = .laneAccent
  var glowPosition: UnitPoint = .topTrailing

  var body: some View {
    LinearGradient(
      colors: [.laneSurface, .laneInk, .laneInk],
      startPoint: .topLeading, endPoint: .bottomTrailing
    )
    .overlay {
      if showGlow {
        RadialGradient(
          colors: [glowColor.opacity(0.15), .clear],
          center: glowPosition, startRadius: 0, endRadius: 320)
      }
    }
    .ignoresSafeArea()
  }
}

struct OpalCardStyle: ViewModifier {
  var cornerRadius: CGFloat = 22
  var padding: CGFloat = 18

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    content.padding(padding)
      .background(Color.laneSurface, in: shape)
      .overlay(shape.strokeBorder(.white.opacity(0.12)))
      .shadow(color: .black.opacity(0.16), radius: 12, y: 6)
  }
}

struct OpalButtonStyle: ButtonStyle {
  var isDestructive = false
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.headline)
      .foregroundStyle(Color.laneInk)
      .padding(.horizontal, 20)
      .frame(maxWidth: .infinity, minHeight: 52)
      .background(
        isDestructive ? Color(red: 1, green: 0.53, blue: 0.52) : .laneAccent,
        in: RoundedRectangle(cornerRadius: 17, style: .continuous)
      )
      .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.5)
  }
}

// MARK: - Opal Secondary Button Style
struct OpalSecondaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.callout.weight(.semibold))
      .foregroundColor(.white)
      .padding(.horizontal, 24)
      .padding(.vertical, 14)
      .background(
        RoundedRectangle(cornerRadius: 12)
          .fill(Color.white.opacity(0.1))
          .overlay(
            RoundedRectangle(cornerRadius: 12)
              .stroke(Color.white.opacity(0.2), lineWidth: 1)
          )
      )
      .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
      .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
  }
}

// MARK: - Pill Button Style
/// A capsule-shaped button for navigation and secondary actions
struct OpalPillButtonStyle: ButtonStyle {
  var isSelected: Bool = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.semibold))
      .foregroundColor(isSelected ? .black : .white.opacity(0.7))
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .background(
        Capsule()
          .fill(isSelected ? Color.white : Color.white.opacity(0.1))
      )
      .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
      .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
  }
}

// MARK: - View Extensions
extension View {
  /// Apply the Opal dark gradient background
  func opalBackground(showGlow: Bool = false, glowColor: Color = Color("GlowOrange")) -> some View {
    self.background(
      OpalBackgroundView(showGlow: showGlow, glowColor: glowColor)
    )
  }

  /// Apply the Opal card style
  func opalCard(cornerRadius: CGFloat = 22, padding: CGFloat = 18) -> some View {
    self.modifier(OpalCardStyle(cornerRadius: cornerRadius, padding: padding))
  }

  /// Apply a glow effect behind the view
  func opalGlow(color: Color = Color("GlowOrange"), radius: CGFloat = 20) -> some View {
    self.shadow(color: color.opacity(0.5), radius: radius, x: 0, y: 0)
  }

  /// Apply the glass-morphism effect
  func glassEffect(cornerRadius: CGFloat = 16) -> some View {
    self.background(
      RoundedRectangle(cornerRadius: cornerRadius)
        .fill(.ultraThinMaterial)
        .opacity(0.5)
    )
    .overlay(
      RoundedRectangle(cornerRadius: cornerRadius)
        .stroke(Color.white.opacity(0.1), lineWidth: 1)
    )
  }
}

// MARK: - Opal Text Styles
extension Text {
  func opalHeadline() -> some View {
    self
      .font(.title.weight(.bold))
      .foregroundColor(.white)
  }

  func opalTitle() -> some View {
    self
      .font(.title3.weight(.semibold))
      .foregroundColor(.white)
  }

  func opalSubtitle() -> some View {
    self
      .font(.subheadline.weight(.medium))
      .foregroundColor(.white.opacity(0.6))
  }

  func opalCaption() -> some View {
    self
      .font(.system(size: 12, weight: .regular))
      .foregroundColor(.white.opacity(0.5))
  }

  func opalAccent() -> some View {
    self
      .font(.callout.weight(.semibold))
      .foregroundColor(Color("GlowOrange"))
  }
}

// MARK: - Preview
#Preview {
  ZStack {
    OpalBackgroundView(showGlow: true)

    VStack(spacing: 20) {
      Text("Opal Theme")
        .opalHeadline()

      Text("Beautiful dark theme with neon accents")
        .opalSubtitle()

      VStack(spacing: 12) {
        Text("Card Content")
          .foregroundColor(.white)
        Text("Glass-morphism effect")
          .foregroundColor(.white.opacity(0.7))
      }
      .opalCard()

      Button("Primary Action") {}
        .buttonStyle(OpalButtonStyle())

      Button("Secondary Action") {}
        .buttonStyle(OpalSecondaryButtonStyle())
    }
    .padding()
  }
}

/// Shared header for sheets that explain a choice or request a permission.
struct LaneHeader: View {
  let symbol: String
  let title: String
  let detail: String

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.title).foregroundStyle(Color.laneAccent)
        .frame(width: 64, height: 64)
        .background(Color.laneAccent.opacity(0.14), in: Circle())
        .accessibilityHidden(true)
      Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
      Text(detail).font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
    }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal)
  }
}
