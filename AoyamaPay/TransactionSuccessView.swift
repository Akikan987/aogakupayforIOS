import SwiftUI
import GoogleMobileAds

struct BannerAdView: UIViewControllerRepresentable {
    let adUnitID: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let vc = UIViewController()
        let banner = BannerView(adSize: currentOrientationAnchoredAdaptiveBanner(width: UIScreen.main.bounds.width))
        banner.adUnitID = adUnitID
        banner.rootViewController = vc
        banner.delegate = context.coordinator
        banner.load(Request())
        banner.translatesAutoresizingMaskIntoConstraints = false
        vc.view.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor),
            banner.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor)
        ])
        return vc
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        if let banner = uiViewController.view.subviews.first(where: { $0 is BannerView }) as? BannerView {
            let adSize = currentOrientationAnchoredAdaptiveBanner(width: UIScreen.main.bounds.width)
            banner.adSize = adSize
            banner.load(Request())
        }
    }

    class Coordinator: NSObject, BannerViewDelegate {
        var parent: BannerAdView
        init(_ parent: BannerAdView) { self.parent = parent }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            print("✅ banner loaded")
        }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            print("❌ banner error: \(error.localizedDescription)")
        }
    }
}

//
//  TransactionSuccessView.swift
//  pit
//
//  Created by うーたん on 2025/03/14.
//

import SwiftUI
import AudioToolbox
import CoreGraphics
import UIKit
import QuartzCore

struct TransactionSuccessView: View {
    let amount: Double
    let recipient: String
    let soundID: SystemSoundID = 1001
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) var colorScheme
    @Binding var navigateToRoot: Bool
    @AppStorage("isPremiumUser") private var isPremiumUser: Bool = false
    @State private var isDismissing: Bool = false

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .foregroundColor(.green)
            }

            Text("送金完了")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("\(recipient) に \(formattedAmountString) 送金しました")
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Button(action: {
                guard !isDismissing else { return }
                isDismissing = true
                navigateToRoot = true
                dismiss()
            }) {
                Text("ホームに戻る")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(colorScheme == .dark ? Color.white : Color.black)
                    .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                    .cornerRadius(16)
            }
            .accessibilityLabel(Text("ホームに戻る"))
            .disabled(isDismissing)
            .padding(.horizontal, 40)

            if !isPremiumUser {
                BannerAdView(adUnitID: "ca-app-pub-3940256099942544/2934735716")
                    .frame(height: currentOrientationAnchoredAdaptiveBanner(width: UIScreen.main.bounds.width).size.height)
            }
        }
        .padding()
        .navigationBarBackButtonHidden(true)
        .onAppear {
            let soundName = UserDefaults.standard.string(forKey: "selectedSendSound") ?? "チャリーン"
            let soundMap: [String: SystemSoundID] = [
                "チャリーン": SystemSoundID(1001),
                "コイン": SystemSoundID(1002),
                "ビープ音": SystemSoundID(1003)
            ]
            let soundId = soundMap[soundName] ?? soundID
            AudioServicesPlaySystemSound(soundId)
        }
    }
}

private extension TransactionSuccessView {
    var formattedAmountString: String {
        let currencySymbol = "¥"
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 2
        let formatted = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return "\(currencySymbol)\(formatted)"
    }
}

#if DEBUG
struct TransactionSuccessView_Previews: PreviewProvider {
    @State static var navigateToRoot = false

    static var previews: some View {
        Group {
            TransactionSuccessView(amount: 1234, recipient: "テストユーザー", navigateToRoot: $navigateToRoot)
                .preferredColorScheme(.light)
            TransactionSuccessView(amount: 1234, recipient: "テストユーザー", navigateToRoot: $navigateToRoot)
                .preferredColorScheme(.dark)
        }
    }
}
#endif
