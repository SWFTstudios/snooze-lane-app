import SwiftUI

// MARK: - Opal Background View
/// A reusable dark navy gradient background inspired by the Opal app aesthetic
struct OpalBackgroundView: View {
    var showGlow: Bool = false
    var glowColor: Color = Color("GlowOrange")
    var glowPosition: UnitPoint = .topTrailing
    
    var body: some View {
        ZStack {
            // Base gradient
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.09, blue: 0.12),
                    Color(red: 0.05, green: 0.06, blue: 0.09),
                    Color(red: 0.03, green: 0.04, blue: 0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            // Optional glow effect
            if showGlow {
                RadialGradient(
                    colors: [
                        glowColor.opacity(0.3),
                        glowColor.opacity(0.1),
                        Color.clear
                    ],
                    center: glowPosition,
                    startRadius: 0,
                    endRadius: 300
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Opal Card Style
/// A card style with glass-morphism effect matching the Opal theme
struct OpalCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 16
    
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(.ultraThinMaterial)
                            .opacity(0.3)
                    )
            )
    }
}

// MARK: - Opal Button Style
/// A button style with glow effect for primary actions
struct OpalButtonStyle: ButtonStyle {
    var isDestructive: Bool = false
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: isDestructive 
                                ? [Color.red, Color.red.opacity(0.8)]
                                : [Color("MainOrange"), Color("GlowOrange")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .shadow(
                        color: (isDestructive ? Color.red : Color("MainOrange")).opacity(0.4),
                        radius: configuration.isPressed ? 2 : 8,
                        x: 0,
                        y: configuration.isPressed ? 1 : 4
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Opal Secondary Button Style
struct OpalSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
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
            .font(.system(size: 14, weight: .semibold))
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
    func opalCard(cornerRadius: CGFloat = 16, padding: CGFloat = 16) -> some View {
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
            .font(.system(size: 28, weight: .bold))
            .foregroundColor(.white)
    }
    
    func opalTitle() -> some View {
        self
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)
    }
    
    func opalSubtitle() -> some View {
        self
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white.opacity(0.6))
    }
    
    func opalCaption() -> some View {
        self
            .font(.system(size: 12, weight: .regular))
            .foregroundColor(.white.opacity(0.5))
    }
    
    func opalAccent() -> some View {
        self
            .font(.system(size: 16, weight: .semibold))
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

