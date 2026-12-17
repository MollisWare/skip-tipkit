// Copyright 2025–2026 Skip
import Foundation

/// How soon after one tip was shown another may be shown.
public enum TipsDisplayFrequency: Int, Sendable {
    /// No waiting between tips.
    case immediate = 0
    /// At most one new tip per hour.
    case hourly = 3600
    /// At most one new tip per day.
    case daily = 86400
    /// At most one new tip per week.
    case weekly = 604800
    /// At most one new tip per 30 days.
    case monthly = 2592000

    /// The minimum number of seconds between two different tips.
    public var interval: Double { Double(rawValue) }
}

/// Persistence for ``TipsEngine``: counters and timestamps keyed by string.
protocol TipsStore: AnyObject {
    /// The counter stored under `key`, or 0.
    func count(for key: String) -> Int
    /// Stores `value` under `key`.
    func setCount(_ value: Int, for key: String)
    /// The timestamp (seconds since 1970) stored under `key`, or 0.
    func timestamp(for key: String) -> Double
    /// Stores `value` under `key`.
    func setTimestamp(_ value: Double, for key: String)
    /// Removes every entry whose key starts with `prefix`.
    func removeAll(withPrefix prefix: String)
}

/// Keeps tip state in `UserDefaults`.
final class UserDefaultsTipsStore: TipsStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = UserDefaults.standard) {
        self.defaults = defaults
    }

    func count(for key: String) -> Int {
        return defaults.integer(forKey: key)
    }

    func setCount(_ value: Int, for key: String) {
        defaults.set(value, forKey: key)
    }

    func timestamp(for key: String) -> Double {
        return defaults.double(forKey: key)
    }

    func setTimestamp(_ value: Double, for key: String) {
        defaults.set(value, forKey: key)
    }

    func removeAll(withPrefix prefix: String) {
        for key in defaults.dictionaryRepresentation().keys {
            if key.hasPrefix(prefix) {
                defaults.removeObject(forKey: key)
            }
        }
    }
}

/// A store that lives only in memory, for tests.
final class InMemoryTipsStore: TipsStore {
    private var counts: [String: Int] = [:]
    private var stamps: [String: Double] = [:]

    init() {
    }

    func count(for key: String) -> Int {
        return counts[key] ?? 0
    }

    func setCount(_ value: Int, for key: String) {
        counts[key] = value
    }

    func timestamp(for key: String) -> Double {
        return stamps[key] ?? 0.0
    }

    func setTimestamp(_ value: Double, for key: String) {
        stamps[key] = value
    }

    func removeAll(withPrefix prefix: String) {
        for key in Array(counts.keys) {
            if key.hasPrefix(prefix) {
                counts.removeValue(forKey: key)
            }
        }
        for key in Array(stamps.keys) {
            if key.hasPrefix(prefix) {
                stamps.removeValue(forKey: key)
            }
        }
    }
}

/// The platform-neutral rules behind tips: display frequency, per-tip display limits,
/// event donations, invalidation and reset. The Android implementation of the TipKit
/// API is built on this; it is also compiled and tested on Apple platforms.
public final class TipsEngine {
    private static let prefix = "skiptipkit."
    private static let lastShownKey = "skiptipkit.lastShown"
    private static let disabledKey = "skiptipkit.disabled"

    private let store: TipsStore
    private let now: () -> Double
    /// How soon after one tip another may be shown.
    public var displayFrequency: TipsDisplayFrequency
    private var sessionTipID: String? = nil

    /// - Parameters:
    ///   - store: Where state persists.
    ///   - displayFrequency: Minimum time between two different tips.
    ///   - now: The clock in seconds since 1970, injectable for tests.
    init(store: TipsStore, displayFrequency: TipsDisplayFrequency = .hourly, now: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.store = store
        self.displayFrequency = displayFrequency
        self.now = now
    }

    /// Creates an engine that keeps its state in `UserDefaults`.
    ///
    /// - Parameter displayFrequency: Minimum time between two different tips.
    public convenience init(displayFrequency: TipsDisplayFrequency = .hourly) {
        self.init(store: UserDefaultsTipsStore(), displayFrequency: displayFrequency)
    }

    private func shownKey(_ id: String) -> String { return "skiptipkit.shown.\(id)" }
    private func invalidatedKey(_ id: String) -> String { return "skiptipkit.invalidated.\(id)" }
    private func eventKey(_ id: String) -> String { return "skiptipkit.event.\(id)" }

    /// Whether tips are switched on.
    public var isEnabled: Bool {
        get { return store.count(for: TipsEngine.disabledKey) == 0 }
        set { store.setCount(newValue ? 0 : 1, for: TipsEngine.disabledKey) }
    }

    /// Records that an event happened (`Tips.Event.donate()`).
    public func donate(event: String) {
        store.setCount(store.count(for: eventKey(event)) + 1, for: eventKey(event))
    }

    /// How many times an event was donated.
    public func donationCount(event: String) -> Int {
        return store.count(for: eventKey(event))
    }

    /// Whether the tip may be shown now.
    ///
    /// - Parameters:
    ///   - id: The tip's identifier.
    ///   - maxDisplayCount: How many times the tip may be shown before it retires.
    ///   - rulesPass: Whether the tip's own rules are satisfied.
    ///   - ignoresDisplayFrequency: Skips the wait between tips.
    public func shouldDisplay(id: String, maxDisplayCount: Int = 1, rulesPass: Bool = true, ignoresDisplayFrequency: Bool = false) -> Bool {
        if !isEnabled || !rulesPass { return false }
        if store.count(for: invalidatedKey(id)) > 0 { return false }
        if sessionTipID == id { return true }
        if store.count(for: shownKey(id)) >= maxDisplayCount { return false }
        if sessionTipID != nil && !ignoresDisplayFrequency { return false }
        let last = store.timestamp(for: TipsEngine.lastShownKey)
        if !ignoresDisplayFrequency && last > 0.0 && now() - last < displayFrequency.interval {
            return false
        }
        return true
    }

    /// Records that the tip was put on screen.
    public func didDisplay(id: String) {
        if sessionTipID == id { return }
        sessionTipID = id
        store.setCount(store.count(for: shownKey(id)) + 1, for: shownKey(id))
        store.setTimestamp(now(), for: TipsEngine.lastShownKey)
    }

    /// Releases the active tip when its presentation goes away.
    public func didHide(id: String) {
        if sessionTipID == id { sessionTipID = nil }
    }

    /// The tip is no longer needed (closed by the user or the feature was used).
    public func invalidate(id: String) {
        store.setCount(1, for: invalidatedKey(id))
        if sessionTipID == id { sessionTipID = nil }
    }

    /// Brings every tip back. Keeps the on/off switch.
    public func reset() {
        let wasDisabled = !isEnabled
        store.removeAll(withPrefix: TipsEngine.prefix)
        if wasDisabled { store.setCount(1, for: TipsEngine.disabledKey) }
        sessionTipID = nil
    }
}
