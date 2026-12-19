import Foundation

/// A fresh instance owns one trip. GPS and region events share the same latch.
struct ArrivalAlarm {
  let id: UUID
  init(radius: Double, id: UUID = UUID()) {
    self.id = id
    self.radius = radius
  }
  let radius: Double
  private(set) var fired = false

  func accepts(accuracy: Double, age: TimeInterval) -> Bool {
    (0...min(100, radius / 2)).contains(accuracy) && (-2...15).contains(age)
  }

  func remaining(from distance: Double) -> Double {
    max(0, distance - radius)
  }

  mutating func receive(distance: Double) -> Bool {
    guard distance.isFinite, distance >= 0, distance <= radius else { return false }
    return enter(regionID: id.uuidString)
  }

  mutating func enter(regionID: String) -> Bool {
    guard !fired, regionID == id.uuidString else { return false }
    fired = true
    return true
  }
}
