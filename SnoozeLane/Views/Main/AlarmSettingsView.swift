import AVFoundation
import AudioToolbox
import SwiftUI

struct AlarmSettingsView: View {
    @EnvironmentObject var progressViewModel: TripProgressViewModel
    @Binding var isPresented: Bool
    @Binding var alarmDistance: Double
    var onConfirm: () -> Void
    @EnvironmentObject var locationViewModel: LocationSearchViewModel
    @EnvironmentObject var locationManager: LocationManager
    @State private var selectedSoundIndex: Int?
    @State private var isAlarmConfirmed = false

    var body: some View {
        VStack {
            HStack {
                Text("Alarm Settings")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundColor(Color("1"))
            }
            .padding(.horizontal)
            .padding(.top, 32)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer()

            AlarmDistanceView(alarmDistance: $alarmDistance)
                .environmentObject(progressViewModel)
                .padding(.top, 20)

            Spacer()

            Button(action: {
                isAlarmConfirmed = true
                progressViewModel.alarmDistanceThreshold = alarmDistance

                // Notify TripProgressViewModel to update its alarm distance threshold with the exact value from alarm setup
                NotificationCenter.default.post(
                    name: .alarmDistanceChanged, object: nil,
                    userInfo: ["alarmDistance": alarmDistance])

                print(
                    "🔔 AlarmSettingsView: Confirmed alarm distance \(alarmDistance)m, notified TripProgressViewModel"
                )
            }) {
                Text("Confirm Alarm")
                    .fontWeight(.bold)
                    .frame(width: UIScreen.main.bounds.width - 32, height: 50)
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [Color("MainOrange"), .orange]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(10)
                    .foregroundColor(Color(.white))
            }
        }
        .onAppear {
            isAlarmConfirmed = false  // Reset the confirmation state when the view appears

            // Load the default alarm radius from UserDefaults when the view appears
            let defaultRadius = UserDefaults.standard.double(forKey: "defaultAlarmRadiusMeters")
            if defaultRadius > 0 {
                alarmDistance = defaultRadius
                print("🔔 AlarmSettingsView loaded default radius: \(defaultRadius)m")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .defaultAlarmRadiusChanged)) {
            notification in
            if let userInfo = notification.userInfo, let newRadius = userInfo["radius"] as? Double {
                // Update the alarm distance to match the new default
                alarmDistance = newRadius
                print("🔔 AlarmSettingsView updated to new default radius: \(newRadius)m")

                // Update the circle overlay if we have a coordinate
                if let coordinate = locationViewModel.selectedSnoozeLaneLocation?.coordinate {
                    NotificationCenter.default.post(
                        name: .updateCircle,
                        object: ["coordinate": coordinate, "radius": newRadius])
                }
            }
        }
    }
}

struct AlarmDistanceView: View {
    @EnvironmentObject var progressViewModel: TripProgressViewModel
    @EnvironmentObject var locationViewModel: LocationSearchViewModel
    @EnvironmentObject var locationManager: LocationManager
    @Binding var alarmDistance: Double
    @StateObject private var distanceFormatter = DistanceFormattingManager.shared

    var body: some View {
        VStack {
            VStack(alignment: .center) {
                Text("Alarm Distance From Destination (\(distanceFormatter.selectedUnit.shortName))")
                    .font(.headline)
                    .foregroundColor(Color("1"))

                Text(distanceFormatter.formatAlarmRadius(alarmDistance))
                    .font(.title)
                    .foregroundColor(Color("1"))
            }

            Slider(
                value: Binding(
                    get: { distanceFormatter.getSliderValue(from: alarmDistance) },
                    set: { newValue in
                        alarmDistance = distanceFormatter.getMeters(from: newValue)
                    }
                ),
                in: distanceFormatter.getSliderMinimum()...distanceFormatter.getSliderMaximum(),
                step: distanceFormatter.getSliderStepSize()
            )
                .padding(.horizontal)
                .accentColor(.orange)
                .onChange(of: alarmDistance) { _, newValue in
                    if let coordinate = locationViewModel.selectedSnoozeLaneLocation?.coordinate {
                        NotificationCenter.default.post(
                            name: .updateCircle,
                            object: ["coordinate": coordinate, "radius": newValue])
                    }

                    // Notify TripProgressViewModel to update its alarm distance threshold in real-time with the exact value
                    NotificationCenter.default.post(
                        name: .alarmDistanceChanged, object: nil,
                        userInfo: ["alarmDistance": newValue])

                    print(
                        "🔔 AlarmSettingsView: Slider changed to \(newValue)m, notified TripProgressViewModel"
                    )

                    // Haptic feedback on value change
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                }

            HStack {
                Text(distanceFormatter.formatDistance(distanceFormatter.convertToMeters(distanceFormatter.getSliderMinimum()), includeUnit: true))
                    .font(.caption)
                    .foregroundColor(.gray)
                Spacer()
                Text(distanceFormatter.formatDistance(distanceFormatter.convertToMeters(distanceFormatter.getSliderMaximum()), includeUnit: true))
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .padding(.horizontal)
        }
    }

}

struct AlarmSettingsView_Previews: PreviewProvider {
    @State static var isShowingAlarmSettingsView = true

    static var previews: some View {
        AlarmSettingsView(
            isPresented: .constant(true), alarmDistance: .constant(1609.34), onConfirm: {})
    }
}
