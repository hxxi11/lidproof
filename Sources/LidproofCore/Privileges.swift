import Foundation

/// The one privileged thing Lidproof does: `pmset -a disablesleep`.
/// A sudoers rule permits exactly the two commands below for one user, and nothing else.
public enum Privileges {
    public static let rulePath = "/etc/sudoers.d/lidproof"

    public static func rule(uid: UInt32) -> String {
        "#\(uid) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
    }

    /// Run once as root. Installs the rule, then deletes it again if visudo finds a problem.
    public static func installScript(uid: UInt32) -> String {
        "umask 337 && echo '\(rule(uid: uid))' > \(rulePath)"
            + " && { /usr/sbin/visudo -cqf \(rulePath) || { /bin/rm -f \(rulePath); exit 1; }; }"
    }

    public static let removeScript = "/usr/bin/pmset -a disablesleep 0; /bin/rm -f \(rulePath)"
}
