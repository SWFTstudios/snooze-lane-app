//
//  ContentView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

import SwiftUI

struct ContentView: View {
    
    @AppStorage("hasCompletedWalkthrough") var hasCompletedWalkthrough: Bool = false
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var trip: TripProgressViewModel
    @EnvironmentObject var loginViewModel: LoginViewModel
    
    var body: some View {
        
        Group {
            if !loginViewModel.status {
                // User is not logged in
                NavigationStack {
                    Login()
                        .navigationBarHidden(true)
                        .navigationBarBackButtonHidden(true)
                }
            } else if loginViewModel.status && !hasCompletedWalkthrough {
                // User is logged in but hasn't completed the walkthrough
                WalkthroughScreen()
                    
            } else if loginViewModel.status && hasCompletedWalkthrough {
                // User is logged in and has completed the walkthrough
                Home()
                    
            }
        }
        .onChange(of: loginViewModel.status) { _, signedIn in
            if !signedIn && trip.isStarted { trip.stopTrip() }
        }
        .onAppear { trip.restoreIfNeeded() }
        .fontDesign(.rounded)
        .tint(.laneAccent)
        .preferredColorScheme(.dark)
        .environmentObject(locationManager)
    }
}

#Preview {
    ContentView()
}
