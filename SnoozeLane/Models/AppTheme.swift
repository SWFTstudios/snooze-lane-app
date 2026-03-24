import SwiftUI

enum AppTheme: String, CaseIterable {
    case opal = "Opal"
    case light = "Light"
    case dark = "Dark"
    case custom = "Custom"
    
    var displayName: String {
        return self.rawValue
    }
    
    // MARK: - Primary Colors
    var primaryColor: Color {
        switch self {
        case .opal:
            return Color("MainOrange")
        case .light:
            return Color("MainOrange")
        case .dark:
            return Color("MainOrange")
        case .custom:
            return Color("MainOrange")
        }
    }
    
    var secondaryColor: Color {
        switch self {
        case .opal:
            return Color("GlowOrange")
        case .light:
            return Color("3")
        case .dark:
            return Color("1")
        case .custom:
            return Color("2")
        }
    }
    
    // MARK: - Background Colors
    var backgroundColor: Color {
        switch self {
        case .opal:
            return Color("NavyDark")
        case .light:
            return Color("1")
        case .dark:
            return Color("5")
        case .custom:
            return Color("2")
        }
    }
    
    var secondaryBackground: Color {
        switch self {
        case .opal:
            return Color("NavyDarker")
        case .light:
            return .white
        case .dark:
            return Color("4")
        case .custom:
            return Color("1")
        }
    }
    
    var tertiaryBackground: Color {
        switch self {
        case .opal:
            return Color("NavyDarkest")
        case .light:
            return Color("2")
        case .dark:
            return Color("3")
        case .custom:
            return Color("3")
        }
    }
    
    // MARK: - Opal Gradient Colors
    var gradientTop: Color {
        switch self {
        case .opal:
            return Color(red: 0.08, green: 0.09, blue: 0.12)
        default:
            return backgroundColor
        }
    }
    
    var gradientMiddle: Color {
        switch self {
        case .opal:
            return Color(red: 0.05, green: 0.06, blue: 0.09)
        default:
            return secondaryBackground
        }
    }
    
    var gradientBottom: Color {
        switch self {
        case .opal:
            return Color(red: 0.03, green: 0.04, blue: 0.06)
        default:
            return tertiaryBackground
        }
    }
    
    // MARK: - Card Colors
    var cardBackground: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.08)
        case .light:
            return .white
        case .dark:
            return Color("4")
        case .custom:
            return Color("1")
        }
    }
    
    var cardBorder: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.1)
        default:
            return borderColor
        }
    }
    
    // MARK: - Text Colors
    var primaryText: Color {
        switch self {
        case .opal:
            return .white
        case .light:
            return Color("5")
        case .dark:
            return Color("1")
        case .custom:
            return Color("5")
        }
    }
    
    var secondaryText: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.7)
        case .light:
            return Color("4")
        case .dark:
            return Color("2")
        case .custom:
            return Color("4")
        }
    }
    
    var tertiaryText: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.5)
        default:
            return secondaryText.opacity(0.7)
        }
    }
    
    var accentText: Color {
        switch self {
        case .opal:
            return Color("GlowOrange")
        case .light:
            return Color("MainOrange")
        case .dark:
            return Color("MainOrange")
        case .custom:
            return Color("MainOrange")
        }
    }
    
    // MARK: - Interactive Elements
    var buttonBackground: Color {
        switch self {
        case .opal:
            return Color("MainOrange")
        case .light:
            return Color("MainOrange")
        case .dark:
            return Color("MainOrange")
        case .custom:
            return Color("MainOrange")
        }
    }
    
    var buttonText: Color {
        return .white
    }
    
    var buttonSecondary: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.1)
        case .light:
            return Color("2")
        case .dark:
            return Color("3")
        case .custom:
            return Color("2")
        }
    }
    
    var buttonSecondaryText: Color {
        switch self {
        case .opal:
            return .white
        case .light:
            return Color("5")
        case .dark:
            return Color("1")
        case .custom:
            return Color("5")
        }
    }
    
    // MARK: - Glow Effect Colors
    var glowColor: Color {
        switch self {
        case .opal:
            return Color("GlowOrange")
        default:
            return Color("MainOrange")
        }
    }
    
    var glowSecondary: Color {
        switch self {
        case .opal:
            return Color(red: 1.0, green: 0.42, blue: 0.42)
        default:
            return Color.red.opacity(0.6)
        }
    }
    
    // MARK: - Search and Input Fields
    var searchBarBackground: Color {
        switch self {
        case .opal:
            return Color.black.opacity(0.6)
        case .light:
            return Color("2")
        case .dark:
            return Color("3")
        case .custom:
            return Color("2")
        }
    }
    
    var searchBarBorder: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.1)
        case .light:
            return Color("3")
        case .dark:
            return Color("2")
        case .custom:
            return Color("3")
        }
    }
    
    var searchBarText: Color {
        switch self {
        case .opal:
            return .white
        case .light:
            return Color("5")
        case .dark:
            return Color("1")
        case .custom:
            return Color("5")
        }
    }
    
    // MARK: - Borders and Dividers
    var borderColor: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.1)
        case .light:
            return Color("3")
        case .dark:
            return Color("2")
        case .custom:
            return Color("3")
        }
    }
    
    var dividerColor: Color {
        switch self {
        case .opal:
            return Color.white.opacity(0.1)
        case .light:
            return Color("2")
        case .dark:
            return Color("4")
        case .custom:
            return Color("2")
        }
    }
    
    // MARK: - Shadows and Elevation
    var shadowColor: Color {
        switch self {
        case .opal:
            return Color.black.opacity(0.4)
        case .light:
            return Color.black.opacity(0.1)
        case .dark:
            return Color.black.opacity(0.3)
        case .custom:
            return Color.black.opacity(0.15)
        }
    }
    
    var shadowRadius: CGFloat {
        switch self {
        case .opal:
            return 16
        case .light:
            return 8
        case .dark:
            return 12
        case .custom:
            return 10
        }
    }
    
    // MARK: - Status and Feedback
    var successColor: Color {
        return Color.green
    }
    
    var warningColor: Color {
        return Color.orange
    }
    
    var errorColor: Color {
        return Color.red
    }
    
    var infoColor: Color {
        return Color.blue
    }
    
    // MARK: - Map Specific Colors
    var mapAccent: Color {
        return Color("MainOrange")
    }
    
    var mapBackground: Color {
        switch self {
        case .opal:
            return Color("NavyDark")
        case .light:
            return Color("1")
        case .dark:
            return Color("5")
        case .custom:
            return Color("2")
        }
    }
}

// MARK: - Theme Manager
class ThemeManager: ObservableObject {
    @Published var currentTheme: AppTheme = .opal
    
    static let shared = ThemeManager()
    
    private init() {
        // Load saved theme preference, default to opal
        if let savedTheme = UserDefaults.standard.string(forKey: "selectedTheme"),
           let theme = AppTheme(rawValue: savedTheme) {
            currentTheme = theme
        } else {
            // Set opal as default for new users
            currentTheme = .opal
            UserDefaults.standard.set(AppTheme.opal.rawValue, forKey: "selectedTheme")
        }
    }
    
    func setTheme(_ theme: AppTheme) {
        currentTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: "selectedTheme")
    }
}

// MARK: - View Extensions for Easy Theming
extension View {
    func themedBackground(_ theme: AppTheme) -> some View {
        self.background(theme.backgroundColor)
    }
    
    func themedText(_ theme: AppTheme) -> some View {
        self.foregroundColor(theme.primaryText)
    }
    
    func themedSecondaryText(_ theme: AppTheme) -> some View {
        self.foregroundColor(theme.secondaryText)
    }
    
    func themedAccentText(_ theme: AppTheme) -> some View {
        self.foregroundColor(theme.accentText)
    }
    
    func themedButton(_ theme: AppTheme) -> some View {
        self
            .background(theme.buttonBackground)
            .foregroundColor(theme.buttonText)
    }
    
    func themedSecondaryButton(_ theme: AppTheme) -> some View {
        self
            .background(theme.buttonSecondary)
            .foregroundColor(theme.buttonSecondaryText)
    }
    
    func themedSearchBar(_ theme: AppTheme) -> some View {
        self
            .background(theme.searchBarBackground)
            .foregroundColor(theme.searchBarText)
    }
    
    func themedBorder(_ theme: AppTheme) -> some View {
        self.overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(theme.borderColor, lineWidth: 1)
        )
    }
    
    func themedShadow(_ theme: AppTheme) -> some View {
        self.shadow(
            color: theme.shadowColor,
            radius: theme.shadowRadius,
            x: 0,
            y: 2
        )
    }
    
    func themedCard(_ theme: AppTheme) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(theme.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(theme.cardBorder, lineWidth: 1)
                    )
        )
    }
}
