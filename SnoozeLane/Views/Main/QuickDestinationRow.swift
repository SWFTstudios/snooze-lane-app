import CoreLocation
import SwiftUI

struct QuickDestinationRow: View {
    let destination: QuickDestination
    let action: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var showMenu = false

    var body: some View {
        HStack(spacing: 16) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Image(systemName: destination.icon)
                        .font(.title3).foregroundStyle(destination.color)
                        .frame(width: 44, height: 44)
                        .background(destination.color.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(destination.title).font(.headline)
                        Text(destination.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)

            // Three-dot Menu Button
            Menu {
                Button(action: {
                    print("🔧 QUICK DESTINATION ROW: Edit button tapped in menu")
                    onEdit()
                }) {
                    Label("Edit", systemImage: "pencil")
                }

                Button(role: .destructive, action: {
                    print("🗑️ QUICK DESTINATION ROW: Delete button tapped in menu")
                    onDelete()
                }) {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .foregroundColor(.white.opacity(0.6))
                    .font(.title2)
            }
            .frame(width: 44, height: 44)
            .accessibilityLabel("Options for \(destination.title)")
        }.opalCard(cornerRadius: 18, padding: 12)
    }
}

struct QuickDestinationRow_Previews: PreviewProvider {
    static var previews: some View {
        QuickDestinationRow(
            destination: QuickDestination(
                title: "Home",
                subtitle: "123 Main St",
                latitude: 37.7749,
                longitude: -122.4194,
                icon: "house.fill",
                colorHex: "#007AFF",
                category: QuickDestinationCategory.home
            ),
            action: { print("Home tapped") },
            onEdit: { print("Edit Home") },
            onDelete: { print("Delete Home") }
        )
        .padding()
        .background(Color("6"))
    }
}
