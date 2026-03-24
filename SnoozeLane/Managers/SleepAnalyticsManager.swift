import Foundation
import HealthKit

// MARK: - Sleep Analytics Manager
/// Analyzes sleep patterns and generates personalized insights and suggestions
class SleepAnalyticsManager: ObservableObject {
    @Published var insights: [SleepInsight] = []
    @Published var isAnalyzing = false
    
    private let healthManager: HealthManager
    private let appUsageTracker: AppUsageTracker
    
    init(healthManager: HealthManager, appUsageTracker: AppUsageTracker = .shared) {
        self.healthManager = healthManager
        self.appUsageTracker = appUsageTracker
    }
    
    // MARK: - Analysis Methods
    
    /// Analyze sleep patterns and generate insights
    func analyzeSleepPatterns(
        dashboardData: [DashboardDayData],
        temperatureData: [TemperatureSample],
        heartRateData: [HeartRateSample]
    ) {
        isAnalyzing = true
        insights = []
        
        // Run various analyses
        analyzeTemperatureCorrelation(dashboardData: dashboardData, temperatureData: temperatureData)
        analyzeHeartRatePatterns(dashboardData: dashboardData, heartRateData: heartRateData)
        analyzeTripImpact(dashboardData: dashboardData)
        analyzeAppUsageImpact(dashboardData: dashboardData)
        analyzeImprovementTrends(dashboardData: dashboardData)
        
        // Sort insights by confidence
        insights.sort { $0.confidence > $1.confidence }
        
        isAnalyzing = false
    }
    
    // MARK: - Temperature Correlation
    
    private func analyzeTemperatureCorrelation(
        dashboardData: [DashboardDayData],
        temperatureData: [TemperatureSample]
    ) {
        guard !temperatureData.isEmpty else { return }
        
        let calendar = Calendar.current
        var tempSleepPairs: [(temp: Double, sleep: Double)] = []
        
        for day in dashboardData {
            // Get temperature samples for this day
            let dayTemps = temperatureData.filter { sample in
                calendar.isDate(sample.date, inSameDayAs: day.date)
            }
            
            if !dayTemps.isEmpty {
                let avgTemp = dayTemps.reduce(0.0) { $0 + $1.temperature } / Double(dayTemps.count)
                tempSleepPairs.append((temp: avgTemp, sleep: day.sleepHours))
            }
        }
        
        guard tempSleepPairs.count >= 5 else { return }
        
        // Calculate correlation
        let avgTemp = tempSleepPairs.reduce(0.0) { $0 + $1.temp } / Double(tempSleepPairs.count)
        let avgSleep = tempSleepPairs.reduce(0.0) { $0 + $1.sleep } / Double(tempSleepPairs.count)
        
        // Simple correlation analysis
        let highTempLowSleep = tempSleepPairs.filter { $0.temp > avgTemp && $0.sleep < avgSleep }.count
        let lowTempHighSleep = tempSleepPairs.filter { $0.temp < avgTemp && $0.sleep > avgSleep }.count
        
        let correlationStrength = Double(highTempLowSleep + lowTempHighSleep) / Double(tempSleepPairs.count)
        
        if correlationStrength > 0.5 {
            let message = "Your body temperature patterns show a correlation with sleep quality"
            let suggestion = "Maintain a cool bedroom temperature (60-67°F) for optimal sleep. Consider using breathable bedding."
            
            insights.append(SleepInsight(
                type: .temperatureCorrelation,
                message: message,
                suggestion: suggestion,
                confidence: correlationStrength
            ))
        }
    }
    
    // MARK: - Heart Rate Analysis
    
    private func analyzeHeartRatePatterns(
        dashboardData: [DashboardDayData],
        heartRateData: [HeartRateSample]
    ) {
        guard !heartRateData.isEmpty else { return }
        
        let calendar = Calendar.current
        var hrSleepPairs: [(hr: Double, sleep: Double, quality: Int)] = []
        
        for day in dashboardData {
            // Get heart rate samples during sleep hours (assuming 10 PM - 6 AM)
            let dayStart = calendar.startOfDay(for: day.date)
            let sleepStart = calendar.date(byAdding: .hour, value: 22, to: dayStart)!
            let sleepEnd = calendar.date(byAdding: .hour, value: 30, to: dayStart)! // Next day 6 AM
            
            let sleepHR = heartRateData.filter { sample in
                sample.date >= sleepStart && sample.date <= sleepEnd
            }
            
            if !sleepHR.isEmpty {
                let avgHR = sleepHR.reduce(0.0) { $0 + $1.bpm } / Double(sleepHR.count)
                hrSleepPairs.append((hr: avgHR, sleep: day.sleepHours, quality: day.sleepQualityScore))
            }
        }
        
        guard hrSleepPairs.count >= 5 else { return }
        
        // Analyze heart rate variability during sleep
        let avgHR = hrSleepPairs.reduce(0.0) { $0 + $1.hr } / Double(hrSleepPairs.count)
        
        // Lower resting heart rate during sleep generally indicates better recovery
        let lowHRHighQuality = hrSleepPairs.filter { $0.hr < avgHR && $0.quality > 70 }.count
        let highHRLowQuality = hrSleepPairs.filter { $0.hr > avgHR && $0.quality < 70 }.count
        
        let correlationStrength = Double(lowHRHighQuality + highHRLowQuality) / Double(hrSleepPairs.count)
        
        if correlationStrength > 0.5 {
            let message = "Your heart rate during sleep correlates with sleep quality"
            var suggestion = ""
            
            if avgHR > 70 {
                suggestion = "Your average sleeping heart rate is elevated. Try relaxation techniques before bed, such as meditation sounds or deep breathing."
            } else {
                suggestion = "Your sleeping heart rate is healthy. Continue your current sleep routine to maintain good recovery."
            }
            
            insights.append(SleepInsight(
                type: .heartRatePattern,
                message: message,
                suggestion: suggestion,
                confidence: correlationStrength
            ))
        }
    }
    
    // MARK: - Trip Impact Analysis
    
    private func analyzeTripImpact(dashboardData: [DashboardDayData]) {
        let daysWithTrips = dashboardData.filter { $0.tripCount > 0 }
        let daysWithoutTrips = dashboardData.filter { $0.tripCount == 0 }
        
        guard daysWithTrips.count >= 3, daysWithoutTrips.count >= 3 else { return }
        
        let avgSleepWithTrips = daysWithTrips.reduce(0.0) { $0 + $1.sleepHours } / Double(daysWithTrips.count)
        let avgSleepWithoutTrips = daysWithoutTrips.reduce(0.0) { $0 + $1.sleepHours } / Double(daysWithoutTrips.count)
        
        let avgQualityWithTrips = daysWithTrips.reduce(0) { $0 + $1.sleepQualityScore } / daysWithTrips.count
        let avgQualityWithoutTrips = daysWithoutTrips.reduce(0) { $0 + $1.sleepQualityScore } / daysWithoutTrips.count
        
        let sleepDifference = abs(avgSleepWithTrips - avgSleepWithoutTrips)
        let qualityDifference = abs(avgQualityWithTrips - avgQualityWithoutTrips)
        
        if sleepDifference > 0.5 || qualityDifference > 15 {
            var message = ""
            var suggestion = ""
            var confidence = 0.0
            
            if avgSleepWithTrips < avgSleepWithoutTrips {
                let percentDrop = ((avgSleepWithoutTrips - avgSleepWithTrips) / avgSleepWithoutTrips) * 100
                message = String(format: "Your sleep drops by %.0f%% on days with trips", percentDrop)
                suggestion = "Try meditation sounds 30 minutes before bed on trip days to help you wind down and improve sleep quality."
                confidence = min(0.9, sleepDifference / 2.0)
            } else {
                message = "Interestingly, you sleep better on days with trips"
                suggestion = "Your active lifestyle supports good sleep. Keep maintaining regular physical activity."
                confidence = min(0.8, sleepDifference / 2.0)
            }
            
            insights.append(SleepInsight(
                type: .tripImpact,
                message: message,
                suggestion: suggestion,
                confidence: confidence
            ))
        }
    }
    
    // MARK: - App Usage Impact Analysis
    
    private func analyzeAppUsageImpact(dashboardData: [DashboardDayData]) {
        let correlation = appUsageTracker.getUsageCorrelation(with: dashboardData)
        
        if correlation.strength > 0.4 {
            let message = "High app usage correlates with reduced sleep quality"
            let suggestion = "Try limiting app usage 1-2 hours before bedtime. Use meditation sounds instead to help you relax."
            
            insights.append(SleepInsight(
                type: .appUsageImpact,
                message: message,
                suggestion: suggestion,
                confidence: correlation.strength
            ))
        }
    }
    
    // MARK: - Improvement Trends
    
    private func analyzeImprovementTrends(dashboardData: [DashboardDayData]) {
        guard dashboardData.count >= 14 else { return }
        
        // Split data into two halves
        let midpoint = dashboardData.count / 2
        let firstHalf = Array(dashboardData[0..<midpoint])
        let secondHalf = Array(dashboardData[midpoint...])
        
        let avgSleepFirst = firstHalf.reduce(0.0) { $0 + $1.sleepHours } / Double(firstHalf.count)
        let avgSleepSecond = secondHalf.reduce(0.0) { $0 + $1.sleepHours } / Double(secondHalf.count)
        
        let avgQualityFirst = firstHalf.reduce(0) { $0 + $1.sleepQualityScore } / firstHalf.count
        let avgQualitySecond = secondHalf.reduce(0) { $0 + $1.sleepQualityScore } / secondHalf.count
        
        let sleepImprovement = avgSleepSecond - avgSleepFirst
        let qualityImprovement = avgQualitySecond - avgQualityFirst
        
        if sleepImprovement > 0.5 || qualityImprovement > 10 {
            let message = "Great progress! Your sleep is improving over time"
            let suggestion = "Keep up your current sleep routine. You're on track to achieving well-balanced rest."
            
            insights.append(SleepInsight(
                type: .improvement,
                message: message,
                suggestion: suggestion,
                confidence: 0.85
            ))
        } else if sleepImprovement < -0.5 || qualityImprovement < -10 {
            let message = "Your sleep quality has declined recently"
            let suggestion = "Review your sleep habits. Try establishing a consistent bedtime routine with meditation sounds."
            
            insights.append(SleepInsight(
                type: .improvement,
                message: message,
                suggestion: suggestion,
                confidence: 0.80
            ))
        }
    }
    
    // MARK: - Sleep Score Calculation
    
    /// Calculate overall sleep score based on multiple factors
    func calculateSleepScore(for data: [DashboardDayData]) -> SleepScore {
        guard !data.isEmpty else {
            return SleepScore(overall: 0, duration: 0, consistency: 0, quality: 0)
        }
        
        // Duration score (0-100)
        let avgSleep = data.reduce(0.0) { $0 + $1.sleepHours } / Double(data.count)
        let durationScore = calculateDurationScore(avgSleep)
        
        // Consistency score (0-100)
        let consistencyScore = calculateConsistencyScore(data)
        
        // Quality score (0-100)
        let avgQuality = data.reduce(0) { $0 + $1.sleepQualityScore } / data.count
        let qualityScore = avgQuality
        
        // Overall score (weighted average)
        let overall = Int((Double(durationScore) * 0.35) + (Double(consistencyScore) * 0.35) + (Double(qualityScore) * 0.30))
        
        return SleepScore(
            overall: overall,
            duration: durationScore,
            consistency: consistencyScore,
            quality: qualityScore
        )
    }
    
    private func calculateDurationScore(_ avgSleep: Double) -> Int {
        if avgSleep >= 7 && avgSleep <= 9 {
            return 100
        } else if avgSleep >= 6 && avgSleep < 7 {
            return 70
        } else if avgSleep > 9 && avgSleep <= 10 {
            return 80
        } else if avgSleep >= 5 && avgSleep < 6 {
            return 50
        } else {
            return 30
        }
    }
    
    private func calculateConsistencyScore(_ data: [DashboardDayData]) -> Int {
        guard data.count > 1 else { return 100 }
        
        let sleepHours = data.map { $0.sleepHours }
        let avgSleep = sleepHours.reduce(0.0, +) / Double(sleepHours.count)
        
        // Calculate standard deviation
        let variance = sleepHours.reduce(0.0) { $0 + pow($1 - avgSleep, 2) } / Double(sleepHours.count)
        let stdDev = sqrt(variance)
        
        // Lower standard deviation = higher consistency
        if stdDev < 0.5 {
            return 100
        } else if stdDev < 1.0 {
            return 80
        } else if stdDev < 1.5 {
            return 60
        } else if stdDev < 2.0 {
            return 40
        } else {
            return 20
        }
    }
}

// MARK: - Sleep Insight Model

struct SleepInsight: Identifiable {
    let id = UUID()
    let type: InsightType
    let message: String
    let suggestion: String
    let confidence: Double // 0.0 to 1.0
    
    var confidencePercentage: Int {
        return Int(confidence * 100)
    }
    
    var icon: String {
        switch type {
        case .temperatureCorrelation: return "thermometer.medium"
        case .heartRatePattern: return "heart.fill"
        case .tripImpact: return "car.fill"
        case .appUsageImpact: return "iphone"
        case .improvement: return "chart.line.uptrend.xyaxis"
        }
    }
    
    var color: String {
        switch type {
        case .temperatureCorrelation: return "blue"
        case .heartRatePattern: return "red"
        case .tripImpact: return "purple"
        case .appUsageImpact: return "orange"
        case .improvement: return "green"
        }
    }
}

enum InsightType {
    case temperatureCorrelation
    case heartRatePattern
    case tripImpact
    case appUsageImpact
    case improvement
}

// MARK: - Sleep Score Model

struct SleepScore {
    let overall: Int // 0-100
    let duration: Int // 0-100
    let consistency: Int // 0-100
    let quality: Int // 0-100
    
    var grade: String {
        switch overall {
        case 90...100: return "A+"
        case 80..<90: return "A"
        case 70..<80: return "B"
        case 60..<70: return "C"
        case 50..<60: return "D"
        default: return "F"
        }
    }
    
    var description: String {
        switch overall {
        case 90...100: return "Excellent"
        case 80..<90: return "Very Good"
        case 70..<80: return "Good"
        case 60..<70: return "Fair"
        case 50..<60: return "Poor"
        default: return "Needs Improvement"
        }
    }
}

