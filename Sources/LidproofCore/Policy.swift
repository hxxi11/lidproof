import Foundation

public enum Mode: String, CaseIterable {
    case auto, on, off
}

public struct Conditions {
    public var mode: Mode
    /// When an agent was last seen working. Nil if never.
    public var lastBusy: Date?
    /// End of a timed "stay awake". Nil means until switched off.
    public var onUntil: Date?
    public var onBattery: Bool
    public var batteryPercent: Int?
    public var tooHot: Bool
    public var now: Date

    public init(mode: Mode, lastBusy: Date? = nil, onUntil: Date? = nil, onBattery: Bool = false,
                batteryPercent: Int? = nil, tooHot: Bool = false, now: Date = Date()) {
        self.mode = mode
        self.lastBusy = lastBusy
        self.onUntil = onUntil
        self.onBattery = onBattery
        self.batteryPercent = batteryPercent
        self.tooHot = tooHot
        self.now = now
    }
}

public enum Decision: Equatable {
    case agentWorking
    case coolingDown
    case manual
    case idle
    case off
    case timerEnded
    case lowBattery
    case tooHot

    public var keepAwake: Bool {
        switch self {
        case .agentWorking, .coolingDown, .manual: return true
        default: return false
        }
    }
}

public struct Policy {
    /// How long to stay awake after the last sign of work.
    public var grace: TimeInterval
    /// Allow sleep at or below this charge when unplugged.
    public var batteryFloor: Int

    public init(grace: TimeInterval = 180, batteryFloor: Int = 20) {
        self.grace = grace
        self.batteryFloor = batteryFloor
    }

    /// Safety limits come first: they apply in every mode.
    public func decide(_ c: Conditions) -> Decision {
        if c.mode == .off { return .off }
        if c.tooHot { return .tooHot }
        if c.onBattery, let percent = c.batteryPercent, percent <= batteryFloor { return .lowBattery }
        if c.mode == .on {
            if let end = c.onUntil, c.now >= end { return .timerEnded }
            return .manual
        }
        guard let last = c.lastBusy else { return .idle }
        let quiet = c.now.timeIntervalSince(last)
        if quiet < 15 { return .agentWorking }
        return quiet < grace ? .coolingDown : .idle
    }
}
