import AppKit
import ApplicationServices

enum UnminimizeError: Error, CustomStringConvertible {
    case notTrusted
    case appNotFound(String)
    case noFrontmostApp

    var description: String {
        switch self {
        case .notTrusted:
            return "Accessibility permission not granted."
        case .appNotFound(let id):
            return "No running app matches '\(id)'."
        case .noFrontmostApp:
            return "No frontmost application."
        }
    }
}

struct Unminimizer {
    /// Unminimizes every minimized window of the app with the given pid.
    /// Mirrors clicking each diamond-marked window in the Dock's per-app window list.
    @discardableResult
    static func unminimizeAll(pid: pid_t) -> Int {
        let appElement = AXUIElementCreateApplication(pid)

        var windowsRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        guard err == .success, let windows = windowsRef as? [AXUIElement] else { return 0 }

        var restored = 0
        for window in windows {
            var minimizedRef: CFTypeRef?
            let mErr = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef)
            guard mErr == .success,
                  let isMinimized = (minimizedRef as? NSNumber)?.boolValue,
                  isMinimized else { continue }

            let setErr = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            if setErr == .success { restored += 1 }
        }
        return restored
    }

    /// `bundleIdentifier` nil/empty -> frontmost app. Otherwise the named running app.
    static func run(bundleIdentifier: String?) throws -> Int {
        guard AXIsProcessTrusted() else { throw UnminimizeError.notTrusted }

        let target: NSRunningApplication
        if let bid = bundleIdentifier, !bid.isEmpty {
            guard let match = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bid }) else {
                throw UnminimizeError.appNotFound(bid)
            }
            target = match
        } else {
            guard let front = NSWorkspace.shared.frontmostApplication else {
                throw UnminimizeError.noFrontmostApp
            }
            target = front
        }

        return unminimizeAll(pid: target.processIdentifier)
    }
}
