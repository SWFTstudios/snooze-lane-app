//
//  BannerAd.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/24/24.
//

#if canImport(GoogleMobileAds)
  import GoogleMobileAds
  import UserMessagingPlatform

  @MainActor
  final class AdPrivacy: ObservableObject {
    static let shared = AdPrivacy()
    @Published private(set) var ready = false
    @Published private(set) var needsOptions = false
    private var requested = false

    func prepare() {
      guard !requested else { return }
      requested = true
      ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { error in
        guard error == nil else {
          self.requested = false
          return
        }
        ConsentForm.loadAndPresentIfRequired(from: nil) { error in
          self.needsOptions = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
          guard error == nil, ConsentInformation.shared.canRequestAds else { return }
          MobileAds.shared.start(completionHandler: nil)
          self.ready = true
        }
      }
    }

    func options() {
      ready = false
      ConsentForm.presentPrivacyOptionsForm(from: nil) { error in
        self.ready = error == nil && ConsentInformation.shared.canRequestAds
      }
    }
  }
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
      let extras = Extras()
      extras.additionalParameters = ["npa": "1"]
      request.register(extras)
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
