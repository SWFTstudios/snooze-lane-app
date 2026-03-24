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
            // Category Icon
            ZStack {
                Circle()
                    .fill(destination.color)
                    .frame(width: 50, height: 50)

                Image(systemName: destination.icon)
                    .resizable()
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
            }

            // Destination Info
            VStack(alignment: .leading, spacing: 4) {
                Text(destination.title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)

                Text(destination.subtitle)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.8))

                Text(destination.category.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(destination.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(destination.color.opacity(0.2))
                    .cornerRadius(8)
            }

            Spacer()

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
            .onTapGesture {
                print("👆 QUICK DESTINATION ROW: Three-dot menu tapped")
                // Prevent the tap from triggering the main action
            }

            // Navigation Arrow (now a separate button)
            Button(action: action) {
                Image(systemName: "arrow.up.right.circle.fill")
                    .foregroundColor(.white.opacity(0.6))
                    .font(.title2)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.1))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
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
