import AppKit
import IOKit
import IOKit.ps
import LidproofCore

/// Runs a command without a shell. Blocks, so call it off the main thread unless it is quick.
@discardableResult
func run(_ path: String, _ arguments: [String]) -> (status: Int32, output: String) {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do { try process.run() } catch { return (-1, "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".lidproof")
    static let busy = home.appendingPathComponent("busy")
    static let script = home.appendingPathComponent("bin/lidproof")
    /// Exists while Lidproof itself has turned sleep off, so it only ever undoes its own change.
    static let engaged = home.appendingPathComponent("engaged")
    static let claudeSettings = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/settings.json").resolvingSymlinksInPath()
}

enum Power {
    private static func rootDomainFlag(_ key: String) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? Bool) ?? false
    }

    static var lidClosed: Bool { rootDomainFlag("AppleClamshellState") }
    static var sleepDisabled: Bool { rootDomainFlag("SleepDisabled") }

    static var hasExternalDisplay: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return false }
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    static var battery: (onBattery: Bool, percent: Int?) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return (false, nil) }
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let onBattery = d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            guard let now = d[kIOPSCurrentCapacityKey] as? Int, let full = d[kIOPSMaxCapacityKey] as? Int, full > 0
            else { return (onBattery, nil) }
            return (onBattery, now * 100 / full)
        }
        return (false, nil)
    }

    static var tooHot: Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    static var isAuthorised: Bool { FileManager.default.fileExists(atPath: Privileges.rulePath) }

    static func setSleepDisabled(_ disabled: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"]).status == 0
    }

    /// Shows the standard macOS administrator prompt.
    static func runAsAdministrator(_ script: String) -> Bool {
        var error: NSDictionary?
        let source = "do shell script \"\(script)\" with prompt \"Lidproof needs permission to turn lid-close sleep on and off.\" with administrator privileges"
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil
    }

    /// Outlives the app: if Lidproof crashes or is force-quit, this puts sleep back.
    static func startWatchdog() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", """
            while kill -0 "$1" 2>/dev/null; do sleep 5; done
            [ -f "$2" ] && sudo -n /usr/bin/pmset -a disablesleep 0 && rm -f "$2"
            """, "lidproof-watchdog", String(ProcessInfo.processInfo.processIdentifier), Paths.engaged.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try? process.run()
    }
}
