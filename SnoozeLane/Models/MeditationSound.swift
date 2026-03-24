import Foundation
import SwiftUI

// MARK: - Meditation Sound Model
struct MeditationSound: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let fileName: String
    let fileExtension: String
    let icon: String
    let category: SoundCategory
    let duration: TimeInterval? // nil means loopable/variable
    let isPremium: Bool
    
    var displayDuration: String {
        guard let duration = duration else { return "Loop" }
        let minutes = Int(duration) / 60
        let hours = minutes / 60
        if hours > 0 {
            return "\(hours)h \(minutes % 60)m"
        }
        return "\(minutes) min"
    }
    
    var fullFileName: String {
        return "\(fileName).\(fileExtension)"
    }
    
    // MARK: - Equatable
    static func == (lhs: MeditationSound, rhs: MeditationSound) -> Bool {
        return lhs.id == rhs.id
    }
}

// MARK: - Sound Category
enum SoundCategory: String, CaseIterable, Identifiable {
    case nature = "Nature"
    case ambient = "Ambient"
    case whiteNoise = "White Noise"
    case music = "Music"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .nature: return "waveform.path.ecg"
        case .ambient: return "waveform"
        case .whiteNoise: return "wave.3.right"
        case .music: return "music.note"
        }
    }
    
    var color: Color {
        switch self {
        case .nature: return .green
        case .ambient: return .blue
        case .whiteNoise: return .purple
        case .music: return .orange
        }
    }
}

// MARK: - Predefined Sounds Library
struct SoundLibrary {
    static let allSounds: [MeditationSound] = [
        // Nature Sounds
        MeditationSound(
            name: "Rainfall",
            fileName: "rainfall",
            fileExtension: "mp3",
            icon: "cloud.rain.fill",
            category: .nature,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Birds Chirping",
            fileName: "birds",
            fileExtension: "mp3",
            icon: "bird.fill",
            category: .nature,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Ocean Waves",
            fileName: "ocean",
            fileExtension: "mp3",
            icon: "water.waves",
            category: .nature,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Forest",
            fileName: "forest",
            fileExtension: "mp3",
            icon: "tree.fill",
            category: .nature,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Thunder Storm",
            fileName: "thunder",
            fileExtension: "mp3",
            icon: "cloud.bolt.fill",
            category: .nature,
            duration: nil,
            isPremium: true
        ),
        MeditationSound(
            name: "River Stream",
            fileName: "river",
            fileExtension: "mp3",
            icon: "drop.fill",
            category: .nature,
            duration: nil,
            isPremium: true
        ),
        
        // White Noise
        MeditationSound(
            name: "White Noise",
            fileName: "white_noise",
            fileExtension: "mp3",
            icon: "wave.3.right",
            category: .whiteNoise,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Brown Noise",
            fileName: "brown_noise",
            fileExtension: "mp3",
            icon: "waveform.path",
            category: .whiteNoise,
            duration: nil,
            isPremium: true
        ),
        MeditationSound(
            name: "Pink Noise",
            fileName: "pink_noise",
            fileExtension: "mp3",
            icon: "waveform",
            category: .whiteNoise,
            duration: nil,
            isPremium: true
        ),
        
        // Ambient
        MeditationSound(
            name: "Fireplace",
            fileName: "fireplace",
            fileExtension: "mp3",
            icon: "flame.fill",
            category: .ambient,
            duration: nil,
            isPremium: false
        ),
        MeditationSound(
            name: "Wind",
            fileName: "wind",
            fileExtension: "mp3",
            icon: "wind",
            category: .ambient,
            duration: nil,
            isPremium: true
        ),
        MeditationSound(
            name: "Train Ride",
            fileName: "train",
            fileExtension: "mp3",
            icon: "tram.fill",
            category: .ambient,
            duration: nil,
            isPremium: true
        ),
    ]
    
    static func sounds(for category: SoundCategory) -> [MeditationSound] {
        return allSounds.filter { $0.category == category }
    }
    
    static var freeSounds: [MeditationSound] {
        return allSounds.filter { !$0.isPremium }
    }
    
    static var premiumSounds: [MeditationSound] {
        return allSounds.filter { $0.isPremium }
    }
}

// MARK: - Sleep Timer Options
enum SleepTimerOption: CaseIterable, Identifiable {
    case off
    case minutes15
    case minutes30
    case minutes45
    case hour1
    case hours2
    case hours4
    case untilMorning
    
    var id: String {
        switch self {
        case .off: return "off"
        case .minutes15: return "15min"
        case .minutes30: return "30min"
        case .minutes45: return "45min"
        case .hour1: return "1hr"
        case .hours2: return "2hr"
        case .hours4: return "4hr"
        case .untilMorning: return "morning"
        }
    }
    
    var displayName: String {
        switch self {
        case .off: return "Off"
        case .minutes15: return "15 min"
        case .minutes30: return "30 min"
        case .minutes45: return "45 min"
        case .hour1: return "1 hour"
        case .hours2: return "2 hours"
        case .hours4: return "4 hours"
        case .untilMorning: return "Until Morning"
        }
    }
    
    var timeInterval: TimeInterval? {
        switch self {
        case .off: return nil
        case .minutes15: return 15 * 60
        case .minutes30: return 30 * 60
        case .minutes45: return 45 * 60
        case .hour1: return 60 * 60
        case .hours2: return 2 * 60 * 60
        case .hours4: return 4 * 60 * 60
        case .untilMorning:
            // Calculate time until 7 AM
            let calendar = Calendar.current
            let now = Date()
            var components = calendar.dateComponents([.year, .month, .day], from: now)
            components.hour = 7
            components.minute = 0
            components.second = 0
            
            guard var morningTime = calendar.date(from: components) else { return 8 * 60 * 60 }
            
            // If it's already past 7 AM, use tomorrow
            if morningTime <= now {
                morningTime = calendar.date(byAdding: .day, value: 1, to: morningTime) ?? morningTime
            }
            
            return morningTime.timeIntervalSince(now)
        }
    }
}

