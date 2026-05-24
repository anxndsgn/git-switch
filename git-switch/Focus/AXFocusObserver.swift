import ApplicationServices
import AppKit

private let axCallback: AXObserverCallback = { _, _, _, _ in
    DispatchQueue.main.async {
        NotificationCenter.default.post(name: .gitSwitchFrontmostChanged, object: nil)
    }
}

@MainActor
final class AXFocusObserver {
    private struct Entry {
        let observer: AXObserver
        let app: AXUIElement
    }

    private var entries: [pid_t: Entry] = [:]

    private let notifications: [String] = [
        kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification,
        kAXTitleChangedNotification,
        kAXFocusedUIElementChangedNotification,
        kAXWindowMiniaturizedNotification,
        kAXApplicationActivatedNotification,
    ]

    func observe(pid: pid_t) {
        guard entries[pid] == nil else { return }
        guard AXIsProcessTrusted() else { return }

        var observer: AXObserver?
        let result = AXObserverCreate(pid, axCallback, &observer)
        guard result == .success, let observer else { return }

        let app = AXUIElementCreateApplication(pid)
        for notif in notifications {
            AXObserverAddNotification(observer, app, notif as CFString, nil)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        entries[pid] = Entry(observer: observer, app: app)
    }

    func stopObserving(pid: pid_t) {
        guard let entry = entries.removeValue(forKey: pid) else { return }
        for notif in notifications {
            AXObserverRemoveNotification(entry.observer, entry.app, notif as CFString)
        }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(entry.observer), .defaultMode)
    }

    func stopAll() {
        for pid in Array(entries.keys) {
            stopObserving(pid: pid)
        }
    }
}
