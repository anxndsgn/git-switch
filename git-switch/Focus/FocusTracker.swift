import AppKit
import Combine

extension Notification.Name {
    static let gitSwitchFrontmostChanged = Notification.Name("gitSwitchFrontmostChanged")
}

@MainActor
final class FocusTracker {
    @Published private(set) var frontBundleID: String?
    @Published private(set) var frontPID: pid_t?

    private var cancellable: AnyCancellable?
    private let ownBundleID = Bundle.main.bundleIdentifier
    private let ignoredBundleIDs: Set<String> = [
        "com.apple.systemuiserver",
        "com.apple.controlcenter",
        "com.apple.dock",
    ]

    func start() {
        let nc = NotificationCenter.default
        cancellable = nc.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.updateFrontmost(from: app, notificationCenter: nc)
            }

        // Seed initial
        refreshFromWorkspace()
    }

    func refreshFromWorkspace() {
        guard let front = NSWorkspace.shared.frontmostApplication else { return }
        updateFrontmost(from: front, notificationCenter: NotificationCenter.default)
    }

    private func updateFrontmost(from app: NSRunningApplication, notificationCenter: NotificationCenter) {
        guard let bundleID = app.bundleIdentifier,
              bundleID != ownBundleID,
              !ignoredBundleIDs.contains(bundleID) else {
            return
        }
        frontBundleID = bundleID
        frontPID = app.processIdentifier
        notificationCenter.post(name: .gitSwitchFrontmostChanged, object: nil)
    }

    func stop() {
        cancellable?.cancel()
        cancellable = nil
    }
}
