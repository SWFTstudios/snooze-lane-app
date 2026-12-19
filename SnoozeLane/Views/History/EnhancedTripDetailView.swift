//
//  EnhancedTripDetailView.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import CoreLocation
import MapKit
import SwiftUI

struct EnhancedTripDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    @State private var mapRegion: MKCoordinateRegion
    @State private var showingFullMap = false

    init(trip: Trip) {
        self.trip = trip

        // Calculate map region to show both start and end locations
        let startCoord = CLLocationCoordinate2D(
            latitude: trip.origin.latitude, longitude: trip.origin.longitude)
        let endCoord = CLLocationCoordinate2D(
            latitude: trip.destination.latitude, longitude: trip.destination.longitude)

        // Calculate center point
        let centerLat = (startCoord.latitude + endCoord.latitude) / 2
        let centerLon = (startCoord.longitude + endCoord.longitude) / 2
        let center = CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon)

        // Calculate span to encompass both points with some padding
        let latDelta = abs(startCoord.latitude - endCoord.latitude) * 1.5 + 0.01
        let lonDelta = abs(startCoord.longitude - endCoord.longitude) * 1.5 + 0.01

        self._mapRegion = State(
            initialValue: MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(
                    latitudeDelta: max(latDelta, 0.01), longitudeDelta: max(lonDelta, 0.01))
            ))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Header with back button and title
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                    }

                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)

                // Trip Summary Section
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("Trip details", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.primary)

                        Spacer()
                    }
                    .padding(.horizontal, 20)

                    // Trip details
                    VStack(alignment: .leading, spacing: 8) {
                        Text(trip.startTime.formatted(date: .abbreviated, time: .omitted))
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        HStack(spacing: 8) {
                            Text("•")
                                .foregroundColor(.secondary)

                            Text(trip.formattedDistance)
                                .font(.subheadline)
                                .foregroundColor(.secondary)

                            Text("•")
                                .foregroundColor(.secondary)

                            Text(formatDuration(trip.duration))
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 20)

                // Map Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Route Map")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)

                        Spacer()

                        Button("View Full Map") {
                            showingFullMap = true
                        }
                        .font(.caption)
                        .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 20)

                    // Map with route
                    Map(
                        coordinateRegion: $mapRegion,
                        annotationItems: [
                            MapLocation(
                                id: "start",
                                coordinate: CLLocationCoordinate2D(
                                    latitude: trip.origin.latitude, longitude: trip.origin.longitude
                                ), title: trip.origin.name ?? "Start",
                                subtitle:
                                    "Departure: \(trip.startTime.formatted(date: .omitted, time: .shortened))",
                                isStart: true),
                            MapLocation(
                                id: "end",
                                coordinate: CLLocationCoordinate2D(
                                    latitude: trip.destination.latitude,
                                    longitude: trip.destination.longitude),
                                title: trip.destination.name ?? "End",
                                subtitle:
                                    "Arrival: \(trip.endTime.formatted(date: .omitted, time: .shortened))",
                                isStart: false),
                        ]
                    ) { location in
                        MapPin(
                            coordinate: location.coordinate, tint: location.isStart ? .blue : .red)
                    }
                    .frame(height: 200)
                    .cornerRadius(12)
                    .padding(.horizontal, 20)

                    // Map attribution
                    HStack {
                        Text("© OpenStreetMap")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 20)

                // Trip Sleep Data Section (replaces payment section)
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Trip Sleep Data")
                            .font(.headline)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)

                        Spacer()
                    }
                    .padding(.horizontal, 20)

                    // Sleep data card
                    VStack(spacing: 16) {
                        // Start Location Details
                        LocationDetailRow(
                            title: "Start Location",
                            location: trip.origin.name ?? "Unknown",
                            coordinate: CLLocationCoordinate2D(
                                latitude: trip.origin.latitude, longitude: trip.origin.longitude),
                            timestamp: trip.startTime
                        )

                        Divider()
                            .background(Color.gray.opacity(0.3))

                        // End Location Details
                        LocationDetailRow(
                            title: "End Location",
                            location: trip.destination.name ?? "Unknown",
                            coordinate: CLLocationCoordinate2D(
                                latitude: trip.destination.latitude,
                                longitude: trip.destination.longitude),
                            timestamp: trip.endTime
                        )

                        Divider()
                            .background(Color.gray.opacity(0.3))

                        // Trip Duration Details
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Trip Duration")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundColor(.primary)

                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Total Time")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text(formatDuration(trip.duration))
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                        .foregroundColor(.primary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("Distance")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text(trip.formattedDistance)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                        .foregroundColor(.primary)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 20)

                Spacer(minLength: 50)
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showingFullMap) {
            FullMapView(trip: trip)
        }
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) % 3600 / 60

        if hours > 0 {
            return "\(hours)h \(minutes)min"
        } else {
            return "\(minutes) min"
        }
    }
}

struct LocationDetailRow: View {
    let title: String
    let location: String
    let coordinate: CLLocationCoordinate2D
    let timestamp: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundColor(.primary)

            VStack(alignment: .leading, spacing: 4) {
                Text(location)
                    .font(.subheadline)
                    .foregroundColor(.primary)

                Text("\(timestamp.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(
                    "\(String(format: "%.6f", coordinate.latitude)), \(String(format: "%.6f", coordinate.longitude))"
                )
                .font(.caption)
                .foregroundColor(.secondary)
                .fontDesign(.monospaced)
            }
        }
    }
}

struct FullMapView: View {
    let trip: Trip
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Map(
                coordinateRegion: .constant(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(
                            latitude: (trip.origin.latitude + trip.destination.latitude) / 2,
                            longitude: (trip.origin.longitude + trip.destination.longitude) / 2
                        ),
                        span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
                    )),
                annotationItems: [
                    MapLocation(
                        id: "start",
                        coordinate: CLLocationCoordinate2D(
                            latitude: trip.origin.latitude, longitude: trip.origin.longitude),
                        title: trip.origin.name ?? "Start",
                        subtitle:
                            "Departure: \(trip.startTime.formatted(date: .omitted, time: .shortened))",
                        isStart: true),
                    MapLocation(
                        id: "end",
                        coordinate: CLLocationCoordinate2D(
                            latitude: trip.destination.latitude,
                            longitude: trip.destination.longitude),
                        title: trip.destination.name ?? "End",
                        subtitle:
                            "Arrival: \(trip.endTime.formatted(date: .omitted, time: .shortened))",
                        isStart: false),
                ]
            ) { location in
                MapPin(coordinate: location.coordinate, tint: location.isStart ? .blue : .red)
            }
            .navigationTitle("Trip Route")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct MapLocation: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let title: String
    let subtitle: String
    let isStart: Bool
}

struct EnhancedTripDetailView_Previews: PreviewProvider {
    static var previews: some View {
        let sampleTrip = Trip(
            startTime: Date().addingTimeInterval(-3600),
            endTime: Date(),
            origin: TripLocation(
                coordinate: CLLocationCoordinate2D(latitude: 40.7505, longitude: -73.9934),
                name: "Garment District"),
            destination: TripLocation(
                coordinate: CLLocationCoordinate2D(latitude: 40.7336, longitude: -74.0027),
                name: "West Village"),
            distance: 5070,  // 3.15 miles in meters
            duration: 1320,  // 22 minutes
            alarmRadius: 500,
            callMade: false,
            transportationMode: "driving",
            estimatedRestTime: nil
        )

        EnhancedTripDetailView(trip: sampleTrip)
    }
}
