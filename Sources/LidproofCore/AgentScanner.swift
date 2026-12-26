import Foundation

public struct ProcessSample: Equatable {
    public let pid: Int
    public let parent: Int
    public let cpuSeconds: Double
    public let arguments: [String]
}

/// Finds AI coding agents in `ps` output and works out which are using CPU.
public struct AgentScanner {
    public static let psArguments = ["-axo", "pid=,ppid=,time=,args="]

    public static let agents: Set<String> = [
        "claude", "codex", "gemini", "aider", "opencode", "cursor-agent",
        "copilot", "goose", "amp", "crush", "qwen", "droid",
    ]
    static let runtimes: Set<String> = ["node", "bun", "deno", "python", "python3", "uv", "Python"]

    /// Share of one core, counting child processes, above which an agent is working.
    public var threshold: Double
    private var previous: (cpu: [Int: Double], at: Date)?

    public init(threshold: Double = 0.04) { self.threshold = threshold }

    public static func parse(_ output: String) -> [ProcessSample] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard parts.count >= 4, let pid = Int(parts[0]), let parent = Int(parts[1]),
                  let cpu = seconds(parts[2]) else { return nil }
            return ProcessSample(pid: pid, parent: parent, cpuSeconds: cpu, arguments: Array(parts[3...]))
        }
    }

    /// Accepts `m:ss.cc`, `h:mm:ss` and `d-hh:mm:ss`.
    static func seconds(_ text: String) -> Double? {
        var days = 0.0
        var clock = Substring(text)
        if let dash = text.firstIndex(of: "-") {
            guard let d = Double(text[..<dash]) else { return nil }
            days = d
            clock = text[text.index(after: dash)...]
        }
        var total = 0.0
        for part in clock.split(separator: ":") {
            guard let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        return days * 86_400 + total
    }

    public static func agentName(_ arguments: [String]) -> String? {
        guard let first = arguments.first else { return nil }
        let program = base(first)
        if agents.contains(program) { return program }
        guard runtimes.contains(program) || program.hasPrefix("python3."),
              let script = arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) else { return nil }
        if script.contains("/claude-code/") { return "claude" }
        let name = base(script)
        return agents.contains(name) ? name : nil
    }

    private static func base(_ path: String) -> String {
        var name = path.split(separator: "/").last.map(String.init) ?? path
        for suffix in [".js", ".mjs", ".py"] where name.hasSuffix(suffix) {
            name.removeLast(suffix.count)
        }
        return name
    }

    /// Names of agents that used enough CPU since the last call. The first call only records a baseline.
    public mutating func busyAgents(in samples: [ProcessSample], at now: Date) -> Set<String> {
        let cpu = Dictionary(samples.map { ($0.pid, $0.cpuSeconds) }, uniquingKeysWith: { a, _ in a })
        defer { previous = (cpu, now) }
        guard let previous, now > previous.at else { return [] }
        let elapsed = now.timeIntervalSince(previous.at)

        let children = Dictionary(grouping: samples, by: \.parent)
        var busy: Set<String> = []
        for sample in samples {
            guard let name = Self.agentName(sample.arguments) else { continue }
            var used = 0.0
            var seen: Set<Int> = []
            var stack = [sample]
            while let process = stack.popLast() {
                guard seen.insert(process.pid).inserted else { continue }
                used += max(0, process.cpuSeconds - (previous.cpu[process.pid] ?? 0))
                stack.append(contentsOf: children[process.pid] ?? [])
            }
            if used / elapsed >= threshold { busy.insert(name) }
        }
        return busy
    }
}
