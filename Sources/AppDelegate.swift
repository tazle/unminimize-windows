import Cocoa

/// Registered in Info.plist as the NSServices provider. The selector name
/// (minus the trailing :userData:error:) must match NSMessage there.
final class ServiceProvider: NSObject {
    @objc func unminimizeFrontmost(
        _ pboard: NSPasteboard,
        userData: String,
        error outError: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        Logger.log("Service invoked (unminimizeFrontmost)")
        do {
            let count = try AppDelegate.shared.performFrontmost()
            Logger.log("restored \(count) window(s).")
        } catch {
            Logger.log("service error: \(error)")
            outError.pointee = "\(error)" as NSString
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate!

    private let serviceProvider = ServiceProvider()

    // Invoking us via a Service or a Shortcuts URL action activates this app, so by the
    // time our code runs NSWorkspace.frontmostApplication already reports *us*, not the
    // app the user actually meant. Track the last externally-activated app instead.
    private var lastExternalFrontmostApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger.log("applicationDidFinishLaunching, args=\(CommandLine.arguments)")
        AppDelegate.shared = self
        NSApp.servicesProvider = serviceProvider
        NSUpdateDynamicServices()
        startTrackingFrontmostApp()

        // Registers this app in System Settings > Privacy & Security > Accessibility
        // (unchecked) and shows the system consent dialog the first time it isn't trusted.
        // Must run on every launch, not just when an action is actually requested, so the
        // app shows up to approve even before the first real invocation.
        let trusted = promptForAccessibilityIfNeeded()
        Logger.log("startup trust check = \(trusted)")

        // Allow direct CLI testing: `.../UnminimizeWindows [bundle-id]`
        let args = Array(CommandLine.arguments.dropFirst())
        if !args.isEmpty {
            perform(bundleIdentifier: args[0])
            NSApp.terminate(nil)
        }
    }

    /// Handles the custom URL scheme used from Shortcuts' "Open URLs" action:
    ///   unminimize://            -> frontmost app
    ///   unminimize://<bundle-id> -> that app specifically
    func application(_ application: NSApplication, open urls: [URL]) {
        Logger.log("application(_:open:) received \(urls)")
        for url in urls {
            perform(bundleIdentifier: url.host)
        }
    }

    private func isSelf(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    private func startTrackingFrontmostApp() {
        if let current = NSWorkspace.shared.frontmostApplication, !isSelf(current) {
            lastExternalFrontmostApp = current
            Logger.log("initial external frontmost app: \(current.localizedName ?? "?") (\(current.bundleIdentifier ?? "?"))")
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(frontmostAppActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    @objc private func frontmostAppActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              !isSelf(app) else { return }
        lastExternalFrontmostApp = app
        Logger.log("tracked external frontmost app: \(app.localizedName ?? "?") (\(app.bundleIdentifier ?? "?"))")
    }

    @discardableResult
    func performFrontmost() throws -> Int {
        let current = NSWorkspace.shared.frontmostApplication
        if let current, !isSelf(current) {
            Logger.log("resolved frontmost via NSWorkspace: \(current.localizedName ?? "?")")
            return try Unminimizer.run(pid: current.processIdentifier)
        }
        if let tracked = lastExternalFrontmostApp {
            Logger.log("resolved frontmost via tracker: \(tracked.localizedName ?? "?")")
            return try Unminimizer.run(pid: tracked.processIdentifier)
        }
        // Cold start: we were just launched to handle this request and never observed
        // any prior activation. Fall back to the window server's own on-screen z-order.
        if let pid = Unminimizer.frontmostWindowOwnerPid(excluding: ProcessInfo.processInfo.processIdentifier) {
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid \(pid)"
            Logger.log("resolved frontmost via window z-order fallback: \(name)")
            return try Unminimizer.run(pid: pid)
        }
        Logger.log("no frontmost app resolvable by any method")
        throw UnminimizeError.noFrontmostApp
    }

    private func perform(bundleIdentifier: String?) {
        do {
            let count: Int
            let label: String
            if let bid = bundleIdentifier, !bid.isEmpty {
                count = try Unminimizer.run(bundleIdentifier: bid)
                label = bid
            } else {
                count = try performFrontmost()
                label = "frontmost app"
            }
            Logger.log("restored \(count) window(s) for \(label).")
        } catch UnminimizeError.notTrusted {
            Logger.log("not trusted yet, prompting.")
            promptForAccessibilityIfNeeded()
        } catch {
            Logger.log("perform error: \(error)")
        }
    }

    /// The only API that actually registers this app in the Accessibility list and
    /// (on a fresh grant) shows the system's own consent dialog. Plain AXIsProcessTrusted()
    /// only reads status — it never prompts or registers anything.
    @discardableResult
    private func promptForAccessibilityIfNeeded() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
