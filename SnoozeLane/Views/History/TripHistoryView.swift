//
//  TripHistoryView.swift
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

import FirebaseAuth
import MapKit
import SwiftUI

struct TripHistoryView: View {
    @StateObject private var tripHistoryManager = TripHistoryManager.shared
    @StateObject private var storageManager = TripLogStorageManager.shared
    @StateObject private var themeManager = ThemeManager.shared

    @State private var showingCloudSync = false
    @State private var showingExportOptions = false
    @State private var showingSleepDashboard = false
    @State private var showingFilters = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header with sync status
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Trip history")
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundColor(.white)

                            if tripHistoryManager.isSyncingWithCloud {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                    Text("Syncing trips...")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                }
                            } else if Auth.auth().currentUser != nil {
                                if tripHistoryManager.cloudTrips.count
                                    < tripHistoryManager.allCloudTrips.count
                                {
                                    Text(
                                        "Showing \(tripHistoryManager.cloudTrips.count) of \(tripHistoryManager.allCloudTrips.count) trips"
                                    )
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.8))
                                } else {
                                    Text("\(tripHistoryManager.allCloudTrips.count) trips synced")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                }
                            }
                        }

                        Spacer()

                        // Sync, filter and export buttons
                        HStack(spacing: 12) {
                            if Auth.auth().currentUser != nil {
                                Button(action: {
                                    Task {
                                        await tripHistoryManager.forceSyncWithCloud()
                                    }
                                }) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.title3)
                                        .foregroundColor(.blue)
                                }
                                .disabled(tripHistoryManager.isSyncingWithCloud)
                            }

                            if FeatureFlags.shared.tripLogsDataSource == .firestore {
                                Button(action: { showingFilters = true }) {
                                    Image(systemName: "line.3.horizontal.decrease.circle")
                                        .font(.title3)
                                        .foregroundColor(.blue)
                                }
                            }

                            Button(action: {
                                showingSleepDashboard = true
                            }) {
                                Image(systemName: "bed.double.fill")
                                    .font(.title3)
                                    .foregroundColor(.purple)
                            }

                            Button(action: {
                                showingExportOptions = true
                            }) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.title3)
                                    .foregroundColor(.blue)
                            }

                        }
                    }

                    // Error message
                    if let errorMessage = tripHistoryManager.syncErrorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundColor(.orange)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding()

                Divider()

                // Trip list - Show only cloud trips
                if tripHistoryManager.isSyncingWithCloud {
                    // Loading state
                    VStack(spacing: 24) {
                        Spacer()

                        ProgressView()
                            .scaleEffect(1.5)
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))

                        VStack(spacing: 8) {
                            Text("Loading Trips")
                                .font(.title3)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)

                            Text("Syncing with cloud...")
                                .font(.body)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        Spacer()
                    }
                    .padding()
                } else if tripHistoryManager.cloudTrips.isEmpty {
                    // Empty state (after sync is complete)
                    VStack(spacing: 16) {
                        Spacer()

                        Image(systemName: "icloud.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)

                        VStack(spacing: 8) {
                            Text("No trips yet")
                                .font(.title3)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)

                            Text("Complete your first trip to see it here")
                                .font(.body)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        Spacer()
                    }
                    .padding()
                } else {
                    // Trips list with pagination
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(
                                Array(tripHistoryManager.cloudTrips.enumerated()),
                                id: \.element.trip.id
                            ) { index, tripLog in
                                TripRowView(
                                    trip: tripLog.trip,
                                    isFromCloud: true
                                )
                                .onAppear {
                                    // Load more when reaching the last 3 items
                                    if index == tripHistoryManager.cloudTrips.count - 3 {
                                        tripHistoryManager.loadMoreTrips()
                                    }
                                }
                            }

                            // Loading indicator at bottom when loading more
                            if tripHistoryManager.isLoadingMore {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    Text("Loading more trips...")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .padding(.vertical, 16)
                            } else if !tripHistoryManager.hasMoreTrips
                                && tripHistoryManager.cloudTrips.count > 0
                            {
                                Text("All trips loaded")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                    .padding(.vertical, 16)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }
            }
            .opalBackground()
            .navigationBarHidden(true)
        }
        .sheet(isPresented: $showingExportOptions) {
            ExportOptionsView()
        }
        .sheet(isPresented: $showingFilters) {
            if FeatureFlags.shared.tripLogsDataSource == .firestore {
                FirestoreTripFiltersView()
            }
        }
        .sheet(isPresented: $showingSleepDashboard) {
            SleepDashboardView()
        }
        .task {
            if Auth.auth().currentUser != nil {
                // Automatically sync trips when view appears
                await tripHistoryManager.forceSyncWithCloud()
            }
        }
    }
}

private struct FirestoreTripFiltersView: View {
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var manager = TripHistoryManager.shared
    @State private var localStartDate: Date? = nil
    @State private var localEndDate: Date? = nil
    @State private var carSelected = false
    @State private var busSelected = false
    @State private var trainSelected = false
    @State private var newestFirst = true

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Date Range")) {
                    DatePicker(
                        "Start",
                        selection: Binding(
                            get: { localStartDate ?? Date() },
                            set: { localStartDate = $0 }
                        ), displayedComponents: .date)
                    Toggle(
                        "Enable Start Date",
                        isOn: Binding(
                            get: { localStartDate != nil },
                            set: { localStartDate = $0 ? Date() : nil }
                        ))
                    DatePicker(
                        "End",
                        selection: Binding(
                            get: { localEndDate ?? Date() },
                            set: { localEndDate = $0 }
                        ), displayedComponents: .date)
                    Toggle(
                        "Enable End Date",
                        isOn: Binding(
                            get: { localEndDate != nil },
                            set: { localEndDate = $0 ? Date() : nil }
                        ))
                }
                Section(header: Text("Transportation Modes")) {
                    Toggle("Car", isOn: $carSelected)
                    Toggle("Bus", isOn: $busSelected)
                    Toggle("Train", isOn: $trainSelected)
                }
                Section(header: Text("Sort")) {
                    Toggle("Newest First", isOn: $newestFirst)
                }
            }
            .navigationBarTitle("Filters", displayMode: .inline)
            .navigationBarItems(
                leading: Button("Cancel") { presentationMode.wrappedValue.dismiss() },
                trailing: Button("Apply") {
                    var modes: Set<String> = []
                    if carSelected { modes.insert("car") }
                    if busSelected { modes.insert("bus") }
                    if trainSelected { modes.insert("train") }
                    manager.startDateFilter = localStartDate
                    manager.endDateFilter = localEndDate
                    manager.selectedModes = modes
                    manager.sortNewestFirst = newestFirst
                    Task {
                        await manager.syncWithCloud()
                    }
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
    }
}

struct TripRowView: View {
    let trip: Trip
    let isFromCloud: Bool
    @State private var showingTripDetail = false
    @StateObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: {
            showingTripDetail = true
        }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(trip.destination.name ?? "Unknown Destination")
                                .font(.headline)
                                .lineLimit(1)
                                .foregroundColor(.white)

                            // All trips shown are from cloud, so always show cloud icon
                            Image(systemName: "icloud")
                                .font(.caption)
                                .foregroundColor(.blue)
                                .help("Stored in cloud")
                        }

                        Text(trip.startTime.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(trip.formattedDistance)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(.white)

                        Text(trip.formattedDuration)
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "car.fill")
                            .font(.caption)
                            .foregroundColor(.blue)
                        Text(trip.transportationMode.capitalized)
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        if trip.callMade {
                            HStack(spacing: 4) {
                                Image(systemName: "phone.fill")
                                    .font(.caption)
                                    .foregroundColor(.green)
                                Text("Call requested")
                                    .font(.caption)
                                    .foregroundColor(.green)
                            }
                        }

                        // Show alarm radius
                        HStack(spacing: 4) {
                            Image(systemName: "bell.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                            Text(trip.formattedAlarmRadius)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(Color.laneSurface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .buttonStyle(PlainButtonStyle())
        .sheet(isPresented: $showingTripDetail) {
            TripDetailView(trip: trip, isFromCloud: isFromCloud)
        }
    }
}

struct ExportOptionsView: View {
    @StateObject private var tripHistoryManager = TripHistoryManager.shared
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var themeManager = ThemeManager.shared

    // Date range selection
    @State private var startDate =
        Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var endDate = Date()
    @State private var showingDatePicker = false

    // Filtered trips based on date range
    private var filteredTrips: [TripLogData] {
        tripHistoryManager.cloudTrips.filter { tripLog in
            let tripDate = tripLog.trip.startTime
            return tripDate >= startDate && tripDate <= endDate
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Export Trip History")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .padding(.top)

                // Date Range Selection
                VStack(alignment: .leading, spacing: 12) {
                    Text("Date Range")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal)

                    VStack(spacing: 12) {
                        HStack {
                            Text("From:")
                                .foregroundColor(.gray)
                            Spacer()
                            Button(action: {
                                showingDatePicker = true
                            }) {
                                Text(startDate.formatted(date: .abbreviated, time: .omitted))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.laneSurface)
                                    .cornerRadius(8)
                            }
                        }

                        HStack {
                            Text("To:")
                                .foregroundColor(.gray)
                            Spacer()
                            Button(action: {
                                showingDatePicker = true
                            }) {
                                Text(endDate.formatted(date: .abbreviated, time: .omitted))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.laneSurface)
                                    .cornerRadius(8)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)
                .background(Color.laneSurface)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
                .padding(.horizontal)

                VStack(spacing: 16) {
                    // Export options (if authenticated)
                    if Auth.auth().currentUser != nil {
                        ExportOptionCard(
                            title: "Trips (JSON)",
                            subtitle: "\(filteredTrips.count) trips - Raw data",
                            icon: "doc.text",
                            action: {
                                // Export filtered trips as JSON
                                if let jsonData = tripHistoryManager.exportTripLogsAsJSON(
                                    trips: filteredTrips)
                                {
                                    let dateRange =
                                        "\(startDate.formatted(date: .abbreviated, time: .omitted))_to_\(endDate.formatted(date: .abbreviated, time: .omitted))"
                                    shareData(jsonData, filename: "trip-logs-\(dateRange).json")
                                }
                            }
                        )

                        ExportOptionCard(
                            title: "Trips (CSV)",
                            subtitle: "\(filteredTrips.count) trips - Spreadsheet format",
                            icon: "tablecells",
                            action: {
                                // Export filtered trips as CSV
                                let csv = tripHistoryManager.exportTripLogsAsCSV(
                                    trips: filteredTrips)
                                let dateRange =
                                    "\(startDate.formatted(date: .abbreviated, time: .omitted))_to_\(endDate.formatted(date: .abbreviated, time: .omitted))"
                                shareText(csv, filename: "trip-logs-\(dateRange).csv")
                            }
                        )

                        ExportOptionCard(
                            title: "Trips (Report)",
                            subtitle: "\(filteredTrips.count) trips - Human readable",
                            icon: "doc.text",
                            action: {
                                // Export filtered trips as readable report
                                let report = tripHistoryManager.exportTripLogsAsReport(
                                    trips: filteredTrips)
                                let dateRange =
                                    "\(startDate.formatted(date: .abbreviated, time: .omitted))_to_\(endDate.formatted(date: .abbreviated, time: .omitted))"
                                shareText(report, filename: "trip-report-\(dateRange).txt")
                            }
                        )

                        ExportOptionCard(
                            title: "Sleep Analytics",
                            subtitle: tripHistoryManager.healthKitAuthorized
                                ? "\(filteredTrips.count) trips - With HealthKit data"
                                : "\(filteredTrips.count) trips - Connect HealthKit for full analysis",
                            icon: tripHistoryManager.healthKitAuthorized
                                ? "bed.double.fill" : "bed.double",
                            action: {
                                if !tripHistoryManager.healthKitAuthorized {
                                    // Request HealthKit permission first
                                    tripHistoryManager.requestHealthKitPermission { success in
                                        if success {
                                            // Export with HealthKit data
                                            let analyticsReport =
                                                tripHistoryManager.exportSleepAnalyticsReport(
                                                    trips: filteredTrips)
                                            let dateRange =
                                                "\(startDate.formatted(date: .abbreviated, time: .omitted))_to_\(endDate.formatted(date: .abbreviated, time: .omitted))"
                                            shareText(
                                                analyticsReport,
                                                filename: "sleep-analytics-\(dateRange).txt")
                                        }
                                    }
                                } else {
                                    // Export sleep analytics report with HealthKit data
                                    let analyticsReport =
                                        tripHistoryManager.exportSleepAnalyticsReport(
                                            trips: filteredTrips)
                                    let dateRange =
                                        "\(startDate.formatted(date: .abbreviated, time: .omitted))_to_\(endDate.formatted(date: .abbreviated, time: .omitted))"
                                    shareText(
                                        analyticsReport,
                                        filename: "sleep-analytics-\(dateRange).txt")
                                }
                            }
                        )
                    } else {
                        Text("Sign in to export trips")
                            .font(.body)
                            .foregroundColor(.gray)
                            .padding()
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    presentationMode.wrappedValue.dismiss()
                }
            )
            .sheet(isPresented: $showingDatePicker) {
                DateRangePickerView(startDate: $startDate, endDate: $endDate)
            }
        }
    }

    private func shareText(_ text: String, filename: String = "trip-data.txt") {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

        do {
            try text.write(to: tempURL, atomically: true, encoding: .utf8)
            print("✅ File written successfully: \(tempURL.path)")

            // Add file attributes for better system recognition
            var attributes: [FileAttributeKey: Any] = [:]
            attributes[.type] = getFileType(for: filename)
            try FileManager.default.setAttributes(attributes, ofItemAtPath: tempURL.path)

            DispatchQueue.main.async {
                // Create a custom sharing message based on file type
                let shareMessage = createShareMessage(for: filename)
                let shareItems: [Any] = [shareMessage, tempURL]

                let activityVC = UIActivityViewController(
                    activityItems: shareItems,
                    applicationActivities: [CustomShareActivity()]
                )

                // Configure excluded activity types (optional - remove apps you don't want to show)
                activityVC.excludedActivityTypes = [
                    .addToReadingList,
                    .assignToContact,
                    .saveToCameraRoll,
                    .postToWeibo,
                ]

                // Configure for iPad
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView =
                        UIApplication.shared.connectedScenes
                        .compactMap { $0 as? UIWindowScene }
                        .first?.windows.first
                    popover.sourceRect = CGRect(
                        x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height / 2,
                        width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }

                // Find the topmost view controller to present from
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                    let window = windowScene.windows.first,
                    let rootViewController = window.rootViewController
                {

                    var topViewController = rootViewController
                    while let presentedViewController = topViewController.presentedViewController {
                        topViewController = presentedViewController
                    }

                    // Add completion handler to track sharing success
                    activityVC.completionWithItemsHandler = {
                        activityType, completed, returnedItems, error in
                        if completed {
                            print(
                                "✅ Successfully shared via \(activityType?.rawValue ?? "unknown")")
                        } else if let error = error {
                            print("❌ Share error: \(error)")
                        }
                    }

                    topViewController.present(activityVC, animated: true) {
                        print("✅ Share sheet presented successfully")
                    }
                }
            }
        } catch {
            print("❌ Error writing file: \(error)")
        }
    }

    private func shareData(_ data: Data, filename: String) {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

        do {
            try data.write(to: tempURL)
            print("✅ Data file written successfully: \(tempURL.path)")

            // Add file attributes for better system recognition
            var attributes: [FileAttributeKey: Any] = [:]
            attributes[.type] = getFileType(for: filename)
            try FileManager.default.setAttributes(attributes, ofItemAtPath: tempURL.path)

            DispatchQueue.main.async {
                // Create a custom sharing message based on file type
                let shareMessage = createShareMessage(for: filename)
                let shareItems: [Any] = [shareMessage, tempURL]

                let activityVC = UIActivityViewController(
                    activityItems: shareItems,
                    applicationActivities: [CustomShareActivity()]
                )

                // Configure excluded activity types (optional - remove apps you don't want to show)
                activityVC.excludedActivityTypes = [
                    .addToReadingList,
                    .assignToContact,
                    .saveToCameraRoll,
                    .postToWeibo,
                ]

                // Configure for iPad
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView =
                        UIApplication.shared.connectedScenes
                        .compactMap { $0 as? UIWindowScene }
                        .first?.windows.first
                    popover.sourceRect = CGRect(
                        x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height / 2,
                        width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }

                // Find the topmost view controller to present from
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                    let window = windowScene.windows.first,
                    let rootViewController = window.rootViewController
                {

                    var topViewController = rootViewController
                    while let presentedViewController = topViewController.presentedViewController {
                        topViewController = presentedViewController
                    }

                    // Add completion handler to track sharing success
                    activityVC.completionWithItemsHandler = {
                        activityType, completed, returnedItems, error in
                        if completed {
                            print(
                                "✅ Successfully shared via \(activityType?.rawValue ?? "unknown")")
                        } else if let error = error {
                            print("❌ Share error: \(error)")
                        }
                    }

                    topViewController.present(activityVC, animated: true) {
                        print("✅ Share sheet presented successfully")
                    }
                }
            }
        } catch {
            print("❌ Error writing data file: \(error)")
        }
    }

    private func getFileType(for filename: String) -> String {
        let fileExtension = URL(fileURLWithPath: filename).pathExtension.lowercased()

        switch fileExtension {
        case "json":
            return "public.json"
        case "csv":
            return "public.comma-separated-values-text"
        case "txt":
            return "public.plain-text"
        case "pdf":
            return "com.adobe.pdf"
        default:
            return "public.data"
        }
    }

    private func createShareMessage(for filename: String) -> String {
        let fileExtension = URL(fileURLWithPath: filename).pathExtension.lowercased()
        let dateRange =
            filename.components(separatedBy: "-").last?.components(separatedBy: ".").first
            ?? "recent"

        switch fileExtension {
        case "json":
            return
                "📊 Here's my SnoozeLane trip data in JSON format for \(dateRange.replacingOccurrences(of: "_", with: " to ")). Perfect for data analysis! 🚌💤"
        case "csv":
            return
                "📈 Sharing my SnoozeLane trip history as CSV for \(dateRange.replacingOccurrences(of: "_", with: " to ")). Great for spreadsheets and analysis! 📊🚌"
        case "txt":
            if filename.contains("sleep-analytics") {
                return
                    "😴 My SnoozeLane sleep analytics report for \(dateRange.replacingOccurrences(of: "_", with: " to ")). Insights into how travel affects my sleep patterns! 🌙📊"
            } else {
                return
                    "📋 My SnoozeLane trip report for \(dateRange.replacingOccurrences(of: "_", with: " to ")). Complete travel history and statistics! 🚌📊"
            }
        default:
            return
                "📱 Sharing my SnoozeLane data for \(dateRange.replacingOccurrences(of: "_", with: " to ")). Never miss your stop again! 🚌💤"
        }
    }
}

struct ExportOptionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: () -> Void
    @StateObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(themeManager.currentTheme.primaryColor)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.white)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color.laneSurface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct TripDetailView: View {
    let trip: Trip
    let isFromCloud: Bool
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var themeManager = ThemeManager.shared
    @State private var showingShareSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Trip Details")
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)

                                // All trips shown are from cloud storage
                                HStack(spacing: 4) {
                                    Image(systemName: "icloud")
                                        .foregroundColor(.blue)
                                    Text("Cloud Storage")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                }
                            }

                            Spacer()

                            // Share button
                            Button(action: {
                                showingShareSheet = true
                            }) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.title3)
                                    .foregroundColor(.blue)
                                    .padding(8)
                                    .background(Color.blue.opacity(0.1))
                                    .cornerRadius(8)
                            }

                            if trip.callMade {
                                HStack(spacing: 4) {
                                    Image(systemName: "phone.fill")
                                        .foregroundColor(.green)
                                    Text("Call requested")
                                        .font(.caption)
                                        .foregroundColor(.green)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.1))
                                .cornerRadius(8)
                            }
                        }
                    }

                    // Trip Summary Card (like Citi Bike)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your Trip")
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        // Trip summary line
                        HStack(spacing: 8) {
                            Text(trip.startTime.formatted(date: .abbreviated, time: .omitted))
                                .font(.subheadline)
                                .foregroundColor(.gray)

                            Text("•")
                                .foregroundColor(.gray)

                            Text(trip.startTime.formatted(date: .omitted, time: .shortened))
                                .font(.subheadline)
                                .foregroundColor(.gray)

                            Text("•")
                                .foregroundColor(.gray)

                            Text(trip.formattedDistance)
                                .font(.subheadline)
                                .foregroundColor(.gray)

                            Text("•")
                                .foregroundColor(.gray)

                            Text(trip.formattedDuration)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }

                        // Map Window
                        Map(
                            coordinateRegion: .constant(calculateMapRegion()),
                            annotationItems: createMapAnnotations()
                        ) { annotation in
                            MapAnnotation(coordinate: annotation.coordinate) {
                                VStack(spacing: 0) {
                                    Image(
                                        systemName: annotation.isStart
                                            ? "location.circle.fill" : "mappin.circle.fill"
                                    )
                                    .font(.title2)
                                    .foregroundColor(annotation.isStart ? .green : .red)
                                    .background(
                                        Circle()
                                            .fill(Color.white)
                                            .frame(width: 20, height: 20)
                                    )

                                    Text(annotation.isStart ? "Start" : "End")
                                        .font(.caption2)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.black.opacity(0.7))
                                        .cornerRadius(4)
                                        .offset(y: -2)
                                }
                            }
                        }
                        .frame(height: 200)
                        .cornerRadius(12)
                    }
                    .padding()
                    .background(Color.laneSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )

                    // Trip Statistics Card
                    DetailCard(title: "Trip Statistics", icon: "chart.bar.fill", iconColor: .blue) {
                        VStack(spacing: 16) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Distance")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Text(trip.formattedDistance)
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("Duration")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Text(trip.formattedDuration)
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)
                                }
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Transportation")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Text(trip.transportationMode.capitalized)
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("Alarm Radius")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Text(trip.formattedAlarmRadius)
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .foregroundColor(.white)
                                }
                            }
                        }
                    }

                    // Timing Information
                    DetailCard(title: "Timing", icon: "clock.fill", iconColor: .orange) {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Start Time")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(trip.startTime.formatted(date: .abbreviated, time: .shortened))
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("End Time")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(trip.endTime.formatted(date: .abbreviated, time: .shortened))
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Estimated Rest Time")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text(trip.formattedRestTime)
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.white)
                            }
                        }
                    }

                    // Location Details
                    VStack(spacing: 16) {
                        // Destination Information
                        DetailCard(
                            title: "Destination", icon: "mappin.circle.fill", iconColor: .red
                        ) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(trip.destination.name ?? "Unknown Destination")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                Text(
                                    "\(trip.destination.latitude, specifier: "%.6f"), \(trip.destination.longitude, specifier: "%.6f")"
                                )
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.gray)
                            }
                        }

                        // Origin Information
                        DetailCard(title: "Origin", icon: "location.circle.fill", iconColor: .green)
                        {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(trip.origin.name ?? "Unknown Origin")
                                    .font(.headline)
                                    .foregroundColor(.white)

                                Text(
                                    "\(trip.origin.latitude, specifier: "%.6f"), \(trip.origin.longitude, specifier: "%.6f")"
                                )
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.gray)
                            }
                        }
                    }

                    Spacer(minLength: 20)
                }
                .padding()
            }
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    presentationMode.wrappedValue.dismiss()
                }
            )
            .sheet(isPresented: $showingShareSheet) {
                ShareSheet(activityItems: [generateShareableTripData()])
            }
        }
    }

    private func generateShareableTripData() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short

        let shareText = """
            🚗 SnoozeLane Trip Details

            📍 Origin: \(trip.origin.name ?? "Unknown Location")
               Coordinates: \(String(format: "%.6f, %.6f", trip.origin.latitude, trip.origin.longitude))

            🎯 Destination: \(trip.destination.name ?? "Unknown Location")
               Coordinates: \(String(format: "%.6f, %.6f", trip.destination.latitude, trip.destination.longitude))

            📊 Trip Statistics:
            • Distance: \(trip.formattedDistance)
            • Duration: \(trip.formattedDuration)
            • Transportation: \(trip.transportationMode.capitalized)
            • Alarm Radius: \(trip.formattedAlarmRadius)

            ⏰ Timing:
            • Start Time: \(dateFormatter.string(from: trip.startTime))
            • End Time: \(dateFormatter.string(from: trip.endTime))

            📞 Call Status: \(trip.callMade ? "✅ Call Made" : "❌ No Call")

            Generated by SnoozeLane App
            """

        return shareText
    }

    private func calculateMapRegion() -> MKCoordinateRegion {
        let coordinates = [trip.origin.coordinate, trip.destination.coordinate]
        let minLat = coordinates.map { $0.latitude }.min() ?? 0
        let maxLat = coordinates.map { $0.latitude }.max() ?? 0
        let minLon = coordinates.map { $0.longitude }.min() ?? 0
        let maxLon = coordinates.map { $0.longitude }.max() ?? 0

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )

        let span = MKCoordinateSpan(
            latitudeDelta: max(maxLat - minLat, 0.01) * 1.2,
            longitudeDelta: max(maxLon - minLon, 0.01) * 1.2
        )

        return MKCoordinateRegion(center: center, span: span)
    }

    private func createMapAnnotations() -> [TripMapAnnotation] {
        return [
            TripMapAnnotation(coordinate: trip.origin.coordinate, isStart: true),
            TripMapAnnotation(coordinate: trip.destination.coordinate, isStart: false),
        ]
    }
}

struct TripMapAnnotation: Identifiable {
    let id = UUID()
    let coordinate: CLLocationCoordinate2D
    let isStart: Bool
}

struct DetailCard<Content: View>: View {
    let title: String
    let icon: String
    let iconColor: Color
    let content: Content
    @StateObject private var themeManager = ThemeManager.shared

    init(title: String, icon: String, iconColor: Color, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.iconColor = iconColor
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(iconColor)
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                Spacer()
            }

            content
        }
        .padding()
        .background(Color.laneSurface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }
}

struct DateRangePickerView: View {
    @Binding var startDate: Date
    @Binding var endDate: Date
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var themeManager = ThemeManager.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Select Date Range")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .padding(.top)

                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Start Date")
                            .font(.headline)
                            .foregroundColor(.white)
                        DatePicker("", selection: $startDate, displayedComponents: .date)
                            .datePickerStyle(WheelDatePickerStyle())
                            .colorScheme(.dark)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("End Date")
                            .font(.headline)
                            .foregroundColor(.white)
                        DatePicker("", selection: $endDate, displayedComponents: .date)
                            .datePickerStyle(WheelDatePickerStyle())
                            .colorScheme(.dark)
                    }
                }
                .padding()

                Spacer()
            }
            .opalBackground()
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Cancel") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("Done") {
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
    }
}

// MARK: - Custom Share Activity

class CustomShareActivity: UIActivity {
    override class var activityCategory: UIActivity.Category {
        return .share
    }

    override var activityType: UIActivity.ActivityType? {
        return UIActivity.ActivityType("com.snoozelane.customshare")
    }

    override var activityTitle: String? {
        return "Save to SnoozeLane"
    }

    override var activityImage: UIImage? {
        return UIImage(systemName: "icloud.and.arrow.up")
    }

    override func canPerform(withActivityItems activityItems: [Any]) -> Bool {
        // Check if any of the items are files we can handle
        return activityItems.contains { item in
            if let url = item as? URL {
                return url.startAccessingSecurityScopedResource()
            }
            return false
        }
    }

    override func prepare(withActivityItems activityItems: [Any]) {
        // Prepare for the custom activity
        print("🚀 Custom share activity prepared with \(activityItems.count) items")
    }

    override func perform() {
        // Perform the custom share action
        print("🚀 Custom share activity performed")
        activityDidFinish(true)
    }
}

#Preview {
    TripHistoryView()
}
