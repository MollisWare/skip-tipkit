// Copyright 2025–2026 Skip
import XCTest
import Foundation
@testable import SkipTipKit

final class TipsEngineTests: XCTestCase {
    private var clock: Double = 1_800_000_000.0

    private func engine(store: TipsStore = InMemoryTipsStore(), frequency: TipsDisplayFrequency = .hourly) -> TipsEngine {
        return TipsEngine(store: store, displayFrequency: frequency, now: { return self.clock })
    }

    func testFreshTipIsShown() {
        XCTAssertTrue(engine().shouldDisplay(id: "a"))
    }

    func testRulesGateATip() {
        XCTAssertFalse(engine().shouldDisplay(id: "a", rulesPass: false))
    }

    func testEventDonationsAreCounted() {
        let e = engine()
        XCTAssertEqual(0, e.donationCount(event: "booked"))
        e.donate(event: "booked")
        e.donate(event: "booked")
        XCTAssertEqual(2, e.donationCount(event: "booked"))
    }

    func testOnlyOneTipPerSessionAndItKeepsShowing() {
        let e = engine()
        e.didDisplay(id: "a")
        XCTAssertTrue(e.shouldDisplay(id: "a"))
        XCTAssertFalse(e.shouldDisplay(id: "b"))
    }

    func testHidingTipLetsTheNextTipAppearWithoutShowingTheFirstAgain() {
        let engine = engine(frequency: .immediate)
        engine.didDisplay(id: "a")
        engine.didHide(id: "a")

        XCTAssertFalse(engine.shouldDisplay(id: "a"))
        XCTAssertTrue(engine.shouldDisplay(id: "b"))
    }

    func testAnotherTipWaitsOutTheDisplayFrequency() {
        let store = InMemoryTipsStore()
        engine(store: store).didDisplay(id: "a")
        clock += 600.0
        XCTAssertFalse(engine(store: store).shouldDisplay(id: "b"))
        clock += 3600.0
        XCTAssertTrue(engine(store: store).shouldDisplay(id: "b"))
    }

    func testIgnoresDisplayFrequencySkipsTheWait() {
        let store = InMemoryTipsStore()
        engine(store: store).didDisplay(id: "a")
        XCTAssertTrue(engine(store: store).shouldDisplay(id: "b", ignoresDisplayFrequency: true))
    }

    func testATipRetiresAfterItsMaxDisplayCount() {
        let store = InMemoryTipsStore()
        engine(store: store, frequency: .immediate).didDisplay(id: "a")
        XCTAssertFalse(engine(store: store, frequency: .immediate).shouldDisplay(id: "a", maxDisplayCount: 1))
        XCTAssertTrue(engine(store: store, frequency: .immediate).shouldDisplay(id: "a", maxDisplayCount: 2))
    }

    func testInvalidatedTipsStayGoneUntilReset() {
        let e = engine()
        e.invalidate(id: "a")
        XCTAssertFalse(e.shouldDisplay(id: "a"))
        e.reset()
        XCTAssertTrue(e.shouldDisplay(id: "a"))
    }

    func testSwitchingTipsOffSurvivesAReset() {
        let e = engine()
        e.isEnabled = false
        XCTAssertFalse(e.shouldDisplay(id: "a"))
        e.reset()
        XCTAssertFalse(e.isEnabled)
        e.isEnabled = true
        XCTAssertTrue(e.shouldDisplay(id: "a"))
    }
}
