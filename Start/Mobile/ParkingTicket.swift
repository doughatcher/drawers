import Foundation

enum ParkingTicket {
    static let category="drawers.parked.review"
    static let lock="drawers.parked.lock"
    static func fresh(_ date:Date,at time:Date=Date())->Bool {
        (0..<120).contains(time.timeIntervalSince(date))
    }
}
extension ParkingTicket {
    static func duplicate(_ previous:Date?,at time:Date=Date())->Bool {
        guard let previous else {return false}
        return (0..<180).contains(time.timeIntervalSince(previous))
    }
}
