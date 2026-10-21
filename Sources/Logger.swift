import Foundation

/// Writes to both the unified log (NSLog, visible in Console.app / `log stream`)
/// and a plain file you can just `cat`/`tail`, since this app has no window to
/// show status in and triggering it from a shortcut makes live log streaming
/// awkward to line up.
struct Logger {
    static let logFileURL: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("UnminimizeWindows.log")
    }()

    static func log(_ message: String) {
        NSLog("%@", message)

        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: logFileURL.path) {
            if let handle = try? FileHandle(forWritingTo: logFileURL) {
                defer { try? handle.close() }
                handle.seekToEndOfFile()
                handle.write(data)
                return
            }
        }
        try? data.write(to: logFileURL)
    }
}
