import Foundation
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

final class MessagingManager {
    static let shared = MessagingManager()
    
    private init() { }
    
    /// Deletes the current FCM (Firebase Cloud Messaging) token.
    /// If FirebaseMessaging is unavailable in this build, this becomes a no-op and calls completion with `nil`.
    func deleteFCMToken(completion: ((Error?) -> Void)? = nil) {
        #if canImport(FirebaseMessaging)
        Messaging.messaging().deleteToken { error in
            completion?(error)
        }
        #else
        completion?(nil)
        #endif
    }

    /// Deletes the current FCM token for the signed-in user context (no-op if unavailable).
    /// This is a convenience wrapper used by settings flows prior to sign-out.
    func deleteCurrentTokenForCurrentUser() {
        deleteFCMToken(completion: { error in
            #if DEBUG
            if let error = error {
                print("[MessagingManager] Failed to delete FCM token: \(error)")
            } else {
                print("[MessagingManager] FCM token deleted (or no-op)")
            }
            #endif
        })
    }
}
