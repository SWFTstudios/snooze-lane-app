//
//  BannerAd.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

#if canImport(GoogleMobileAds)
    import GoogleMobileAds
    import SwiftUI

    // Implementing Banner Ad following Google AdMob best practices
    struct BannerAd: UIViewRepresentable {
        var unitID: String

        func makeCoordinator() -> Coordinator { Coordinator() }

        func makeUIView(context: Context) -> BannerView {
            let bannerView = BannerView(adSize: AdSizeBanner)
            bannerView.adUnitID = unitID
            bannerView.rootViewController = UIApplication.shared.getRootViewController()
            bannerView.delegate = context.coordinator
            bannerView.translatesAutoresizingMaskIntoConstraints = false
            bannerView.backgroundColor = UIColor.clear

            let request = Request()
            bannerView.load(request)
            return bannerView
        }

        func updateUIView(_ uiView: BannerView, context: Context) {}

        class Coordinator: NSObject, BannerViewDelegate {
            func bannerViewDidReceiveAd(_ bannerView: BannerView) {
                print("bannerViewDidReceiveAd")
            }
            func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
                print("bannerView:didFailToReceiveAdWithError: \(error.localizedDescription)")
            }
            func bannerViewDidRecordImpression(_ bannerView: BannerView) {}
            func bannerViewWillPresentScreen(_ bannerView: BannerView) {}
            func bannerViewWillDismissScreen(_ bannerView: BannerView) {}
            func bannerViewDidDismissScreen(_ bannerView: BannerView) {}
        }
    }

    // Extending Application to get RootView...
    extension UIApplication {
        func getRootViewController() -> UIViewController {
            guard let screen = self.connectedScenes.first as? UIWindowScene else { return .init() }
            guard let root = screen.windows.last?.rootViewController else { return .init() }
            return root
        }
    }
#else
    import SwiftUI

    struct BannerAd: View {
        var unitID: String
        var body: some View { EmptyView() }
    }
#endif
