import SwiftUI

// MARK: - Sound Card Component
struct SoundCard: View {
    let sound: MeditationSound
    let isPlaying: Bool
    let isCurrentSound: Bool
    let onTap: () -> Void
    
    @State private var isPressed = false
    
    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 12) {
                // Icon with glow effect when playing
                ZStack {
                    // Glow effect when playing
                    if isPlaying && isCurrentSound {
                        Circle()
                            .fill(Color("GlowOrange").opacity(0.3))
                            .frame(width: 70, height: 70)
                            .blur(radius: 15)
                    }
                    
                    Circle()
                        .fill(
                            isCurrentSound
                                ? LinearGradient(
                                    colors: [Color("MainOrange"), Color("GlowOrange")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [Color.white.opacity(0.15), Color.white.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                        )
                        .frame(width: 56, height: 56)
                        .overlay(
                            Circle()
                                .stroke(
                                    isCurrentSound
                                        ? Color("GlowOrange").opacity(0.5)
                                        : Color.white.opacity(0.1),
                                    lineWidth: 1
                                )
                        )
                    
                    Image(systemName: isPlaying && isCurrentSound ? "pause.fill" : sound.icon)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundColor(isCurrentSound ? .white : .white.opacity(0.8))
                }
                
                // Sound name
                Text(sound.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                
                // Premium badge if applicable
                if sound.isPremium {
                    HStack(spacing: 2) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 8))
                        Text("PRO")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(.yellow)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.yellow.opacity(0.2))
                    .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 140)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isCurrentSound
                            ? Color.laneMint.opacity(0.16)
                            : Color.laneSurface
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(
                                isCurrentSound
                                    ? Color.laneMint.opacity(0.8)
                                    : Color.white.opacity(0.12),
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(SoundCardButtonStyle())
    }
}

// MARK: - Sound Card Button Style
struct SoundCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Category Tab
struct CategoryTab: View {
    let category: SoundCategory
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: category.icon)
                    .font(.caption.weight(.medium))
                Text(category.rawValue)
                    .font(.footnote.weight(.semibold))
            }
            .foregroundColor(isSelected ? .black : .white.opacity(0.7))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isSelected ? Color.white : Color.white.opacity(0.1))
            )
        }
    }
}

// MARK: - Now Playing Bar
struct NowPlayingBar: View {
    @ObservedObject var audioManager: MeditationAudioManager
    let onTap: () -> Void
    
    var body: some View {
        if let sound = audioManager.currentSound {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    // Sound icon
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color("MainOrange"), Color("GlowOrange")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: sound.icon)
                            .font(.callout.weight(.medium))
                            .foregroundColor(.white)
                    }
                    
                    // Sound info
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sound.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                        
                        HStack(spacing: 4) {
                            if audioManager.sleepTimer != .off {
                                Image(systemName: "timer")
                                    .font(.system(size: 10))
                                Text(audioManager.formattedRemainingTime)
                                    .font(.system(size: 11))
                            } else {
                                Text(sound.category.rawValue)
                                    .font(.system(size: 12))
                            }
                        }
                        .foregroundColor(.white.opacity(0.6))
                    }
                    
                    Spacer()
                    
                    // Play/Pause button
                    Button(action: { audioManager.togglePlayPause() }) {
                        Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3.weight(.medium))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    
                    // Stop button
                    Button(action: { audioManager.stop() }) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .frame(width: 32, height: 32)
                            .background(Color.laneSurface)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.1))
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .opacity(0.5)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color("GlowOrange").opacity(0.3), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Sleep Timer Picker
struct SleepTimerPicker: View {
    @Binding var selectedOption: SleepTimerOption
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                OpalBackgroundView()
                
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(SleepTimerOption.allCases) { option in
                            Button(action: {
                                selectedOption = option
                                dismiss()
                            }) {
                                HStack {
                                    Text(option.displayName)
                                        .font(.body.weight(.medium))
                                        .foregroundColor(.white)
                                    
                                    Spacer()
                                    
                                    if selectedOption == option {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(Color("GlowOrange"))
                                    }
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(
                                            selectedOption == option
                                                ? Color("MainOrange").opacity(0.15)
                                                : Color.white.opacity(0.06)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(
                                                    selectedOption == option
                                                        ? Color("GlowOrange").opacity(0.4)
                                                        : Color.white.opacity(0.08),
                                                    lineWidth: 1
                                                )
                                        )
                                )
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Sleep Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(Color("GlowOrange"))
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}

// MARK: - Preview
#Preview {
    ZStack {
        OpalBackgroundView()
        
        VStack {
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                SoundCard(
                    sound: SoundLibrary.allSounds[0],
                    isPlaying: true,
                    isCurrentSound: true,
                    onTap: {}
                )
                SoundCard(
                    sound: SoundLibrary.allSounds[1],
                    isPlaying: false,
                    isCurrentSound: false,
                    onTap: {}
                )
                SoundCard(
                    sound: SoundLibrary.allSounds[4],
                    isPlaying: false,
                    isCurrentSound: false,
                    onTap: {}
                )
            }
            .padding()
            
            Spacer()
            
            NowPlayingBar(
                audioManager: MeditationAudioManager.shared,
                onTap: {}
            )
        }
    }
}

