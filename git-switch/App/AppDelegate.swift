import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, MenuBuilderDelegate {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    private var statusItem: NSStatusItem!
    private let identityStore = IdentityStore()
    private let editorRegistry = EditorRegistry()
    private let focusTracker = FocusTracker()
    private let workspaceResolver = WorkspaceResolver()
    private let axFocusObserver = AXFocusObserver()
    private let gitService = GitService.shared
    private let menuBuilder = MenuBuilder()
    private var settingsWindowController: SettingsWindowController?
    private var cachedState: MenuState?
    private var refreshTask: Task<Void, Never>?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBuilder.delegate = self

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.title = ""
            button.image = Self.makeMenuBarIcon()
            button.imagePosition = .imageOnly
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        focusTracker.start()

        // Observe focus changes within already-running editor apps
        attachAXObserversToRunningEditors()
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )

        // Prompt for AX on first launch
        _ = AXPermissions.isTrusted(promptIfNeeded: true)

        // Subscribe to focus changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(frontmostChanged),
            name: .gitSwitchFrontmostChanged,
            object: nil
        )

        // Initial refresh
        refreshMenuState()
    }

    private static func makeMenuBarIcon() -> NSImage? {
        let image = NSImage(named: "MenubarIcon")
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        return image
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        focusTracker.refreshFromWorkspace()
        // Block briefly waiting for an up-to-date state so the menu reflects the
        // currently focused window — not whatever was cached from a prior open.
        let state = computeMenuStateBlocking(timeout: 0.4)
        cachedState = state
        menuBuilder.populate(menu: menu, state: state)
    }

    private final class StateBox: @unchecked Sendable {
        var value: MenuState?
    }

    private func computeMenuStateBlocking(timeout: TimeInterval) -> MenuState {
        refreshTask?.cancel()
        let box = StateBox()
        refreshTask = Task { @MainActor [box] in
            let s = await self.computeMenuState()
            box.value = s
        }

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let s = box.value { return s }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        if let s = box.value { return s }
        return cachedState ?? MenuState(
            globalIdentity: GitIdentity(name: nil, email: nil),
            profiles: identityStore.profiles,
            frontEditorName: nil,
            workspaceURL: nil,
            localIdentity: nil,
            axTrusted: AXPermissions.isTrusted(promptIfNeeded: false),
            confidence: nil
        )
    }

    @objc private func frontmostChanged() {
        refreshMenuState()
    }

    private func attachAXObserversToRunningEditors() {
        for app in NSWorkspace.shared.runningApplications {
            guard let bid = app.bundleIdentifier, editorRegistry.isSupported(bundleID: bid) else { continue }
            axFocusObserver.observe(pid: app.processIdentifier)
        }
    }

    @objc private func appLaunched(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let bid = app.bundleIdentifier,
              editorRegistry.isSupported(bundleID: bid) else { return }
        axFocusObserver.observe(pid: app.processIdentifier)
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let pid = app.processIdentifier
        axFocusObserver.stopObserving(pid: pid)
        workspaceResolver.clearLastGood(pid: pid)
    }

    private func refreshMenuState() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            let state = await computeMenuState()
            guard !Task.isCancelled else { return }
            self.cachedState = state
        }
    }

    private func computeMenuState() async -> MenuState {
        let global = try? await gitService.globalIdentity()
        let profiles = identityStore.profiles
        let axTrusted = AXPermissions.isTrusted(promptIfNeeded: false)

        guard let frontPID = focusTracker.frontPID,
              let bundleID = focusTracker.frontBundleID,
              editorRegistry.isSupported(bundleID: bundleID) else {
            return MenuState(
                globalIdentity: global ?? GitIdentity(name: nil, email: nil),
                profiles: profiles,
                frontEditorName: nil,
                workspaceURL: nil,
                localIdentity: nil,
                axTrusted: axTrusted,
                confidence: nil
            )
        }

        let editorName = editorRegistry.displayName(for: bundleID)

        if !axTrusted {
            return MenuState(
                globalIdentity: global ?? GitIdentity(name: nil, email: nil),
                profiles: profiles,
                frontEditorName: editorName,
                workspaceURL: nil,
                localIdentity: nil,
                axTrusted: false,
                confidence: nil
            )
        }

        if let resolution = await workspaceResolver.resolve(pid: frontPID, bundleID: bundleID) {
            let local = try? await gitService.localIdentity(repo: resolution.url)
            return MenuState(
                globalIdentity: global ?? GitIdentity(name: nil, email: nil),
                profiles: profiles,
                frontEditorName: editorName,
                workspaceURL: resolution.url,
                localIdentity: local,
                axTrusted: true,
                confidence: resolution.confidence
            )
        }

        return MenuState(
            globalIdentity: global ?? GitIdentity(name: nil, email: nil),
            profiles: profiles,
            frontEditorName: editorName,
            workspaceURL: nil,
            localIdentity: nil,
            axTrusted: true,
            confidence: nil
        )
    }

    // MARK: - MenuBuilderDelegate

    func switchGlobalIdentity(_ sender: NSMenuItem) {
        guard let profile = sender.representedObject as? Identity else { return }
        Task {
            try? await gitService.setGlobalIdentity(profile)
            refreshMenuState()
        }
    }

    func switchLocalIdentity(_ sender: NSMenuItem) {
        guard let profile = sender.representedObject as? Identity,
              let state = cachedState,
              let repo = state.workspaceURL else { return }
        Task {
            try? await gitService.setLocalIdentity(profile, repo: repo)
            refreshMenuState()
        }
    }

    func unsetLocalIdentity(_ sender: NSMenuItem) {
        guard let state = cachedState,
              let repo = state.workspaceURL else { return }
        Task {
            try? await gitService.unsetLocal(repo: repo)
            refreshMenuState()
        }
    }

    func pickRepoManually(_ sender: NSMenuItem) {
        guard let editorPID = focusTracker.frontPID else { return }

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        panel.message = "Select the repository folder"

        panel.begin { [weak self] result in
            guard let self, result == .OK,
                  let url = panel.url else { return }
            self.workspaceResolver.setManualPick(pid: editorPID, url: url)
            self.refreshMenuState()
        }
    }

    func openAccessibilitySettings(_ sender: NSMenuItem) {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func openSettings(_ sender: NSMenuItem) {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(store: identityStore, registry: editorRegistry)
        }
        settingsWindowController?.show()
    }

    func quit(_ sender: NSMenuItem) {
        NSApp.terminate(nil)
    }
}
