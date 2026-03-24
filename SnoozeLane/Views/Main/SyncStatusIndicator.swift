import SwiftUI

struct SyncStatusIndicator: View {
    @ObservedObject var quickDestinationsManager: QuickDestinationsManager
    
    var body: some View {
        HStack(spacing: 8) {
            // Sync status icon
            if quickDestinationsManager.isSyncing {
                ProgressView()
                    .scaleEffect(0.8)
                    .foregroundColor(.orange)
            } else {
                Image(systemName: "icloud.fill")
                    .foregroundColor(.green)
                    .font(.system(size: 12))
            }
            
            // Last sync text
            if let lastSync = quickDestinationsManager.lastSyncDate {
                Text("Last sync: \(formatLastSync(lastSync))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Text("Not synced")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Manual sync button
            Button(action: {
                                        quickDestinationsManager.syncNow()
            }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12))
                    .foregroundColor(.blue)
            }
            .disabled(quickDestinationsManager.isSyncing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
    
    private func formatLastSync(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct SyncStatusIndicator_Previews: PreviewProvider {
    static var previews: some View {
        SyncStatusIndicator(quickDestinationsManager: QuickDestinationsManager.shared)
            .padding()
    }
}
