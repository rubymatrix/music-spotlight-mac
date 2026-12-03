import Foundation
import OSLog

private let logger = Logger(subsystem: "dev.musiccontroller", category: "applescript")

enum AppleScript {
    /// Runs a script and returns its result as text. NSAppleScript isn't thread-safe, so this
    /// stays on the main actor. The first call per app shows the macOS automation prompt.
    @MainActor
    @discardableResult
    static func run(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if let error {
            logger.error("AppleScript failed: \(error, privacy: .public)")
            return nil
        }
        return result.stringValue
    }
}
