//
//  AlertView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/29/24.
//

import SwiftUI

struct AlertView: View {
    var msg: String
    @Binding var show: Bool
    var body: some View {
        
        VStack(alignment: .leading, spacing: 16) {
            Label("Sign-in help", systemImage: "info.circle").font(.headline)
            Text(msg).font(.body)
            Button("Close") { show = false }.buttonStyle(OpalButtonStyle())
        }.opalCard().padding(24)
        .zIndex(5)
        // background dim...
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.7).ignoresSafeArea())
    }
}

