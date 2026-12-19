//
//  LocationSearchActivationView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

import SwiftUI

struct LocationSearchActivationView: View {
    @Binding var mapState: MapViewState
    
    var body: some View {
        Button { mapState = .searchingForLocation } label: {
            Label("Find your stop", systemImage: "magnifyingglass")
                .font(.headline).frame(maxWidth: .infinity, alignment: .leading).opalCard()
        }.padding(.horizontal)
    }
}

struct LocationSearchActivationView_Previews: PreviewProvider {
    static var previews: some View {
        LocationSearchActivationView(mapState: .constant(.noInput))
    }
}
