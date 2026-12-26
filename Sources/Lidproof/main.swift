import AppKit
import LidproofCore
import ServiceManagement

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { handler() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = Controller()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        installScript()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        controller.onChange = { [weak self] in self?.refreshIcon() }
        controller.start()
        if !Power.isAuthorised { welcome() }
    }

    func applicationWillTerminate(_ notification: Notification) { controller.stop() }

    private func installScript() {
        let manager = FileManager.default
        try? manager.createDirectory(at: Paths.busy, withIntermediateDirectories: true)
        try? manager.createDirectory(at: Paths.script.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let source = Bundle.main.url(forResource: "lidproof", withExtension: nil),
              let data = try? Data(contentsOf: source) else { return }
        try? data.write(to: Paths.script, options: .atomic)
        try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Paths.script.path)
    }

    // MARK: Status

    private var needsSetup: Bool { !Power.isAuthorised }

    private func refreshIcon() {
        let symbol: String
        if needsSetup || controller.failed {
            symbol = "exclamationmark.triangle"
        } else {
            symbol = controller.decision.keepAwake ? "bolt.fill" : "moon.zzz"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: statusText)
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = "Lidproof: \(statusText)"
    }

    private var statusText: String {
        if needsSetup { return "Setup needed" }
        if controller.failed { return "Couldn't change the sleep setting" }
        switch controller.decision {
        case .agentWorking:
            let names = controller.agents.sorted().joined(separator: ", ")
            return "Staying awake: \(names.isEmpty ? "agent" : names) working"
        case .coolingDown: return "Staying awake: agent just finished"
        case .manual:
            guard let end = controller.onUntil else { return "Staying awake until you stop it" }
            return "Staying awake until \(end.formatted(date: .omitted, time: .shortened))"
        case .idle, .timerEnded: return "Normal sleep: no agent working"
        case .off: return "Off"
        case .lowBattery: return "Normal sleep: battery low"
        case .tooHot: return "Normal sleep: Mac is too hot"
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if needsSetup {
            menu.addItem(ActionItem("Finish Setup…") { [weak self] in self?.authorise() })
        }
        menu.addItem(.separator())

        menu.addItem(ActionItem("Auto: While Agents Work", checked: controller.mode == .auto) { [weak self] in
            self?.controller.setMode(.auto)
        })
        let durations: [(String, TimeInterval?)] = [
            ("For 1 Hour", 3600), ("For 3 Hours", 10_800), ("For 8 Hours", 28_800), ("Until I Stop It", nil),
        ]
        menu.addItem(submenu("Stay Awake", checked: controller.mode == .on, durations.map { title, duration in
            ActionItem(title) { [weak self] in self?.controller.setMode(.on, for: duration) }
        }))
        menu.addItem(ActionItem("Off", checked: controller.mode == .off) { [weak self] in
            self?.controller.setMode(.off)
        })
        menu.addItem(.separator())

        menu.addItem(submenu("Allow Sleep Below", [10, 20, 30, 50].map { percent in
            ActionItem("\(percent)% Battery", checked: controller.batteryFloor == percent) { [weak self] in
                self?.controller.batteryFloor = percent
            }
        }))
        menu.addItem(submenu("Wait After Work Ends", [1, 3, 10, 30].map { minutes in
            ActionItem(minutes == 1 ? "1 Minute" : "\(minutes) Minutes",
                       checked: controller.graceMinutes == minutes) { [weak self] in
                self?.controller.graceMinutes = minutes
            }
        }))
        let hooked = ClaudeHooks.isInstalled(in: try? Data(contentsOf: Paths.claudeSettings))
        menu.addItem(ActionItem("Connect to Claude Code", checked: hooked) { [weak self] in
            self?.setClaudeHooks(!hooked)
        })
        let atLogin = SMAppService.mainApp.status == .enabled
        menu.addItem(ActionItem("Open at Login", checked: atLogin) { [weak self] in
            do {
                if atLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            } catch {
                self?.alert("Couldn't change the login item", error.localizedDescription)
            }
        })
        menu.addItem(.separator())

        if !needsSetup {
            menu.addItem(ActionItem("Remove Permissions and Hooks…") { [weak self] in self?.uninstall() })
        }
        menu.addItem(ActionItem("Quit Lidproof") { NSApp.terminate(nil) })
    }

    private func submenu(_ title: String, checked: Bool = false, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.state = checked ? .on : .off
        let menu = NSMenu()
        items.forEach(menu.addItem)
        item.submenu = menu
        return item
    }

    // MARK: Setup

    @discardableResult
    private func alert(_ title: String, _ text: String, buttons: [String] = ["OK"]) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func welcome() {
        guard alert("Set up Lidproof", """
            macOS only lets an administrator turn off lid-close sleep. Lidproof will ask for your password once, \
            then add a rule that allows two commands: turning that setting on, and turning it off.

            Keep a closed, working Mac on a hard surface with air around it. Don't put it in a bag.
            """, buttons: ["Continue", "Later"]) else { return }
        authorise()
        let file = try? Data(contentsOf: Paths.claudeSettings)
        let hasClaude = FileManager.default.fileExists(atPath: Paths.claudeSettings.deletingLastPathComponent().path)
        if !needsSetup, hasClaude, !ClaudeHooks.isInstalled(in: file),
           alert("Connect to Claude Code?", """
            Lidproof can add hooks to ~/.claude/settings.json so it knows exactly when Claude starts and finishes. \
            Without them it estimates from CPU use. Your other settings are kept, and a backup is saved beside the file.
            """, buttons: ["Connect", "Not Now"]) {
            setClaudeHooks(true)
        }
    }

    private func authorise() {
        if !Power.runAsAdministrator(Privileges.installScript(uid: getuid())) {
            alert("Setup didn't finish", "Lidproof can't keep your Mac awake until you allow it. Choose Finish Setup from its menu to try again.")
        }
        controller.update()
    }

    private func setClaudeHooks(_ enabled: Bool) {
        let url = Paths.claudeSettings
        do {
            let manager = FileManager.default
            let current = manager.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
            let updated = try enabled ? ClaudeHooks.adding(to: current) : ClaudeHooks.removing(from: current)
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try current?.write(to: url.appendingPathExtension("lidproof-backup"), options: .atomic)
            try updated.write(to: url, options: .atomic)
        } catch {
            alert("Claude Code settings weren't changed", "Lidproof couldn't read or write \(url.path). Check that it contains valid JSON.")
        }
    }

    private func uninstall() {
        guard alert("Remove permissions and hooks?", "This restores normal sleep, deletes the administrator rule and disconnects Claude Code. You can then move Lidproof to the Trash.", buttons: ["Remove", "Cancel"]) else { return }
        controller.setMode(.off)
        if ClaudeHooks.isInstalled(in: try? Data(contentsOf: Paths.claudeSettings)) { setClaudeHooks(false) }
        guard Power.runAsAdministrator(Privileges.removeScript) else { return }
        try? SMAppService.mainApp.unregister()
        try? FileManager.default.removeItem(at: Paths.home)
        NSApp.terminate(nil)
    }
}

// Lets anyone read the exact script that setup runs as an administrator.
if CommandLine.arguments.contains("--print-setup-script") {
    print(Privileges.installScript(uid: getuid()))
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
