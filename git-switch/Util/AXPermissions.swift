import ApplicationServices

enum AXPermissions {
    static func isTrusted(promptIfNeeded: Bool) -> Bool {
        let options: [String: Any] = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: promptIfNeeded
        ]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}
