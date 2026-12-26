import AppKit
import LidproofCore

/// Decides every few seconds whether the Mac may sleep, and applies the answer.
@MainActor
final class Controller {
    private let defaults = UserDefaults.standard
    private let markers = Markers(directory: Paths.busy)
    private var scanner = AgentScanner()
    private var timer: Timer?
    private var tick = 0
    private var lastBusy: Date?
    private var busyStreak = 0
    private var scanning = false
    private var lidWasClosed = false

    private(set) var decision: Decision = .idle
    private(set) var agents: Set<String> = []
    private(set) var failed = false
    var onChange: () -> Void = {}

    private(set) var onUntil: Date?
    private(set) var mode: Mode {
        didSet { defaults.set(mode.rawValue, forKey: "mode") }
    }
    var batteryFloor: Int {
        get { defaults.object(forKey: "batteryFloor") as? Int ?? 20 }
        set { defaults.set(newValue, forKey: "batteryFloor"); update() }
    }
    var graceMinutes: Int {
        get { defaults.object(forKey: "graceMinutes") as? Int ?? 3 }
        set { defaults.set(newValue, forKey: "graceMinutes"); update() }
    }

    init() {
        // "Stay awake" is never restored at launch: it would be easy to forget.
        let saved = Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .auto
        mode = saved == .on ? .auto : saved
    }

    func start() {
        if isEngaged { release() } // left over from a crash or a restart
        Power.startWatchdog()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        step()
    }

    func setMode(_ mode: Mode, for duration: TimeInterval? = nil) {
        onUntil = mode == .on ? duration.map { Date() + $0 } : nil
        self.mode = mode
        update()
    }

    func stop() {
        timer?.invalidate()
        if isEngaged { release() }
    }

    private var isEngaged: Bool { FileManager.default.fileExists(atPath: Paths.engaged.path) }

    private func step() {
        if mode == .auto && tick % 2 == 0 { scan() }
        tick += 1
        update()
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        Task { [weak self] in
            let output = await Task.detached { run("/bin/ps", AgentScanner.psArguments).output }.value
            guard let self else { return }
            self.scanning = false
            let busy = self.scanner.busyAgents(in: AgentScanner.parse(output), at: Date())
            // Two busy samples in a row, so a single blip doesn't count as work.
            self.busyStreak = busy.isEmpty ? 0 : self.busyStreak + 1
            if self.busyStreak >= 2 {
                self.lastBusy = Date()
                self.agents = busy
            }
            self.update()
        }
    }

    func update() {
        let now = Date()
        if mode == .auto, markers.active(at: now) > 0 {
            lastBusy = now
            if agents.isEmpty { agents = ["agent"] }
        }
        let battery = Power.battery
        let policy = Policy(grace: Double(graceMinutes) * 60, batteryFloor: batteryFloor)
        decision = policy.decide(Conditions(
            mode: mode, lastBusy: lastBusy, onUntil: onUntil, onBattery: battery.onBattery,
            batteryPercent: battery.percent, tooHot: Power.tooHot, now: now))
        if decision == .timerEnded { setMode(.auto); return }
        if decision == .idle { agents = [] }
        apply()
        onChange()
    }

    private func apply() {
        let lidClosed = Power.lidClosed
        if decision.keepAwake {
            if !Power.sleepDisabled {
                // Recorded first, so the watchdog knows even if we die in between.
                FileManager.default.createFile(atPath: Paths.engaged.path, contents: nil)
                failed = !Power.setSleepDisabled(true)
                if failed { try? FileManager.default.removeItem(at: Paths.engaged) }
            }
            // The Mac stays on, but the screen needn't. This also triggers the lock screen
            // if the user requires a password after the display turns off.
            if lidClosed && !lidWasClosed && !Power.hasExternalDisplay {
                run("/usr/bin/pmset", ["displaysleepnow"])
            }
        } else if isEngaged {
            release()
            // macOS only sleeps at the moment the lid shuts, so do it now if that has passed.
            if !isEngaged && lidClosed && !Power.hasExternalDisplay {
                run("/usr/bin/pmset", ["sleepnow"])
            }
        }
        lidWasClosed = lidClosed
    }

    private func release() {
        failed = !Power.setSleepDisabled(false)
        if !failed { try? FileManager.default.removeItem(at: Paths.engaged) }
    }
}
