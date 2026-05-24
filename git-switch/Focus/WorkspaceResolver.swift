import ApplicationServices
import Foundation

enum ResolutionConfidence {
    case exact
    case heuristic
    case manual
}

struct Resolution {
    let url: URL
    let confidence: ResolutionConfidence
}

@MainActor
final class WorkspaceResolver {
    private var recentsReaders: [String: RecentsReader] = [:]
    private var manualPicks: [pid_t: URL] = [:]
    private var lastGood: [pid_t: (resolution: Resolution, time: Date)] = [:]
    private let lastGoodTTL: TimeInterval = 60
    private let appFolders: [String: String] = [
        "com.microsoft.VSCode": "Code",
        "com.todesktop.230313mzl4w4u92": "Cursor",
    ]

    init() {}

    func resolve(pid: pid_t, bundleID: String?) async -> Resolution? {
        if let r = await resolveInner(pid: pid, bundleID: bundleID) {
            lastGood[pid] = (r, Date())
            return r
        }
        if let entry = lastGood[pid], Date().timeIntervalSince(entry.time) < lastGoodTTL {
            return entry.resolution
        }
        return nil
    }

    private func resolveInner(pid: pid_t, bundleID: String?) async -> Resolution? {
        // Tier 1: AXDocument on focused window
        if let doc = resolveAXDocument(pid: pid) {
            if let repo = GitDirWalker.walkUpFindingGit(from: doc) {
                return Resolution(url: repo, confidence: .exact)
            }
        }

        // Tier 2: Manual pick cache
        if let cached = manualPicks[pid] {
            return Resolution(url: cached, confidence: .manual)
        }

        let title = resolveAXTitle(pid: pid)
        let rootName: String? = {
            guard let bid = bundleID, let title else { return nil }
            return parseRootName(from: title, appName: displayName(for: bid))
        }()

        // Tier 3: Currently-open workspaces (most reliable when no file is focused)
        if let bid = bundleID, appFolders[bid] != nil {
            let reader = recentsReader(for: bid)
            let open = (try? await reader.openWorkspaces()) ?? []

            // 3a: Match focused window's title against open workspace leaf names
            if let rootName, !rootName.isEmpty {
                for ws in open where ws.lastPathComponent == rootName {
                    if let repo = GitDirWalker.walkUpFindingGit(from: ws) {
                        return Resolution(url: repo, confidence: .heuristic)
                    }
                    return Resolution(url: ws, confidence: .heuristic)
                }
            }

            // 3b: If exactly one workspace is open, that's unambiguous
            if open.count == 1 {
                let ws = open[0]
                if let repo = GitDirWalker.walkUpFindingGit(from: ws) {
                    return Resolution(url: repo, confidence: .heuristic)
                }
                return Resolution(url: ws, confidence: .heuristic)
            }

            // 3c: Fall back to recents leaf match (legacy behavior)
            if let rootName, !rootName.isEmpty {
                let recents = (try? await reader.recents()) ?? []
                for recent in recents where recent.lastPathComponent == rootName {
                    if let repo = GitDirWalker.walkUpFindingGit(from: recent) {
                        return Resolution(url: repo, confidence: .heuristic)
                    }
                }
            }
        }

        return nil
    }

    func clearLastGood(pid: pid_t) {
        lastGood.removeValue(forKey: pid)
    }

    func setManualPick(pid: pid_t, url: URL) {
        manualPicks[pid] = url
    }

    func clearManualPick(pid: pid_t) {
        manualPicks.removeValue(forKey: pid)
    }

    private func resolveAXDocument(pid: pid_t) -> URL? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &windowRef) == .success else {
            return nil
        }
        let window = windowRef as! AXUIElement
        var docRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXDocumentAttribute as CFString, &docRef) == .success else {
            return nil
        }
        guard let docString = docRef as? String,
              let url = URL(string: docString) else {
            return nil
        }
        return url
    }

    private func resolveAXTitle(pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &windowRef) == .success else {
            return nil
        }
        let window = windowRef as! AXUIElement
        var titleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef) == .success else {
            return nil
        }
        return titleRef as? String
    }

    private func displayName(for bundleID: String) -> String? {
        switch bundleID {
        case "com.microsoft.VSCode": return "Visual Studio Code"
        case "com.todesktop.230313mzl4w4u92": return "Cursor"
        default: return nil
        }
    }

    private func parseRootName(from title: String, appName: String?) -> String? {
        var cleaned = title.trimmingCharacters(in: .whitespaces)
        // Strip leading dirty markers
        while cleaned.hasPrefix("●") || cleaned.hasPrefix("•") || cleaned.hasPrefix(" ") {
            cleaned.removeFirst()
            cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        }

        let separators = [" — ", " - "]
        var parts: [String] = [cleaned]
        for sep in separators {
            let split = cleaned.components(separatedBy: sep)
            if split.count > 1 {
                parts = split
                break
            }
        }

        // Drop trailing app-name segment
        if let appName = appName {
            while let last = parts.last, last.trimmingCharacters(in: .whitespaces) == appName {
                parts.removeLast()
            }
        }
        guard let candidate = parts.last?.trimmingCharacters(in: .whitespaces),
              !candidate.isEmpty,
              candidate != appName else {
            return nil
        }
        return candidate
    }

    private func recentsReader(for bundleID: String) -> RecentsReader {
        if let existing = recentsReaders[bundleID] {
            return existing
        }
        if let folder = appFolders[bundleID] {
            let reader = VSCodeFamilyRecentsReader(appFolder: folder)
            recentsReaders[bundleID] = reader
            return reader
        }
        let reader = NoOpRecentsReader()
        recentsReaders[bundleID] = reader
        return reader
    }
}
