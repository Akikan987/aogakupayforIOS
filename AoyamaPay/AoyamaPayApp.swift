//
//  青学ペイ.swift
//  青学ペイ
//
//  Created by Azul on 2025/07/15.
//

import SwiftUI
import UIKit
import UserNotifications
import Firebase
import FirebaseAppCheck
#if canImport(FirebaseAppCheckAppAttestProvider)
import FirebaseAppCheckAppAttestProvider
#endif
#if canImport(FirebaseAppCheckDeviceCheckProvider)
import FirebaseAppCheckDeviceCheckProvider
#endif
#if canImport(FirebaseAppCheckDebugProvider)
import FirebaseAppCheckDebugProvider
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif
#if canImport(FirebaseInAppMessaging)
import FirebaseInAppMessaging
#endif

class AoyamaPayAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // Set notification center delegate if you plan to handle foreground notifications
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // If using Firebase Messaging, set APNs token here, e.g.:
        // Messaging.messaging().apnsToken = deviceToken
    }

    // Foreground notification presentation (optional)
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}

@main
struct AoyamaPayApp: App {
    @UIApplicationDelegateAdaptor(AoyamaPayAppDelegate.self) var appDelegate

    init() {
        let disableAppCheckForBeta = true
        if !disableAppCheckForBeta {
            #if DEBUG
            #if targetEnvironment(simulator)
            // Simulator: use Debug provider (requires registering a debug token in Firebase Console)
            #if canImport(FirebaseAppCheckDebugProvider)
            AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
            print("[AppCheck] Using Debug provider (simulator)")
            #else
            // Fallback: if Debug provider module is missing, try DeviceCheck if available
            #if canImport(FirebaseAppCheckDeviceCheckProvider)
            AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
            print("[AppCheck] Using DeviceCheck provider (simulator fallback; debug provider module missing)")
            #endif
            #endif
            #else
            // Real device (DEBUG): prefer App Attest on iOS 14+, otherwise DeviceCheck
            if #available(iOS 14.0, *) {
                #if canImport(FirebaseAppCheckAppAttestProvider)
                AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
                print("[AppCheck] Using App Attest provider (DEBUG real device)")
                #elseif canImport(FirebaseAppCheckDeviceCheckProvider)
                AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
                print("[AppCheck] Using DeviceCheck provider (DEBUG real device; App Attest module missing)")
                #elseif canImport(FirebaseAppCheckDebugProvider)
                AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
                print("[AppCheck] Using Debug provider (DEBUG real device; as last resort)")
                #endif
            } else {
                #if canImport(FirebaseAppCheckDeviceCheckProvider)
                AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
                print("[AppCheck] Using DeviceCheck provider (DEBUG real device; iOS < 14)")
                #elseif canImport(FirebaseAppCheckDebugProvider)
                AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
                print("[AppCheck] Using Debug provider (DEBUG real device; iOS < 14 fallback)")
                #endif
            }
            #endif
            #else
            // RELEASE: prefer App Attest on iOS 14+, fallback to DeviceCheck
            if #available(iOS 14.0, *) {
                #if canImport(FirebaseAppCheckAppAttestProvider)
                AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
                print("[AppCheck] Using App Attest provider (RELEASE)")
                #elseif canImport(FirebaseAppCheckDeviceCheckProvider)
                AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
                print("[AppCheck] Using DeviceCheck provider (RELEASE; App Attest module missing)")
                #endif
            } else {
                #if canImport(FirebaseAppCheckDeviceCheckProvider)
                AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
                print("[AppCheck] Using DeviceCheck provider (RELEASE; iOS < 14)")
                #endif
            }
            #endif
        } else {
            print("[AppCheck] Disabled for TestFlight beta")
        }

        FirebaseApp.configure()
        #if canImport(FirebaseAnalytics)
        Analytics.setAnalyticsCollectionEnabled(true)
        Analytics.logEvent(AnalyticsEventAppOpen, parameters: nil)
        print("[Analytics] Enabled and logged app_open")
        #endif
        #if canImport(FirebaseInAppMessaging)
        // Disable In-App Messaging during beta to avoid 403/API usage and suppress fetching
        let disableFIAMForBeta = true
        if disableFIAMForBeta {
            let fiam = InAppMessaging.inAppMessaging()
            // To fully disable FIAM automatic data collection during beta, set Info.plist key "FirebaseInAppMessagingAutomaticDataCollectionEnabled" to NO.
            fiam.messageDisplaySuppressed = true
            print("[FIAM] Disabled automatic data collection and display (beta)")
        }
        #endif
        #if DEBUG
        if let app = FirebaseApp.app() {
            let opts = app.options
            print("[Firebase] Bundle ID:", Bundle.main.bundleIdentifier ?? "nil")
            print("[Firebase] GOOGLE_APP_ID:", opts.googleAppID)
            print("[Firebase] PROJECT_ID:", opts.projectID ?? "nil")
            print("[Firebase] GCM_SENDER_ID:", opts.gcmSenderID ?? "nil")
            print("[Firebase] DATABASE_URL:", opts.databaseURL ?? "nil")
        } else {
            print("[Firebase] FirebaseApp not configured")
        }
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

