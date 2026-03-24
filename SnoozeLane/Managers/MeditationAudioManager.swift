import AVFoundation
import Combine
import MediaPlayer
import SwiftUI

// MARK: - Meditation Audio Manager
/// Singleton manager for playing meditation sounds with background playback support
class MeditationAudioManager: NSObject, ObservableObject {
    static let shared = MeditationAudioManager()
    
    // MARK: - Published Properties
    @Published var isPlaying: Bool = false
    @Published var currentSound: MeditationSound?
    @Published var volume: Float = 0.7 {
        didSet {
            audioPlayer?.volume = volume
            UserDefaults.standard.set(volume, forKey: "meditationVolume")
        }
    }
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var sleepTimer: SleepTimerOption = .off
    @Published var remainingTimerTime: TimeInterval = 0
    @Published var isMuted: Bool = false
    
    // MARK: - Private Properties
    private var audioPlayer: AVAudioPlayer?
    private var sleepTimerWork: DispatchWorkItem?
    private var timerUpdateTimer: Timer?
    private var progressTimer: Timer?
    
    // MARK: - Initialization
    private override init() {
        super.init()
        // Don't setup audio session in init - defer until playback starts
        loadSavedVolume()
        setupRemoteTransportControls()
        setupNotifications()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
        sleepTimerWork?.cancel()
        timerUpdateTimer?.invalidate()
        progressTimer?.invalidate()
    }
    
    // MARK: - Audio Session Setup
    private func setupAudioSession() {
        // Only setup audio session when actually needed (during playback)
        // This prevents conflicts with other audio components like Google Ads SDK
        let session = AVAudioSession.sharedInstance()
        
        // Check if we're already configured correctly
        if session.category == .playback && session.isOtherAudioPlaying == false {
            // Already configured, no need to change
            return
        }
        
        do {
            // Try to set category with options that allow mixing
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .allowAirPlay])
            
            // Only activate if not already active or if other audio isn't playing
            // Use .notifyOthersOnDeactivation to avoid interrupting other audio
            if !session.isOtherAudioPlaying {
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            }
        } catch {
            // If the primary setup fails, try a minimal configuration
            // This is often needed when Google Ads SDK or other components have already configured the session
            do {
                try session.setCategory(.playback, options: [.mixWithOthers])
                if !session.isOtherAudioPlaying {
                    try session.setActive(true, options: [])
                }
            } catch {
                // If even the fallback fails, log but don't crash
                // Audio playback might still work if the session is already configured by another component
                print("⚠️ Audio session configuration note: \(error.localizedDescription)")
                // Don't throw - allow playback to attempt anyway
            }
        }
    }
    
    private func loadSavedVolume() {
        if let savedVolume = UserDefaults.standard.object(forKey: "meditationVolume") as? Float {
            volume = savedVolume
        }
    }
    
    // MARK: - Notifications
    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }
    
    @objc private func handleInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else { return }
        
        switch type {
        case .began:
            pause()
        case .ended:
            guard let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt else { return }
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
            if options.contains(.shouldResume) {
                resume()
            }
        @unknown default:
            break
        }
    }
    
    @objc private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue)
        else { return }
        
        // Pause when headphones are unplugged
        if reason == .oldDeviceUnavailable {
            pause()
        }
    }
    
    // MARK: - Playback Controls
    
    /// Play a meditation sound
    func play(_ sound: MeditationSound) {
        // Setup audio session when actually needed (not in init)
        setupAudioSession()
        
        // Stop any currently playing sound
        stop()
        
        // Try to load the audio file
        guard let url = Bundle.main.url(forResource: sound.fileName, withExtension: sound.fileExtension) else {
            print("Audio file not found: \(sound.fullFileName)")
            // For MVP, we'll show an alert or handle gracefully
            return
        }
        
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.volume = isMuted ? 0 : volume
            audioPlayer?.numberOfLoops = -1 // Loop indefinitely
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
            
            currentSound = sound
            isPlaying = true
            duration = audioPlayer?.duration ?? 0
            
            startProgressTimer()
            updateNowPlayingInfo()
        } catch {
            print("Failed to play audio: \(error)")
        }
    }
    
    /// Pause playback
    func pause() {
        audioPlayer?.pause()
        isPlaying = false
        progressTimer?.invalidate()
        updateNowPlayingInfo()
    }
    
    /// Resume playback
    func resume() {
        audioPlayer?.play()
        isPlaying = true
        startProgressTimer()
        updateNowPlayingInfo()
    }
    
    /// Toggle play/pause
    func togglePlayPause() {
        if isPlaying {
            pause()
        } else if currentSound != nil {
            resume()
        }
    }
    
    /// Stop playback completely
    func stop() {
        audioPlayer?.stop()
        audioPlayer = nil
        currentSound = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        progressTimer?.invalidate()
        cancelSleepTimer()
        clearNowPlayingInfo()
    }
    
    /// Toggle mute
    func toggleMute() {
        isMuted.toggle()
        audioPlayer?.volume = isMuted ? 0 : volume
    }
    
    // MARK: - Progress Timer
    private func startProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateProgress()
        }
    }
    
    private func updateProgress() {
        currentTime = audioPlayer?.currentTime ?? 0
    }
    
    // MARK: - Sleep Timer
    
    /// Set a sleep timer
    func setSleepTimer(_ option: SleepTimerOption) {
        cancelSleepTimer()
        sleepTimer = option
        
        guard let interval = option.timeInterval else {
            remainingTimerTime = 0
            return
        }
        
        remainingTimerTime = interval
        
        // Create work item for stopping playback
        let work = DispatchWorkItem { [weak self] in
            self?.stop()
            self?.sleepTimer = .off
        }
        sleepTimerWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: work)
        
        // Start countdown timer
        timerUpdateTimer?.invalidate()
        timerUpdateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.remainingTimerTime > 0 {
                self.remainingTimerTime -= 1
            } else {
                self.timerUpdateTimer?.invalidate()
            }
        }
    }
    
    /// Cancel the sleep timer
    func cancelSleepTimer() {
        sleepTimerWork?.cancel()
        sleepTimerWork = nil
        timerUpdateTimer?.invalidate()
        timerUpdateTimer = nil
        sleepTimer = .off
        remainingTimerTime = 0
    }
    
    /// Format remaining timer time for display
    var formattedRemainingTime: String {
        let hours = Int(remainingTimerTime) / 3600
        let minutes = (Int(remainingTimerTime) % 3600) / 60
        let seconds = Int(remainingTimerTime) % 60
        
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    // MARK: - Remote Transport Controls (Lock Screen)
    private func setupRemoteTransportControls() {
        let commandCenter = MPRemoteCommandCenter.shared()
        
        commandCenter.playCommand.addTarget { [weak self] _ in
            self?.resume()
            return .success
        }
        
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        
        commandCenter.stopCommand.addTarget { [weak self] _ in
            self?.stop()
            return .success
        }
    }
    
    private func updateNowPlayingInfo() {
        guard let sound = currentSound else {
            clearNowPlayingInfo()
            return
        }
        
        var nowPlayingInfo = [String: Any]()
        nowPlayingInfo[MPMediaItemPropertyTitle] = sound.name
        nowPlayingInfo[MPMediaItemPropertyArtist] = "SnoozeLane"
        nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = sound.category.rawValue
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = duration
        nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        
        // Create artwork with SF Symbol
        let config = UIImage.SymbolConfiguration(pointSize: 200, weight: .regular)
        if let image = UIImage(systemName: sound.icon, withConfiguration: config) {
            // Create a larger image with background
            let size = CGSize(width: 300, height: 300)
            let renderer = UIGraphicsImageRenderer(size: size)
            let artworkImage = renderer.image { context in
                // Dark background
                UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                
                // Draw symbol in center
                let symbolSize = image.size
                let origin = CGPoint(
                    x: (size.width - symbolSize.width) / 2,
                    y: (size.height - symbolSize.height) / 2
                )
                image.withTintColor(.white).draw(at: origin)
            }
            nowPlayingInfo[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: size) { _ in
                artworkImage
            }
        }
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }
    
    private func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}

// MARK: - AVAudioPlayerDelegate
extension MeditationAudioManager: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // This shouldn't be called since we loop infinitely, but handle just in case
        if flag {
            // Playback finished
            DispatchQueue.main.async {
                self.isPlaying = false
            }
        }
    }
    
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        print("Audio decode error: \(error?.localizedDescription ?? "unknown")")
        DispatchQueue.main.async {
            self.stop()
        }
    }
}

