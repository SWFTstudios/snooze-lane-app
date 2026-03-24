import CoreLocation
import MapKit
import SwiftUI

// MARK: - Search Manager

class DestinationSearchManager: NSObject, ObservableObject {
    @Published var searchResults: [MKLocalSearchCompletion] = []

    private let searchCompleter = MKLocalSearchCompleter()

    override init() {
        super.init()
        setupSearchCompleter()
    }

    private func setupSearchCompleter() {
        searchCompleter.delegate = self
        if #available(iOS 13.0, *) {
            searchCompleter.resultTypes = [.address, .pointOfInterest]
        }
    }

    func search(query: String) {
        searchCompleter.queryFragment = query
    }
}

extension DestinationSearchManager: MKLocalSearchCompleterDelegate {
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        DispatchQueue.main.async {
            self.searchResults = completer.results
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        print("Search completer error: \(error)")
    }
}

// MARK: - Main View

struct QuickDestinationEditView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var quickDestinationsManager: QuickDestinationsManager

    let editingDestination: QuickDestination?
    let searchResult: MKLocalSearchCompletion?

    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var selectedCoordinate: CLLocationCoordinate2D?
    @State private var selectedCategory: QuickDestinationCategory = .home

    // Search functionality
    @State private var searchText: String = ""
    @State private var showSearchResults: Bool = false
    @StateObject private var searchManager = DestinationSearchManager()

    init(
        quickDestinationsManager: QuickDestinationsManager,
        editingDestination: QuickDestination? = nil, searchResult: MKLocalSearchCompletion? = nil
    ) {
        self.quickDestinationsManager = quickDestinationsManager
        self.editingDestination = editingDestination
        self.searchResult = searchResult
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search Bar Section
                VStack(spacing: 16) {
                    Text(
                        editingDestination != nil
                            ? "Edit destination or search for a new location"
                            : "Search for a destination"
                    )
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Show current destination info when editing
                    if let editingDestination = editingDestination {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(.blue)
                                Text("Current Destination:")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(editingDestination.title)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text(editingDestination.subtitle)
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(0.8))

                                // Show current category
                                HStack(spacing: 6) {
                                    Image(systemName: editingDestination.category.icon)
                                        .foregroundColor(editingDestination.color)
                                        .font(.caption)
                                    Text(editingDestination.category.displayName)
                                        .font(.caption)
                                        .foregroundColor(editingDestination.color)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(editingDestination.color.opacity(0.2))
                                .cornerRadius(8)
                            }
                            .padding(.leading, 24)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                        )
                    }

                    // Search Bar
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.title2)
                            .foregroundColor(.gray)

                        TextField("Search destinations...", text: $searchText)
                            .font(.system(size: 18, weight: .medium))
                            .textFieldStyle(PlainTextFieldStyle())
                            .onChange(of: searchText) { _, newValue in
                                searchManager.search(query: newValue)
                                showSearchResults = !newValue.isEmpty
                            }

                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                                searchManager.search(query: "")
                                showSearchResults = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 16)

                if showSearchResults && !searchManager.searchResults.isEmpty {
                    // Search Results
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(searchManager.searchResults, id: \.self) { result in
                                Button(action: {
                                    selectSearchResult(result)
                                }) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(result.title)
                                                    .font(.headline)
                                                    .foregroundColor(.white)
                                                    .frame(maxWidth: .infinity, alignment: .leading)

                                                if !result.subtitle.isEmpty {
                                                    Text(result.subtitle)
                                                        .font(.subheadline)
                                                        .foregroundColor(.white.opacity(0.8))
                                                        .frame(
                                                            maxWidth: .infinity, alignment: .leading
                                                        )
                                                }
                                            }

                                            Spacer()

                                            Image(systemName: "arrow.up.right")
                                                .foregroundColor(.white.opacity(0.6))
                                                .font(.system(size: 14))
                                        }
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                    }
                                }
                                .buttonStyle(PlainButtonStyle())

                                Divider()
                                    .background(Color.white.opacity(0.2))
                            }
                        }
                    }
                    .background(Color.white.opacity(0.08))
                } else if !showSearchResults {
                    // Form Section (only show when not searching)
                    ScrollView {
                        VStack(spacing: 20) {
                            // Title Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Name")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                TextField("Enter destination name", text: $title)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                    .background(Color.white)
                                    .cornerRadius(8)
                            }

                            // Subtitle Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Address")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                TextField("Enter address or description", text: $subtitle)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                    .background(Color.white)
                                    .cornerRadius(8)
                            }

                            // Category Selection
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Category")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(QuickDestinationCategory.allCases, id: \.self) {
                                            category in
                                            CategoryButton(
                                                category: category,
                                                isSelected: selectedCategory == category,
                                                onTap: { selectedCategory = category }
                                            )
                                        }
                                    }
                                    .padding(.horizontal, 4)
                                }
                            }

                            // Location Status
                            if selectedCoordinate != nil {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Location")
                                        .font(.headline)
                                        .foregroundColor(.white)

                                    HStack {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                        Text("Location Selected")
                                            .foregroundColor(.white)
                                        Spacer()
                                    }
                                    .padding()
                                    .background(Color.white.opacity(0.08))
                                    .cornerRadius(8)
                                }
                            }

                            Spacer(minLength: 100)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                    }
                }

                if !showSearchResults {
                    Spacer()

                    // Save Button (only show when not searching)
                    Button(action: saveDestination) {
                        HStack(spacing: 8) {
                            Image(
                                systemName: editingDestination != nil
                                    ? "pencil.circle.fill" : "plus.circle.fill")
                            Text(
                                editingDestination != nil ? "Update Destination" : "Add Destination"
                            )
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            canSave
                                ? (editingDestination != nil ? Color.orange : Color.blue)
                                : Color.gray
                        )
                        .cornerRadius(8)
                    }
                    .disabled(!canSave)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
            .opalBackground()
            .navigationTitle(editingDestination != nil ? "Edit Destination" : "Add Destination")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .onAppear {
            // Initialize with editing destination if provided
            if let editingDestination = editingDestination {
                print("🎯 EDITING MODE: Initializing with destination: \(editingDestination.title)")
                title = editingDestination.title
                subtitle = editingDestination.subtitle
                selectedCoordinate = CLLocationCoordinate2D(
                    latitude: editingDestination.latitude,
                    longitude: editingDestination.longitude
                )
                selectedCategory = editingDestination.category

                // Hide search results initially when editing
                showSearchResults = false
            } else {
                print("➕ ADD MODE: Creating new destination")
            }
        }
    }

    private var canSave: Bool {
        !title.isEmpty && !subtitle.isEmpty && selectedCoordinate != nil
    }

    // MARK: - Search Methods

    private func selectSearchResult(_ result: MKLocalSearchCompletion) {
        // Auto-populate the name and address fields
        title = result.title
        subtitle = result.subtitle

        // Clear search
        searchText = ""
        showSearchResults = false

        // Fetch coordinates for the selected result
        fetchCoordinates(for: result)
    }

    private func fetchCoordinates(for result: MKLocalSearchCompletion) {
        let request = MKLocalSearch.Request(completion: result)
        let search = MKLocalSearch(request: request)

        search.start { response, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("Error fetching coordinates: \(error)")
                    return
                }

                guard let coordinate = response?.mapItems.first?.placemark.coordinate else {
                    print("No coordinate found for result")
                    return
                }

                self.selectedCoordinate = coordinate
            }
        }
    }

    private func saveDestination() {
        guard let coordinate = selectedCoordinate else { return }

        if let editingDestination = editingDestination {
            // Update existing destination
            let updatedDestination = QuickDestination(
                id: editingDestination.id,
                title: title,
                subtitle: subtitle,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                icon: selectedCategory.icon,
                colorHex: selectedCategory.color,
                category: selectedCategory
            )

            Task {
                try await quickDestinationsManager.updateQuickDestination(updatedDestination)
            }
        } else {
            // Add new destination
            let newDestination = QuickDestination(
                title: title,
                subtitle: subtitle,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                icon: selectedCategory.icon,
                colorHex: selectedCategory.color,
                category: selectedCategory
            )

            Task {
                try await quickDestinationsManager.addQuickDestination(newDestination)
            }
        }

        dismiss()
    }
}

// MARK: - Category Button
struct CategoryButton: View {
    let category: QuickDestinationCategory
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                Image(systemName: category.icon)
                    .font(.title2)
                    .foregroundColor(isSelected ? .white : Color(hex: category.color) ?? .blue)

                Text(category.displayName)
                    .font(.caption)
                    .foregroundColor(isSelected ? .white : Color(hex: category.color) ?? .blue)
            }
            .frame(width: 80, height: 80)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        isSelected ? Color(hex: category.color) ?? .blue : Color.white.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? Color.clear : Color(hex: category.color) ?? .blue, lineWidth: 2
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    QuickDestinationEditView(quickDestinationsManager: QuickDestinationsManager.shared)
}
