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

    /// Where the tip is in its life.
    @MainActor var status: Tips.Status {
        TipsRuntime.shared.status(self)
    }

    /// A stream that yields whenever the tip's status changes.
    @MainActor var statusUpdates: AsyncStream<Tips.Status> {
        TipsRuntime.shared.statusUpdates(for: self)
    }

    /// Ends the tip for good, until ``Tips/resetDatastore()``.
    @MainActor func invalidate(reason: Tips.InvalidationReason) {
        TipsRuntime.shared.invalidate(self, reason: reason)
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

    /// A condition on a tip. Build one with ``Rule/donations(of:atLeast:)`` or ``Rule/parameter(_:equals:)``.
    public struct Rule: Sendable {
        let isSatisfied: @Sendable @MainActor (TipsEngine) -> Bool

        /// A rule satisfied while `parameter` equals `value`.
        public static func parameter<Value: Codable & Equatable & Sendable>(_ parameter: Parameter<Value>, equals value: Value) -> Rule {
            return Rule(isSatisfied: { _ in parameter.value == value })
        }

        /// A rule satisfied once `event` was donated at least `count` times.
        public static func donations(of event: Event<EmptyDonation>, atLeast count: Int) -> Rule {
            let id = event.id
            return Rule(isSatisfied: { engine in engine.donationCount(event: id) >= count })
        }
    }

    /// A value an app sets to tell tips about its state, for use in ``Rule/parameter(_:equals:)``.
    public final class Parameter<Value: Codable & Equatable & Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Value

        init(_ initial: Value) {
            self.stored = initial
        }

        /// The current value. Setting it re-evaluates tips that depend on it.
        public var value: Value {
            get {
                lock.lock()
                defer { lock.unlock() }
                return stored
            }
            set {
                lock.lock()
                stored = newValue
                lock.unlock()
                Task { @MainActor in TipsRuntime.shared.parameterChanged() }
            }
        }
    }

    /// Where a tip is in its life.
    public enum Status: Sendable, Equatable {
        /// Not eligible yet.
        case pending
        /// Eligible to be shown.
        case available
        /// Ended for good.
        case invalidated(InvalidationReason)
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

        /// Creates an action with a label built by a closure, as Apple's TipKit does.
        ///
        /// `perform` is accepted for source compatibility; handle the tap in the `action` of ``TipView``.
        public init(id: String, perform: @escaping () -> Void = {}, _ title: () -> Text) {
            self.id = id
            self.title = title()
        }
    }

    /// Why a tip was invalidated.
    public enum InvalidationReason: Sendable, Equatable {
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

public extension Tips.Event where DonationValue == Tips.EmptyDonation {
    /// Records that the event happened.
    func donate() async {
        await donate(Tips.EmptyDonation())
    }
}

/// Stores the value of a ``Tips/Parameter``; use as `@Parameter static var isSignedIn = false`.
@propertyWrapper
public struct Parameter<Value: Codable & Equatable & Sendable>: Sendable {
    private let box: Tips.Parameter<Value>

    /// Creates a parameter with its initial value.
    public init(wrappedValue: Value) {
        self.box = Tips.Parameter(wrappedValue)
    }

    /// The current value.
    public var wrappedValue: Value {
        get { box.value }
        nonmutating set { box.value = newValue }
    }

    /// The parameter itself, for use in rules.
    public var projectedValue: Tips.Parameter<Value> { box }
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

    private var reasons: [String: Tips.InvalidationReason] = [:]
    private var observerList: [UUID: @MainActor () -> Void] = [:]

    func parameterChanged() {
        revision += 1
        notifyObservers()
    }

    func status(_ tip: some Tip) -> Tips.Status {
        _ = revision
        if let reason = reasons[tip.id] { return .invalidated(reason) }
        return shouldDisplay(tip) ? .available : .pending
    }

    func statusUpdates(for tip: some Tip) -> AsyncStream<Tips.Status> {
        let id = tip.id
        let current = status(tip)
        return AsyncStream { continuation in
            continuation.yield(current)
            let token = UUID()
            var last = current
            observerList[token] = { [tip] in
                let next = TipsRuntime.shared.status(tip)
                if next != last {
                    last = next
                    continuation.yield(next)
                }
            }
            continuation.onTermination = { _ in
                Task { @MainActor in TipsRuntime.shared.observerList.removeValue(forKey: token) }
            }
            _ = id
        }
    }

    private func notifyObservers() {
        for observer in observerList.values { observer() }
    }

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
        notifyObservers()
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

    func invalidate(_ tip: some Tip, reason: Tips.InvalidationReason = .tipClosed) {
        engine.invalidate(id: tip.id)
        reasons[tip.id] = reason
        revision += 1
        notifyObservers()
    }

    func reset() {
        engine.reset()
        reasons = [:]
        forced = nil
        forcedIDs = []
        revision += 1
    }
}
#endif
