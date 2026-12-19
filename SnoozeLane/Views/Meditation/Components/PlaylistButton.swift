import SwiftUI

// MARK: - Playlist Button Component
struct PlaylistButton: View {
    let platform: MusicPlatform
    let playlistURL: String
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: openPlaylist) {
            HStack(spacing: 12) {
                // Platform icon
                Image(systemName: platform.iconName)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(platform.color)
                    .clipShape(Circle())
                
                // Platform info
                VStack(alignment: .leading, spacing: 4) {
                    Text("SnoozeLane Playlist")
                        .font(.callout.weight(.semibold))
                        .foregroundColor(.white)
                    
                    Text("Listen on \(platform.rawValue)")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.white.opacity(0.7))
                }
                
                Spacer()
                
                // Arrow
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white.opacity(0.5))
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(platform.color.opacity(0.3), lineWidth: 1)
                    )
            )
            .scaleEffect(isPressed ? 0.97 : 1.0)
        }
        .buttonStyle(PlainButtonStyle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
    
    private func openPlaylist() {
        // Try to open with app-specific URL scheme first
        if let appURL = URL(string: platform.appURLScheme(for: playlistURL)),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else {
            // Fallback to web URL
            if let webURL = URL(string: playlistURL) {
                UIApplication.shared.open(webURL)
            }
        }
    }
}

// MARK: - Music Platform Enum
enum MusicPlatform: String, CaseIterable, Identifiable {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"
    
    var id: String { rawValue }
    
    var iconName: String {
        switch self {
        case .spotify: return "music.note"
        case .appleMusic: return "music.note"
        }
    }
    
    var color: Color {
        switch self {
        case .spotify: return Color(red: 0.11, green: 0.73, blue: 0.33) // Spotify green
        case .appleMusic: return Color(red: 0.98, green: 0.29, blue: 0.32) // Apple Music red
        }
    }
    
    func appURLScheme(for webURL: String) -> String {
        switch self {
        case .spotify:
            // Extract playlist ID from URL if possible
            if let playlistID = extractSpotifyPlaylistID(from: webURL) {
                return "spotify:playlist:\(playlistID)"
            }
            return webURL
        case .appleMusic:
            // Apple Music app URL scheme
            if webURL.contains("music.apple.com") {
                return webURL.replacingOccurrences(of: "https://", with: "music://")
            }
            return webURL
        }
    }
    
    private func extractSpotifyPlaylistID(from url: String) -> String? {
        // Extract playlist ID from Spotify URL
        // Format: https://open.spotify.com/playlist/PLAYLIST_ID
        let components = url.components(separatedBy: "/")
        if let playlistIndex = components.firstIndex(where: { $0 == "playlist" }),
           playlistIndex + 1 < components.count {
            let playlistID = components[playlistIndex + 1].components(separatedBy: "?").first
            return playlistID
        }
        return nil
    }
}

// MARK: - Music Section Header
struct MusicSectionHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "music.note.list")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(Color("GlowOrange"))
                
                Text("Music Playlists")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.white)
            }
            
            Text("Curated meditation and sleep playlists to enhance your rest")
                .font(.system(size: 13, weight: .regular))
                .foregroundColor(.white.opacity(0.6))
                .lineSpacing(4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - Preview
#Preview {
    ZStack {
        OpalBackgroundView(showGlow: false, glowColor: .orange)
        
        VStack(spacing: 16) {
            MusicSectionHeader()
            
            VStack(spacing: 12) {
                PlaylistButton(
                    platform: .spotify,
                    playlistURL: "https://open.spotify.com/playlist/37i9dQZF1DWZd79rJ6a7lp"
                )
                
                PlaylistButton(
                    platform: .appleMusic,
                    playlistURL: "https://music.apple.com/us/playlist/sleep/pl.u-06oxv81Hv1M9Ee"
                )
            }
            .padding(.horizontal, 20)
        }
    }
}

