import XCTest
@testable import SnoozeLane

final class SnoozeLaneTests: XCTestCase {
    func testRemainingDistanceDoesNotTriggerEarly() {
        var alarm = ArrivalAlarm(radius: 500)
        XCTAssertEqual(alarm.remaining(from: 750), 250)
        XCTAssertFalse(alarm.receive(distance: 750))
        XCTAssertFalse(alarm.receive(distance: 500.1))
        XCTAssertTrue(alarm.receive(distance: 500))
        XCTAssertEqual(alarm.remaining(from: 450), 0)
    }

    func testStartingInsideAndDuplicateEntries() {
        var alarm = ArrivalAlarm(radius: 100)
        XCTAssertTrue(alarm.receive(distance: 20))
        XCTAssertFalse(alarm.enter(regionID: alarm.id.uuidString))
        XCTAssertFalse(alarm.receive(distance: 120))
        XCTAssertFalse(alarm.receive(distance: 10))
    }

    func testRegionFirstAndDelayedEntryFromPreviousTrip() {
        let previous = ArrivalAlarm(radius: 300)
        var next = ArrivalAlarm(radius: 300)
        XCTAssertFalse(next.enter(regionID: previous.id.uuidString))
        XCTAssertTrue(next.enter(regionID: next.id.uuidString))
        XCTAssertFalse(next.receive(distance: 290))
    }

    func testFixQuality() {
        let alarm = ArrivalAlarm(radius: 100)
        XCTAssertFalse(alarm.accepts(accuracy: -1, age: 0))
        XCTAssertFalse(alarm.accepts(accuracy: 51, age: 0))
        XCTAssertFalse(alarm.accepts(accuracy: 5, age: 16))
        XCTAssertFalse(alarm.accepts(accuracy: 5, age: -3))
        XCTAssertTrue(alarm.accepts(accuracy: 5, age: 0))
    }

    func testInvalidDistanceAndNewTrip() {
        var alarm = ArrivalAlarm(radius: 300)
        for meters in [Double.nan, .infinity, -1] {
            XCTAssertFalse(alarm.receive(distance: meters))
        }
        XCTAssertTrue(alarm.receive(distance: 0))
        alarm = ArrivalAlarm(radius: 1200)
        XCTAssertTrue(alarm.receive(distance: 1150))
    }

    func testRestoredSessionUsesOriginalIdentifier() {
        let id = UUID()
        var restored = ArrivalAlarm(radius: 500, id: id)
        XCTAssertTrue(restored.enter(regionID: id.uuidString))
        XCTAssertFalse(restored.receive(distance: 0))
    }

    func testAccuracyAndTimestampBoundaries() {
        let alarm = ArrivalAlarm(radius: 5000)
        XCTAssertTrue(alarm.accepts(accuracy: 100, age: 15))
        XCTAssertTrue(alarm.accepts(accuracy: 0, age: -2))
        XCTAssertFalse(alarm.accepts(accuracy: 101, age: 1))
        XCTAssertFalse(alarm.accepts(accuracy: .nan, age: 0))
    }

    func testMonthlyResetAndExpiry() {
        func commuter(reset: Date, expiry: Date) -> Subscription {
            Subscription(userId: "test", subscriptionType: .commuterMonthly,
                startDate: .distantPast, expiryDate: expiry, freeTripsUsed: 0,
                lastFreeTripDate: nil, totalTripsCompleted: 30, lightPackTripsRemaining: 0,
                lightPackPurchaseDate: nil, monthlyTripsUsed: 30,
                monthlyTripsResetDate: reset, overageCharges: 0)
        }
        XCTAssertFalse(commuter(reset: .distantFuture, expiry: .distantFuture).canMakeTrip)
        XCTAssertTrue(commuter(reset: .distantPast, expiry: .distantFuture).canMakeTrip)
        XCTAssertEqual(commuter(reset: .distantPast, expiry: .distantFuture).remainingTrips, 30)
        XCTAssertFalse(commuter(reset: .distantPast, expiry: .distantPast).canMakeTrip)
    }

    func testFreePlanUsesStoredTimeZone() {
        var plan = Subscription(userId: "test", subscriptionType: .free,
            startDate: .distantPast, expiryDate: nil, freeTripsUsed: 1,
            lastFreeTripDate: Date(), totalTripsCompleted: 1, lightPackTripsRemaining: 0,
            lightPackPurchaseDate: nil, monthlyTripsUsed: 0, monthlyTripsResetDate: nil,
            overageCharges: 0)
        plan.timeZone = "America/New_York"
        XCTAssertEqual(plan.allowanceCalendar.timeZone.identifier, plan.timeZone)
        XCTAssertFalse(plan.canMakeTrip)
        XCTAssertEqual(plan.remainingTrips, 0)
    }
}
