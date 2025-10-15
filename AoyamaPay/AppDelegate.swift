import UIKit
import UserNotifications
import CoreBluetooth
import GoogleMobileAds
import Firebase

class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FirebaseApp.configure()
        // 通知の許可をリクエスト
        requestNotificationPermission()
        UNUserNotificationCenter.current().delegate = self
        MobileAds.shared.start()
        
        return true
    }
    
    // 通知の許可をリクエスト
    func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { (granted, error) in
            DispatchQueue.main.async {
                if granted {
                    print("✅ 通知の許可が得られました")
                    center.getNotificationSettings { settings in
                        if settings.authorizationStatus == .authorized {
                            print("🔔 通知が完全に許可されています")
                        }
                    }
                } else {
                    print("❌ 通知の許可が得られませんでした: \(String(describing: error))")
                }
            }
        }
    }
    
    // MARK: - UNUserNotificationCenterDelegate
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Display notification with banner, sound, and badge even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }
}

