import Foundation

/// Tracks the room's background loudness. Falls quickly to quiet levels and rises slowly,
/// so a fan or air conditioner becomes "silence" while snores and voices stand out.
struct NoiseFloorTracker {
    private(set) var floor: Float?
    var minimum: Float = -90
    /// Seconds for the floor to follow a louder room.
    var riseTimeConstant: Double = 45
    /// Seconds for the floor to follow a quieter room.
    var fallTimeConstant: Double = 0.5

    mutating func update(level: Float, dt: Double) {
        guard let current = floor else {
            floor = max(level, minimum)
            return
        }
        let tau = level < current ? fallTimeConstant : riseTimeConstant
        let alpha = Float(min(1, dt / tau))
        floor = max(minimum, current + (level - current) * alpha)
    }

    func levelAboveFloor(_ level: Float) -> Float {
        guard let floor else { return 0 }
        return max(0, level - floor)
    }
}
