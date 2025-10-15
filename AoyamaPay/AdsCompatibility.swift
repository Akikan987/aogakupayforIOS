import Foundation
import GoogleMobileAds

/// Minimal compatibility shim. If older code calls `MobileAds.shared.start()`,
/// and the SDK already provides `MobileAds`, this file becomes a no-op.
/// If the SDK only provides `GADMobileAds`, uncomment the alias below and
/// adjust call sites to avoid double definitions.
// public typealias MobileAds = GADMobileAds

public extension GoogleMobileAds.MobileAds {
    /// Ensure a parameterless start is available without requiring a trailing closure.
    func start() {
        self.start(completionHandler: nil)
    }
}
