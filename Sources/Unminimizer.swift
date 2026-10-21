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
        guard err == .success, let windows = windowsRef as? [AXUIElement] else {
            Logger.log("unminimizeAll(pid: \(pid)): kAXWindowsAttribute read failed, AXError=\(err.rawValue)")
            return 0
        }
        Logger.log("unminimizeAll(pid: \(pid)): found \(windows.count) window(s)")

        var restored = 0
        for (i, window) in windows.enumerated() {
            var minimizedRef: CFTypeRef?
            let mErr = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef)
            guard mErr == .success else {
                Logger.log("  window[\(i)]: kAXMinimizedAttribute read failed, AXError=\(mErr.rawValue)")
                continue
            }
            guard let isMinimized = (minimizedRef as? NSNumber)?.boolValue, isMinimized else {
                Logger.log("  window[\(i)]: not minimized, skipping")
                continue
            }

            let setErr = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            Logger.log("  window[\(i)]: was minimized, setAttribute AXError=\(setErr.rawValue)")
            if setErr == .success { restored += 1 }
        }
        return restored
    }

    /// Target resolved by pid (used for the "frontmost app" path — see AppDelegate's
    /// frontmost tracker; by the time we're asked to act, NSWorkspace.frontmostApplication
    /// may already report *this* app, since invoking us via a Service/URL activates us).
    static func run(pid: pid_t) throws -> Int {
        let trusted = AXIsProcessTrusted()
        Logger.log("run(pid: \(pid)): AXIsProcessTrusted() = \(trusted)")
        guard trusted else { throw UnminimizeError.notTrusted }
        return unminimizeAll(pid: pid)
    }

    /// Target resolved by bundle identifier (explicit, used for per-app Shortcuts).
    static func run(bundleIdentifier: String) throws -> Int {
        let trusted = AXIsProcessTrusted()
        Logger.log("run(bundleIdentifier: \(bundleIdentifier)): AXIsProcessTrusted() = \(trusted)")
        guard trusted else { throw UnminimizeError.notTrusted }

        guard let match = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            Logger.log("no running app with bundle id '\(bundleIdentifier)'")
            throw UnminimizeError.appNotFound(bundleIdentifier)
        }
        Logger.log("target app: \(match.localizedName ?? "?") (\(bundleIdentifier)), pid=\(match.processIdentifier)")

        return unminimizeAll(pid: match.processIdentifier)
    }
}
