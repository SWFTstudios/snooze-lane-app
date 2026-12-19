import StoreKit
import SwiftUI

struct SubscriptionCheckoutView: View {
    @ObservedObject private var store = StoreKitManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var redeem = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    LaneHeader(symbol: "crown.fill", title: "Snoozelane Premium",
                               detail: "Unlimited trips with automatic renewal until you cancel.")
                    if store.products.isEmpty {
                        Button("Reload plans") { Task { await store.load() } }
                    }
                    ForEach(store.products) { product in
                        Button {
                            Task { await store.purchase(product) }
                        } label: {
                            VStack {
                                Text(product.displayName)
                                Text(product.displayPrice + (product.id == ProductID.workWarriorAnnual ? " / year" : " / month"))
                            }.padding(.vertical, 8)
                        }.buttonStyle(OpalButtonStyle())
                    }
                    if store.busy { ProgressView() }
                    Button("Restore purchases") { Task { await store.restore(manual:true) } }
                    Button("Redeem App Store offer code") { redeem = true }
                    Link("Manage or cancel subscription", destination: URL(string:"https://apps.apple.com/account/subscriptions")!)
                    Text("Apple charges your account at confirmation. Cancel at least 24 hours before the end of the current period to avoid renewal.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Link("Terms of Use", destination: URL(string:"https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Link("Privacy policy", destination: URL(string:"https://snoozelane.webflow.io/privacy-policy")!)
                }.padding().disabled(store.busy)
            }.opalBackground()
            .toolbar { Button("Done") { dismiss() } }
            .task { await store.load() }
            .offerCodeRedemption(isPresented:$redeem)
            .alert("Purchases", isPresented:Binding(get:{store.message != nil},set:{if !$0 {store.message = nil}})) {
                Button("OK") { store.message = nil }
            } message: { Text(store.message ?? "") }
        }
    }
}
