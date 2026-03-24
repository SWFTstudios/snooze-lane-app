import SwiftUI
import MessageUI

// MARK: - Generated Codes View
struct GeneratedCodesView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var subscriptionManager = SubscriptionManager()
    @State private var generatedCodes: [PremiumAccessCode] = []
    @State private var isLoading = true
    @State private var errorMessage = ""
    
    var body: some View {
        NavigationView {
            ZStack {
                OpalBackgroundView()
                
                VStack(spacing: 20) {
                    // Header
                    VStack(spacing: 16) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)
                        
                        Text("Generated Access Codes")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        
                        Text("View and manage all generated premium access codes")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top)
                    
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(1.5)
                        Text("Loading codes...")
                            .foregroundColor(.white.opacity(0.8))
                    } else if generatedCodes.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "key.slash")
                                .font(.system(size: 50))
                                .foregroundColor(.gray)
                            Text("No codes generated yet")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Generate your first access code to see it here")
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                    } else {
                        // Codes List
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(generatedCodes, id: \.code) { code in
                                    CodeCardView(code: code) {
                                        sendCodeViaSMS(code)
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                    
                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding()
                            .background(Color.black.opacity(0.3))
                            .cornerRadius(8)
                    }
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Generated Codes")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                trailing: Button("Done") {
                    dismiss()
                }
            )
        }
        .onAppear {
            loadGeneratedCodes()
        }
    }
    
    private func loadGeneratedCodes() {
        isLoading = true
        errorMessage = ""
        
        Task {
            do {
                let codes = try await subscriptionManager.fetchGeneratedAccessCodes()
                await MainActor.run {
                    self.generatedCodes = codes
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load codes: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }
    
    private func sendCodeViaSMS(_ code: PremiumAccessCode) {
        let message = """
        🎫 Snooze Lane Premium Access Code
        
        Code: \(code.code)
        Duration: \(code.subscriptionDuration) days
        Description: \(code.description)
        
        Enter this code in the Snooze Lane app to activate premium features!
        
        Generated: \(code.createdAt.formatted(date: .abbreviated, time: .shortened))
        """
        
        let encodedMessage = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let smsURL = "sms:&body=\(encodedMessage)"
        
        if let url = URL(string: smsURL) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Code Card View
struct CodeCardView: View {
    let code: PremiumAccessCode
    let onSendSMS: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with code and status
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(code.code)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    HStack {
                        Circle()
                            .fill(code.isUsed ? Color.red : Color.green)
                            .frame(width: 8, height: 8)
                        Text(code.isUsed ? "Used" : "Available")
                            .font(.caption)
                            .foregroundColor(code.isUsed ? .red : .green)
                    }
                }
                
                Spacer()
                
                Button(action: onSendSMS) {
                    HStack {
                        Image(systemName: "message.fill")
                        Text("Send SMS")
                    }
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            }
            
            // Code details
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Duration:")
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    Text("\(code.subscriptionDuration) days")
                        .foregroundColor(.white)
                }
                
                HStack {
                    Text("Created:")
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    Text(code.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundColor(.white)
                }
                
                if let usedAt = code.usedAt {
                    HStack {
                        Text("Used:")
                            .foregroundColor(.white.opacity(0.8))
                        Spacer()
                        Text(usedAt.formatted(date: .abbreviated, time: .shortened))
                            .foregroundColor(.white)
                    }
                }
                
                HStack {
                    Text("Description:")
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    Text(code.description)
                        .foregroundColor(.white)
                        .multilineTextAlignment(.trailing)
                }
            }
            .font(.caption)
        }
        .padding()
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Premium Access Code Model
struct PremiumAccessCode: Codable {
    let code: String
    let subscriptionDuration: Int
    let description: String
    let createdAt: Date
    let expiresAt: Date
    let isUsed: Bool
    let usedAt: Date?
    let usedBy: String?
    let createdBy: String
}
