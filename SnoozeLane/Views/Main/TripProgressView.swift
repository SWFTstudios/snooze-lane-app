//
//  TripProgressView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

import AVFoundation
import AudioToolbox
import CoreLocation
import SwiftUI
import UserNotifications

struct TripProgressView: View {

  @Binding var mapState: MapViewState
  @EnvironmentObject var locationViewModel: LocationSearchViewModel
  @EnvironmentObject var progressViewModel: TripProgressViewModel
  @State var distance: Double
  @Binding var isActive: Bool

  var body: some View {
    TripProgressCard(
      title: locationViewModel.selectedSnoozeLaneLocation?.title ?? "Your stop",
      onEndTrip: {
        progressViewModel.stopTrip()
        locationViewModel.selectedSnoozeLaneLocation = nil
        mapState = .noInput
        isActive = false
      }, tripProgressViewModel: progressViewModel
    )
    .opalBackground()
  }
}
