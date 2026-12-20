import XCTest
@testable import Drawers
final class ParkingTests:XCTestCase {
    let time=Date(timeIntervalSinceReferenceDate:150000)
    func testFreshness(){
        XCTAssertFalse(ParkingTicket.fresh(time,at:time.addingTimeInterval(-1)))
        XCTAssertTrue(ParkingTicket.fresh(time,at:time))
        XCTAssertTrue(ParkingTicket.fresh(time,at:time.addingTimeInterval(119)))
        XCTAssertFalse(ParkingTicket.fresh(time,at:time.addingTimeInterval(120)))
        XCTAssertFalse(ParkingTicket.fresh(time,at:time.addingTimeInterval(600)))
    }
    func testDisconnectDeduplication(){
        XCTAssertFalse(ParkingTicket.duplicate(nil,at:time))
        XCTAssertTrue(ParkingTicket.duplicate(time,at:time.addingTimeInterval(25)))
        XCTAssertTrue(ParkingTicket.duplicate(time,at:time.addingTimeInterval(179)))
        XCTAssertFalse(ParkingTicket.duplicate(time,at:time.addingTimeInterval(180)))
    }
}
