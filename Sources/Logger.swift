import os

/// Routes everything through the unified logging system (no file to manage) —
/// inspect with Console.app or:
///   log stream --predicate 'subsystem == "net.laurinolli.UnminimizeWindows"'
struct Logger {
    private static let osLog = OSLog(subsystem: "net.laurinolli.UnminimizeWindows", category: "general")

    static func log(_ message: String) {
        os_log("%{public}@", log: osLog, type: .default, message)
    }
}
