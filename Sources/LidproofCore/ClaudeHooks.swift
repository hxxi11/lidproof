import Foundation

/// Adds and removes Lidproof's entries in Claude Code's settings.json, leaving everything else alone.
public enum ClaudeHooks {
    public static let events = ["UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "SessionEnd"]
    static let script = "$HOME/.lidproof/bin/lidproof"
    /// Does nothing if Lidproof has been deleted, and never fails a Claude Code turn.
    public static let command = "[ -x \"\(script)\" ] && \"\(script)\" hook || true"

    public enum Failure: Error { case unreadableSettings }

    public static func isInstalled(in data: Data?) -> Bool {
        guard let root = try? parse(data), let hooks = root["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { event in
            (hooks[event] as? [[String: Any]] ?? []).contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains(where: isOurs)
            }
        }
    }

    public static func adding(to data: Data?) throws -> Data {
        var root = try parse(removing(from: data))
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        for event in events {
            guard var groups = (hooks[event] ?? [[String: Any]]()) as? [[String: Any]] else {
                throw Failure.unreadableSettings
            }
            groups.append(["hooks": [["type": "command", "command": command, "timeout": 5] as [String: Any]]])
            hooks[event] = groups
        }
        root["hooks"] = hooks
        return try serialize(root)
    }

    public static func removing(from data: Data?) throws -> Data {
        var root = try parse(data)
        guard var hooks = root["hooks"] as? [String: Any] else {
            if root["hooks"] != nil { throw Failure.unreadableSettings }
            return try serialize(root)
        }
        for event in events {
            guard let groups = hooks[event] as? [[String: Any]] else { continue }
            let kept = groups.compactMap { group -> [String: Any]? in
                guard let entries = group["hooks"] as? [[String: Any]], entries.contains(where: isOurs)
                else { return group }
                let others = entries.filter { !isOurs($0) }
                if others.isEmpty { return nil }
                var copy = group
                copy["hooks"] = others
                return copy
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        return try serialize(root)
    }

    private static func isOurs(_ hook: [String: Any]) -> Bool {
        (hook["command"] as? String)?.contains("/.lidproof/bin/lidproof") == true
    }

    private static func parse(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.allSatisfy({ [9, 10, 13, 32].contains($0) }) else { return [:] }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw Failure.unreadableSettings
        }
        return root
    }

    private static func serialize(_ root: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: root,
                                   options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}
