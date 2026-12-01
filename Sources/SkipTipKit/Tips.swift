// Copyright 2025–2026 Skip
#if !canImport(TipKit)
import Foundation
import SwiftUI
import SkipFuse

/// The TipKit API for platforms where TipKit does not exist (Android).
///
/// Names and behaviour follow Apple's TipKit; see Apple's documentation for the semantics.
/// Deviations are listed in the README.
public protocol Tip: Identifiable, Sendable {
    /// The tip's stable identity. Defaults to the name of the conforming type.
    var id: String { get }
    /// The tip's headline.
    var title: Text { get }
    /// Supporting text.
    var message: Text? { get }
    /// An image shown next to the text.
    var image: Image? { get }
    /// Buttons shown below the text.
    var actions: [Tips.Action] { get }
    /// Conditions that must hold before the tip is eligible.
    var rules: [Tips.Rule] { get }
    /// Display options, such as ``Tips/MaxDisplayCount``.
    var options: [any TipOption] { get }
}

public extension Tip {
    var id: String { String(describing: type(of: self)) }
    var message: Text? { nil }
    var image: Image? { nil }
    var actions: [Tips.Action] { [] }
    var rules: [Tips.Rule] { [] }
    var options: [any TipOption] { [] }
}

/// An option that changes how a tip is displayed.
public protocol TipOption: Sendable {
}

public extension Tip {
    /// Whether the tip may be shown right now.
    @MainActor var shouldDisplay: Bool {
        TipsRuntime.shared.shouldDisplay(self)
    }

    /// Ends the tip for good, until ``Tips/resetDatastore()``.
    @MainActor func invalidate(reason: Tips.InvalidationReason) {
        TipsRuntime.shared.invalidate(self)
    }
}

/// Namespace for TipKit's supporting types.
public enum Tips {
    /// Placeholder donation value for events without a payload.
    public struct EmptyDonation: Codable, Hashable, Sendable {
    }

    /// Something that happened in the app that tips can depend on.
    public struct Event<DonationValue: Codable & Hashable & Sendable>: Sendable {
        /// The event's identifier.
        public let id: String

        /// Creates an event with the given identifier.
        public init(id: String) {
            self.id = id
        }

        /// Records that the event happened.
        public func donate(_ value: DonationValue) async {
            await MainActor.run { TipsRuntime.shared.donate(event: id) }
        }
    }

    /// A condition on a tip. Build one with ``Rule/donations(of:atLeast:)`` or ``Rule/when(_:)``.
    public struct Rule: Sendable {
        let isSatisfied: @Sendable @MainActor (TipsEngine) -> Bool

        /// A rule satisfied once `event` was donated at least `count` times.
        public static func donations<DonationValue: Codable & Hashable & Sendable>(of event: Event<DonationValue>, atLeast count: Int) -> Rule {
            let id = event.id
            return Rule(isSatisfied: { engine in engine.donationCount(event: id) >= count })
        }

        /// A rule satisfied while `condition` returns true.
        public static func when(_ condition: @escaping @Sendable @MainActor () -> Bool) -> Rule {
            return Rule(isSatisfied: { _ in condition() })
        }
    }

    /// A button on a tip.
    public struct Action: Identifiable, Sendable {
        /// Identifies the action in the callback of ``TipView``.
        public let id: String
        /// The button label.
        public let title: Text

        /// Creates an action.
        public init(id: String, title: Text) {
            self.id = id
            self.title = title
        }
    }

    /// Why a tip was invalidated.
    public enum InvalidationReason: Sendable {
        /// The user closed the tip.
        case tipClosed
        /// The user performed the tip's action.
        case actionPerformed
        /// The tip reached its maximum display count.
        case displayCountExceeded
    }

    /// Limits how many times a tip is shown.
    public struct MaxDisplayCount: TipOption {
        let count: Int

        /// Shows the tip at most `count` times.
        public init(_ count: Int) {
            self.count = count
        }
    }

    /// Lets a tip appear regardless of the global display frequency.
    public struct IgnoresDisplayFrequency: TipOption {
        let ignores: Bool

        /// Creates the option.
        public init(_ ignores: Bool) {
            self.ignores = ignores
        }
    }

    /// How soon after one tip another may appear.
    public enum DisplayFrequency: Sendable {
        /// No waiting.
        case immediate
        /// Once per hour.
        case hourly
        /// Once per day.
        case daily
        /// Once per week.
        case weekly
        /// Once per 30 days.
        case monthly

        var engineFrequency: TipsDisplayFrequency {
            switch self {
            case .immediate: return .immediate
            case .hourly: return .hourly
            case .daily: return .daily
            case .weekly: return .weekly
            case .monthly: return .monthly
            }
        }
    }

    /// An option for ``configure(_:)``.
    public struct ConfigurationOption: Sendable {
        let frequency: DisplayFrequency?

        /// Sets the global display frequency.
        public static func displayFrequency(_ frequency: DisplayFrequency) -> ConfigurationOption {
            return ConfigurationOption(frequency: frequency)
        }
    }

    /// Configures tips. Call once at launch.
    @MainActor public static func configure(_ options: [ConfigurationOption] = []) throws {
        for option in options {
            if let frequency = option.frequency {
                TipsRuntime.shared.setDisplayFrequency(frequency.engineFrequency)
            }
        }
    }

    /// Forgets all tip state: tips can show again.
    @MainActor public static func resetDatastore() throws {
        TipsRuntime.shared.reset()
    }

    /// Shows every tip regardless of its rules. For testing.
    @MainActor public static func showAllTipsForTesting() {
        TipsRuntime.shared.setForced(true)
    }

    /// Hides every tip. For testing.
    @MainActor public static func hideAllTipsForTesting() {
        TipsRuntime.shared.setForced(false)
    }

    /// Stops forcing tips shown or hidden.
    @MainActor public static func showTipsForTesting(_ ids: [String]) {
        TipsRuntime.shared.setForcedIDs(ids)
    }
}

/// The shared state behind the API: the rules engine plus what views observe.
@Observable @MainActor
final class TipsRuntime {
    static let shared = TipsRuntime()

    private let engine = TipsEngine()
    private var forced: Bool? = nil
    private var forcedIDs: [String] = []
    /// Bumped on every change so views re-evaluate.
    private(set) var revision = 0

    func setDisplayFrequency(_ frequency: TipsDisplayFrequency) {
        engine.displayFrequency = frequency
        revision += 1
    }

    func setForced(_ value: Bool?) {
        forced = value
        revision += 1
    }

    func setForcedIDs(_ ids: [String]) {
        forcedIDs = ids
        revision += 1
    }

    func donate(event: String) {
        engine.donate(event: event)
        revision += 1
    }

    func shouldDisplay(_ tip: some Tip) -> Bool {
        _ = revision
        if forcedIDs.contains(tip.id) { return true }
        if let forced = forced { return forced }
        var maxCount = 1
        var ignores = false
        for option in tip.options {
            if let max = option as? Tips.MaxDisplayCount { maxCount = max.count }
            if let ignore = option as? Tips.IgnoresDisplayFrequency { ignores = ignore.ignores }
        }
        let rulesPass = tip.rules.allSatisfy { $0.isSatisfied(engine) }
        return engine.shouldDisplay(id: tip.id, maxDisplayCount: maxCount, rulesPass: rulesPass, ignoresDisplayFrequency: ignores)
    }

    func didDisplay(_ tip: some Tip) {
        engine.didDisplay(id: tip.id)
        revision += 1
    }

    func invalidate(_ tip: some Tip) {
        engine.invalidate(id: tip.id)
        revision += 1
    }

    func reset() {
        engine.reset()
        forced = nil
        forcedIDs = []
        revision += 1
    }
}
#endif
