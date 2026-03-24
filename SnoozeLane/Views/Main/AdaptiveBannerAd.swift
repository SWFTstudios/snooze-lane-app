//
//  AdaptiveBannerAd.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

// import GoogleMobileAds
import SwiftUI

// Adaptive Banner Ad implementation following Google AdMob best practices
// TODO: Re-enable after fixing Google Mobile Ads SDK integration

/*
struct AdaptiveBannerAd: UIViewRepresentable {

    var unitID: String

    func makeCoordinator() -> Coordinator {
        return Coordinator()
    }

    func makeUIView(context: Context) -> BannerView {

        // Get the screen width for adaptive sizing
        let screenWidth = UIScreen.main.bounds.width

        // Create adaptive banner size
        let adaptiveSize = GADCurrentOrientationAnchoredAdaptiveBannerAdSizeWithWidth(screenWidth)
        let bannerView = BannerView(adSize: adaptiveSize)

        bannerView.adUnitID = unitID
        bannerView.rootViewController = UIApplication.shared.getRootViewController()
        bannerView.delegate = context.coordinator

        // Set up the banner view
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.backgroundColor = UIColor.clear

        // Load the ad
        let request = Request()
        bannerView.load(request)

        return bannerView
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
        // Update the banner view if needed
        // This method is called when the SwiftUI view updates
    }

    class Coordinator: NSObject, BannerViewDelegate {

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            print("AdaptiveBannerAd: Ad received and ready to display")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            print("AdaptiveBannerAd: Failed to receive ad - \(error.localizedDescription)")
        }

        func bannerViewDidRecordImpression(_ bannerView: BannerView) {
            print("AdaptiveBannerAd: Impression recorded")
        }

        func bannerViewWillPresentScreen(_ bannerView: BannerView) {
            print("AdaptiveBannerAd: Will present screen")
        }

        func bannerViewWillDismissScreen(_ bannerView: BannerView) {
            print("AdaptiveBannerAd: Will dismiss screen")
        }

        func bannerViewDidDismissScreen(_ bannerView: BannerView) {
            print("AdaptiveBannerAd: Did dismiss screen")
        }
    }
}
*/
