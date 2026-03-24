import SwiftUI

// MARK: - Meditation Sounds View
struct MeditationSoundsView: View {
    @StateObject private var audioManager = MeditationAudioManager.shared
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedCategory: SoundCategory = .nature
    @State private var showingSleepTimer = false
    @State private var animateGlow = false
    
    private let columns = [
        GridItem(.flexible()),
        GridItem(.flexible()),
        GridItem(.flexible())
    ]
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background
                OpalBackgroundView(showGlow: audioManager.isPlaying, glowColor: Color("GlowOrange"))
                
                VStack(spacing: 0) {
                    // Header
                    headerSection
                    
                    // Category tabs
                    categoryTabsSection
                    
                    // Sound grid
                    soundGridSection
                    
                    // Now playing bar
                    if audioManager.currentSound != nil {
                        Spacer()
                        nowPlayingSection
                    }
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
                    Text("Meditation")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingSleepTimer = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "timer")
                                .font(.system(size: 14, weight: .medium))
                            if audioManager.sleepTimer != .off {
                                Text(audioManager.formattedRemainingTime)
                                    .font(.system(size: 12, weight: .medium))
                            }
                        }
                        .foregroundColor(audioManager.sleepTimer != .off ? Color("GlowOrange") : .white.opacity(0.7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
            })
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showingSleepTimer) {
            SleepTimerPicker(selectedOption: Binding(
                get: { audioManager.sleepTimer },
                set: { audioManager.setSleepTimer($0) }
            ))
            .presentationDetents([.medium])
        }
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greetingText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                    
                    Text("Relaxing Sounds")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                // Volume control
                VolumeSlider(volume: $audioManager.volume)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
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
    
    // MARK: - Category Tabs
    private var categoryTabsSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SoundCategory.allCases) { category in
                    CategoryTab(
                        category: category,
                        isSelected: selectedCategory == category,
                        onTap: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedCategory = category
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 16)
    }
    
    // MARK: - Sound Grid
    private var soundGridSection: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                // Show music playlists section if Music category is selected
                if selectedCategory == .music {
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
                
                // Sound cards grid
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(SoundLibrary.sounds(for: selectedCategory)) { sound in
                        SoundCard(
                            sound: sound,
                            isPlaying: audioManager.isPlaying,
                            isCurrentSound: audioManager.currentSound == sound,
                            onTap: {
                                handleSoundTap(sound)
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, audioManager.currentSound != nil ? 100 : 20)
        }
    }
    
    // MARK: - Now Playing Section
    private var nowPlayingSection: some View {
        VStack(spacing: 0) {
            // Expanded player card
            VStack(spacing: 16) {
                if let sound = audioManager.currentSound {
                    // Sound visualization
                    HStack(spacing: 4) {
                        ForEach(0..<12, id: \.self) { index in
                            SoundBar(
                                isPlaying: audioManager.isPlaying,
                                delay: Double(index) * 0.1
                            )
                        }
                    }
                    .frame(height: 32)
                    
                    // Sound name
                    Text(sound.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                    
                    // Controls
                    HStack(spacing: 32) {
                        // Mute button
                        Button(action: { audioManager.toggleMute() }) {
                            Image(systemName: audioManager.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white.opacity(0.7))
                        }
                        
                        // Play/Pause
                        Button(action: { audioManager.togglePlayPause() }) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color("MainOrange"), Color("GlowOrange")],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 64, height: 64)
                                    .shadow(color: Color("MainOrange").opacity(0.4), radius: 12, x: 0, y: 4)
                                
                                Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundColor(.white)
                            }
                        }
                        
                        // Stop button
                        Button(action: { audioManager.stop() }) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    
                    // Timer display
                    if audioManager.sleepTimer != .off {
                        HStack(spacing: 6) {
                            Image(systemName: "timer")
                                .font(.system(size: 12))
                            Text("Sleep timer: \(audioManager.formattedRemainingTime)")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Color("GlowOrange"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color("MainOrange").opacity(0.15))
                        .clipShape(Capsule())
                    }
                }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 24)
                            .fill(.ultraThinMaterial)
                            .opacity(0.3)
                    )
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: audioManager.currentSound != nil)
    }
    
    // MARK: - Actions
    private func handleSoundTap(_ sound: MeditationSound) {
        if audioManager.currentSound == sound {
            // Toggle play/pause for current sound
            audioManager.togglePlayPause()
        } else {
            // Play new sound
            audioManager.play(sound)
        }
    }
}

// MARK: - Sound Bar (Visualization)
struct SoundBar: View {
    let isPlaying: Bool
    let delay: Double
    
    @State private var height: CGFloat = 8
    
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(
                LinearGradient(
                    colors: [Color("MainOrange"), Color("GlowOrange")],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
            .frame(width: 4, height: height)
            .onAppear {
                if isPlaying {
                    startAnimation()
                }
            }
            .onChange(of: isPlaying) { _, playing in
                if playing {
                    startAnimation()
                } else {
                    withAnimation(.easeOut(duration: 0.3)) {
                        height = 8
                    }
                }
            }
    }
    
    private func startAnimation() {
        withAnimation(
            .easeInOut(duration: 0.4)
            .repeatForever(autoreverses: true)
            .delay(delay)
        ) {
            height = CGFloat.random(in: 12...32)
        }
    }
}

// MARK: - Volume Slider
struct VolumeSlider: View {
    @Binding var volume: Float
    @State private var showSlider = false
    
    var body: some View {
        HStack(spacing: 8) {
            if showSlider {
                Slider(value: $volume, in: 0...1)
                    .tint(Color("GlowOrange"))
                    .frame(width: 100)
                    .transition(.scale.combined(with: .opacity))
            }
            
            Button(action: { 
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    showSlider.toggle()
                }
            }) {
                Image(systemName: volumeIcon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
        }
    }
    
    private var volumeIcon: String {
        if volume == 0 {
            return "speaker.slash.fill"
        } else if volume < 0.33 {
            return "speaker.fill"
        } else if volume < 0.66 {
            return "speaker.wave.1.fill"
        } else {
            return "speaker.wave.2.fill"
        }
    }
}

// MARK: - Preview
#Preview {
    MeditationSoundsView()
}

