//
//  LocationSearchResultsCell.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

import SwiftUI
import MapKit

struct LocationSearchResultsCell: View {
    let title: String
    let subtitle: String
    let coordinate: CLLocationCoordinate2D?
    
    init(title: String, subtitle: String, coordinate: CLLocationCoordinate2D? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.coordinate = coordinate
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(Color.laneAccent).frame(width: 44, height: 44)
                .background(Color.laneAccent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(2)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal).padding(.vertical, 10)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

struct LocationSearchResultsCell_Previews: PreviewProvider {
    static var previews: some View {
        LocationSearchResultsCell(title: "Sample Location", subtitle: "123 Main St, City, State")
    }
}
