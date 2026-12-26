import Foundation

/// Busy markers are empty files the `lidproof` script touches while an agent works.
public struct Markers {
    public let directory: URL
    /// A marker not touched for this long is ignored, so an interrupted or killed
    /// session can't hold the Mac awake.
    public var lifetime: TimeInterval

    public init(directory: URL, lifetime: TimeInterval = 600) {
        self.directory = directory
        self.lifetime = lifetime
    }

    public func active(at now: Date) -> Int {
        let manager = FileManager.default
        let names = (try? manager.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { name in
            guard !name.hasPrefix(".") else { return false }
            let path = directory.appendingPathComponent(name).path
            guard let modified = (try? manager.attributesOfItem(atPath: path))?[.modificationDate] as? Date
            else { return false }
            return now.timeIntervalSince(modified) < lifetime
        }.count
    }
}
