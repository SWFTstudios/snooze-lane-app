import MapKit
import SwiftUI

struct QuickDestinationsListView: View {
    @ObservedObject var quickDestinationsManager: QuickDestinationsManager
    @State private var showAddDestination = false
    @State private var editingDestination: QuickDestination?
    @State private var showEditDestination = false
    let onDestinationSelected: ((QuickDestination) -> Void)?

    init(
        quickDestinationsManager: QuickDestinationsManager,
        onDestinationSelected: ((QuickDestination) -> Void)? = nil
    ) {
        self.quickDestinationsManager = quickDestinationsManager
        self.onDestinationSelected = onDestinationSelected
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Quick Destinations")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Spacer()

                        // Add Destination Button
                        Button(action: {
                            print("Add Destination button tapped in QuickDestinationsListView!")
                            showAddDestination = true
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundColor(.green)
                                Text("Add Destination")
                                    .foregroundColor(.green)
                                    .fontWeight(.medium)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    Text("Your frequently visited places")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                // Destinations List
                if quickDestinationsManager.quickDestinations.isEmpty {
                    EmptyStateView()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(quickDestinationsManager.quickDestinations) { destination in
                                QuickDestinationRow(
                                    destination: destination,
                                    action: {
                                        // Handle destination selection - navigate back to map with selected destination
                                        if let onDestinationSelected = onDestinationSelected {
                                            onDestinationSelected(destination)
                                        } else {
                                            // Default behavior when no callback is provided
                                            print("Destination selected: \(destination.title)")
                                        }
                                    },
                                    onEdit: {
                                        editingDestination = destination
                                        showEditDestination = true
                                    },
                                    onDelete: {
                                        deleteDestination(destination)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }

                Spacer()
            }
            .navigationTitle("Quick Destinations")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Cancel") {
                    // Dismiss the view
                    // This will work when presented as a sheet
                }
                .foregroundColor(.white)
            )
            .opalBackground()
        }
        .onAppear {
            print("QuickDestinationsListView appeared")
            print("showAddDestination state: \(showAddDestination)")
        }
        .sheet(isPresented: $showAddDestination) {
            QuickDestinationEditView(quickDestinationsManager: quickDestinationsManager)
        }
        .sheet(isPresented: $showEditDestination) {
            if let destination = editingDestination {
                QuickDestinationEditView(
                    quickDestinationsManager: quickDestinationsManager,
                    editingDestination: destination
                )
            }
        }
    }

    private func deleteDestination(_ destination: QuickDestination) {
        Task {
            try await quickDestinationsManager.deleteQuickDestination(destination)
        }
    }
}

// MARK: - Empty State View
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "mappin.circle")
                .font(.system(size: 64))
                .foregroundColor(.white.opacity(0.6))

            Text("No Quick Destinations")
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundColor(.white)

            Text("Add your frequently visited places to get started")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    QuickDestinationsListView(quickDestinationsManager: QuickDestinationsManager.shared)
}
