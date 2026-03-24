//
//  TripLimitModifier.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 9/22/25.
//

import SwiftUI

struct TripLimitModifier: ViewModifier {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @State private var showingTripLimit = false
    let action: () -> Void
    
    func body(content: Content) -> some View {
        content
            .onTapGesture {
                checkTripLimitAndExecute()
            }
            .sheet(isPresented: $showingTripLimit) {
                TripLimitView {
                    showingTripLimit = false
                }
            }
    }
    
    private func checkTripLimitAndExecute() {
        if subscriptionManager.canMakeTrip() {
            action()
        } else {
            showingTripLimit = true
        }
    }
}

struct TripLimitButtonModifier: ViewModifier {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @State private var showingTripLimit = false
    let action: () -> Void
    
    func body(content: Content) -> some View {
        content
            .onTapGesture {
                checkTripLimitAndExecute()
            }
            .sheet(isPresented: $showingTripLimit) {
                TripLimitView {
                    showingTripLimit = false
                }
            }
    }
    
    private func checkTripLimitAndExecute() {
        if subscriptionManager.canMakeTrip() {
            action()
        } else {
            showingTripLimit = true
        }
    }
}

// MARK: - View Extensions
extension View {
    func withTripLimitCheck(action: @escaping () -> Void) -> some View {
        self.modifier(TripLimitModifier(action: action))
    }
    
    func withTripLimitButton(action: @escaping () -> Void) -> some View {
        self.modifier(TripLimitButtonModifier(action: action))
    }
}

// MARK: - Trip Start Helper
struct TripStartHelper {
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @State private var showingTripLimit = false
    
    static func checkAndStartTrip(
        subscriptionManager: SubscriptionManager,
        showingTripLimit: Binding<Bool>,
        startAction: @escaping () -> Void
    ) {
        if subscriptionManager.canMakeTrip() {
            startAction()
        } else {
            showingTripLimit.wrappedValue = true
        }
    }
}
