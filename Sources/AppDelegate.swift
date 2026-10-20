import Cocoa

/// Registered in Info.plist as the NSServices provider. The selector name
/// (minus the trailing :userData:error:) must match NSMessage there.
final class ServiceProvider: NSObject {
    @objc func unminimizeFrontmost(
        _ pboard: NSPasteboard,
        userData: String,
        error outError: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        do {
            let count = try Unminimizer.run(bundleIdentifier: nil)
            NSLog("Unminimize Windows: restored \(count) window(s).")
        } catch {
            NSLog("Unminimize Windows: \(error)")
            outError.pointee = "\(error)" as NSString
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let serviceProvider = ServiceProvider()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = serviceProvider
        NSUpdateDynamicServices()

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
        for url in urls {
            perform(bundleIdentifier: url.host)
        }
    }

    private func perform(bundleIdentifier: String?) {
        do {
            let count = try Unminimizer.run(bundleIdentifier: bundleIdentifier)
            NSLog("Unminimize Windows: restored \(count) window(s) for \(bundleIdentifier ?? "frontmost app").")
        } catch UnminimizeError.notTrusted {
            promptForAccessibility()
        } catch {
            NSLog("Unminimize Windows: \(error)")
        }
    }

    private func promptForAccessibility() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = "Grant Unminimize Windows access in System Settings > Privacy & Security > Accessibility, then try again."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
}
