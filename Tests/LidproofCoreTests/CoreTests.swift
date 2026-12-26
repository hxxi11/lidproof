import XCTest
@testable import LidproofCore

final class PolicyTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let policy = Policy(grace: 180, batteryFloor: 20)

    func testAutoFollowsAgent() {
        XCTAssertEqual(policy.decide(.init(mode: .auto, now: now)), .idle)
        XCTAssertEqual(policy.decide(.init(mode: .auto, lastBusy: now, now: now)), .agentWorking)
        XCTAssertEqual(policy.decide(.init(mode: .auto, lastBusy: now - 60, now: now)), .coolingDown)
        XCTAssertEqual(policy.decide(.init(mode: .auto, lastBusy: now - 180, now: now)), .idle)
    }

    func testManualTimer() {
        XCTAssertEqual(policy.decide(.init(mode: .on, now: now)), .manual)
        XCTAssertEqual(policy.decide(.init(mode: .on, onUntil: now + 1, now: now)), .manual)
        XCTAssertEqual(policy.decide(.init(mode: .on, onUntil: now, now: now)), .timerEnded)
    }

    func testSafetyLimitsBeatEveryMode() {
        for mode in [Mode.auto, .on] {
            XCTAssertEqual(policy.decide(.init(mode: mode, lastBusy: now, tooHot: true, now: now)), .tooHot)
            XCTAssertEqual(policy.decide(.init(mode: mode, lastBusy: now, onBattery: true, batteryPercent: 20, now: now)), .lowBattery)
            XCTAssertTrue(policy.decide(.init(mode: mode, lastBusy: now, onBattery: true, batteryPercent: 21, now: now)).keepAwake)
            XCTAssertTrue(policy.decide(.init(mode: mode, lastBusy: now, onBattery: false, batteryPercent: 5, now: now)).keepAwake)
        }
    }

    func testOffWins() {
        XCTAssertEqual(policy.decide(.init(mode: .off, lastBusy: now, now: now)), .off)
    }
}

final class ScannerTests: XCTestCase {
    func testParsesTimes() {
        XCTAssertEqual(AgentScanner.seconds("0:12.50"), 12.5)
        XCTAssertEqual(AgentScanner.seconds("01:02:03"), 3723)
        XCTAssertEqual(AgentScanner.seconds("1-00:00:01"), 86_401)
        XCTAssertNil(AgentScanner.seconds("abc"))
    }

    func testRecognisesAgents() {
        func name(_ s: String) -> String? { AgentScanner.agentName(s.split(separator: " ").map(String.init)) }
        XCTAssertEqual(name("claude --continue"), "claude")
        XCTAssertEqual(name("/opt/homebrew/bin/codex exec hi"), "codex")
        XCTAssertEqual(name("node /usr/local/lib/node_modules/@anthropic-ai/claude-code/cli.js"), "claude")
        XCTAssertEqual(name("node --no-warnings /opt/homebrew/bin/gemini"), "gemini")
        XCTAssertEqual(name("/x/bin/python3.12 /x/bin/aider"), "aider")
        XCTAssertNil(name("/Applications/Claude.app/Contents/MacOS/Claude"))
        XCTAssertNil(name("vim claude"))
        XCTAssertNil(name("node server.js"))
    }

    func testCountsChildProcessesAndIgnoresIdleAgents() {
        var scanner = AgentScanner(threshold: 0.04)
        let start = Date(timeIntervalSince1970: 0)
        let first = AgentScanner.parse(" 10 1 0:05.00 claude\n 11 10 0:00.00 make\n 20 1 0:09.00 codex\n 30 1 1:00.00 yes")
        XCTAssertEqual(first.count, 4)
        XCTAssertEqual(scanner.busyAgents(in: first, at: start), [])
        let second = AgentScanner.parse(" 10 1 0:05.01 claude\n 11 10 0:04.00 make\n 20 1 0:09.05 codex\n 30 1 1:10.00 yes")
        XCTAssertEqual(scanner.busyAgents(in: second, at: start + 10), ["claude"])
    }
}

final class MarkerTests: XCTestCase {
    func testStaleMarkersAreIgnored() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let markers = Markers(directory: directory, lifetime: 600)
        XCTAssertEqual(markers.active(at: Date()), 0)
        XCTAssertTrue(FileManager.default.createFile(atPath: directory.appendingPathComponent("a").path, contents: nil))
        XCTAssertEqual(markers.active(at: Date()), 1)
        XCTAssertEqual(markers.active(at: Date() + 700), 0)
    }
}

final class HookTests: XCTestCase {
    func object(_ data: Data) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    func testRoundTripKeepsUserSettings() throws {
        let original = Data(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}],"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"x"}]}]}}"#.utf8)
        let added = try ClaudeHooks.adding(to: original)
        XCTAssertTrue(ClaudeHooks.isInstalled(in: added))
        XCTAssertFalse(ClaudeHooks.isInstalled(in: original))
        XCTAssertEqual(try object(ClaudeHooks.adding(to: added)), try object(added), "installing twice adds nothing")
        XCTAssertEqual(try object(ClaudeHooks.removing(from: added)), try object(original))
    }

    func testMissingFile() throws {
        XCTAssertTrue(ClaudeHooks.isInstalled(in: try ClaudeHooks.adding(to: nil)))
    }

    func testRefusesInvalidJSON() {
        XCTAssertThrowsError(try ClaudeHooks.adding(to: Data("{ // comment".utf8)))
        XCTAssertThrowsError(try ClaudeHooks.adding(to: Data(#"{"hooks":{"Stop":"?"}}"#.utf8)))
    }
}

final class PrivilegeTests: XCTestCase {
    func testRuleIsExact() {
        XCTAssertEqual(Privileges.rule(uid: 501),
            "#501 ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1")
        // The script is embedded in an AppleScript string, so it must not need escaping.
        XCTAssertFalse(Privileges.installScript(uid: 501).contains("\""))
        XCTAssertFalse(Privileges.installScript(uid: 501).contains("\\"))
    }
}
