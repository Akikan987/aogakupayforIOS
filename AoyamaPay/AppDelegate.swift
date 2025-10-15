import UIKit
import UserNotifications
import CoreBluetooth
import GoogleMobileAds
import Firebase
import FirebaseAnalytics
import FirebaseAppCheck
import FirebaseMessaging
#if canImport(FirebaseAppCheckAppAttestProvider)
import FirebaseAppCheckAppAttestProvider
#endif
#if canImport(FirebaseAppCheckDeviceCheckProvider)
import FirebaseAppCheckDeviceCheckProvider
#endif
#if canImport(FirebaseAppCheckDebugProvider)
import FirebaseAppCheckDebugProvider
#endif
import DeviceCheck

class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
#if DEBUG
        #if canImport(FirebaseAppCheckDebugProvider)
        let providerFactory = AppCheckDebugProviderFactory()
        AppCheck.setAppCheckProviderFactory(providerFactory)
        print("🔧 App Check: Using Debug Provider")
        #elseif canImport(FirebaseAppCheckDeviceCheckProvider)
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        print("🔧 App Check: Using DeviceCheck Provider (Debug fallback)")
        #else
        print("⚠️ App Check: No debug/devicecheck provider module available")
        #endif
#else
        // Enforce App Check provider selection in production
        #if canImport(FirebaseAppCheckAppAttestProvider)
        if !DCAppAttestService.shared.isSupported {
            print("❌ App Attest is not supported on this device. Falling back to DeviceCheck if available.")
        }
        AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
        print("🔐 App Check: Using App Attest")
        #elseif canImport(FirebaseAppCheckDeviceCheckProvider)
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        print("🔐 App Check: Using DeviceCheck (App Attest module unavailable)")
        #else
        print("⚠️ App Check: No App Attest/DeviceCheck provider modules available")
        #endif
#endif
#if DEBUG
        // Enable verbose Firebase logging for debugging internal errors
        FirebaseConfiguration.shared.setLoggerLevel(.debug)
#endif
        FirebaseApp.configure()
#if DEBUG
        // Disable Analytics collection in debug to suppress invalid URL remote config fetch noise
        Analytics.setAnalyticsCollectionEnabled(false)
        // Optionally lower logger level if too noisy
        FirebaseConfiguration.shared.setLoggerLevel(.error)
#endif
#if DEBUG
        // Diagnostics: verify Firebase app identifiers match Console settings
        if let app = FirebaseApp.app() {
            print("ℹ️ Firebase googleAppID: \(app.options.googleAppID)")
            print("ℹ️ Firebase projectID: \(app.options.projectID ?? "(nil)")")
        }
        print("ℹ️ Bundle identifier: \(Bundle.main.bundleIdentifier ?? "(nil)")")
#endif
        // Set FCM messaging delegate to receive registration token updates
        Messaging.messaging().delegate = self

        // Enable App Check token auto-refresh so tokens stay valid
        AppCheck.appCheck().isTokenAutoRefreshEnabled = true

        // Prefetch an App Check token early to avoid race conditions on first requests
        AppCheck.appCheck().token(forcingRefresh: false) { token, error in
#if DEBUG
            if let error = error {
                print("❌ App Check token fetch failed: \(error)")
            } else if let token = token {
                print("✅ App Check token fetched. Expiration: \(token.expirationDate)")
            }
#endif
        }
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
                    UIApplication.shared.registerForRemoteNotifications()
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

    // MARK: - APNs registration callbacks
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // Forward APNs token to Firebase Messaging
        Messaging.messaging().apnsToken = deviceToken
        let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        print("📬 APNs device token: \(tokenString)")
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("❌ Failed to register for remote notifications: \(error)")
    }

    // MARK: - Firebase Messaging delegate
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        print("✅ FCM registration token: \(fcmToken ?? "(nil)")")
        // TODO: Optionally send this token to application server
    }
}

