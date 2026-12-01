// Copyright 2025–2026 Skip
#if canImport(TipKit)
// On Apple platforms SkipTipKit is Apple's TipKit, unchanged.
@_exported import TipKit

public extension Tips.Rule {
    /// A rule satisfied once `event` was donated at least `count` times.
    ///
    /// Portable: SkipTipKit offers the same call on Android, where the `#Rule` macro does not exist.
    static func donations(of event: Tips.Event<Tips.EmptyDonation>, atLeast count: Int) -> Tips.Rule {
        #Rule(event) { $0.donations.count >= count }
    }

    /// A rule satisfied while `parameter` equals `value`.
    ///
    /// Portable: SkipTipKit offers the same call on Android.
    static func parameter<Value: Codable & Equatable & Sendable>(_ parameter: Tips.Parameter<Value>, equals value: Value) -> Tips.Rule {
        #Rule(parameter) { $0 == value }
    }
}
#endif
