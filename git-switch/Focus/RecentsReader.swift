import Foundation
import SQLite3

protocol RecentsReader {
    func recents() async throws -> [URL]
    func openWorkspaces() async throws -> [URL]
}

// MARK: - VSCode Family

final class VSCodeFamilyRecentsReader: RecentsReader {
    private let appFolder: String
    private var cache: [URL]?
    private var cacheTime: Date?
    private var openCache: [URL]?
    private var openCacheTime: Date?
    private let cacheTTL: TimeInterval = 5
    private let openCacheTTL: TimeInterval = 2

    init(appFolder: String) {
        self.appFolder = appFolder
    }

    func recents() async throws -> [URL] {
        if let cache, let cacheTime, Date().timeIntervalSince(cacheTime) < cacheTTL {
            return cache
        }
        let result = try await read()
        cache = result
        cacheTime = Date()
        return result
    }

    func openWorkspaces() async throws -> [URL] {
        if let openCache, let openCacheTime, Date().timeIntervalSince(openCacheTime) < openCacheTTL {
            return openCache
        }
        let result = readOpenWorkspaces()
        openCache = result
        openCacheTime = Date()
        return result
    }

    private func readOpenWorkspaces() -> [URL] {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let path = support
            .appendingPathComponent(appFolder)
            .appendingPathComponent("User/globalStorage/storage.json")
        guard let data = try? Data(contentsOf: path),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let backup = json["backupWorkspaces"] as? [String: Any] else {
            return []
        }
        var urls: [URL] = []
        if let folders = backup["folders"] as? [[String: Any]] {
            for entry in folders {
                if let s = entry["folderUri"] as? String, let u = URL(string: s) {
                    urls.append(u)
                }
            }
        }
        if let workspaces = backup["workspaces"] as? [[String: Any]] {
            for entry in workspaces {
                if let cfg = entry["configPath"] as? String, let u = URL(string: cfg) {
                    urls.append(u.deletingLastPathComponent())
                } else if let folder = entry["folderUri"] as? String, let u = URL(string: folder) {
                    urls.append(u)
                }
            }
        }
        return urls
    }

    private func read() async throws -> [URL] {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let vscdb = support
            .appendingPathComponent(appFolder)
            .appendingPathComponent("User/globalStorage/state.vscdb")

        if FileManager.default.fileExists(atPath: vscdb.path) {
            return try await readVSCDB(vscdb)
        }

        let jsonPath = support
            .appendingPathComponent(appFolder)
            .appendingPathComponent("storage.json")

        if FileManager.default.fileExists(atPath: jsonPath.path) {
            return try readJSON(jsonPath)
        }

        return []
    }

    private func readVSCDB(_ url: URL) async throws -> [URL] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return []
        }
        defer { sqlite3_close(db) }

        let query = "SELECT value FROM ItemTable WHERE key = 'history.recentlyOpenedPathsList'"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else {
            sqlite3_finalize(stmt)
            return []
        }
        defer { sqlite3_finalize(stmt) }

        var urls: [URL] = []
        if sqlite3_step(stmt) == SQLITE_ROW {
            if let text = sqlite3_column_text(stmt, 0) {
                let jsonString = String(cString: text)
                urls = parseRecentsJSON(jsonString)
            }
        }
        return urls
    }

    private func readJSON(_ url: URL) throws -> [URL] {
        let data = try Data(contentsOf: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let openedPathsList = json["openedPathsList"] as? [String: Any],
              let entries = openedPathsList["entries"] as? [[String: Any]] else {
            return []
        }
        return entries.compactMap { entry -> URL? in
            if let folderUri = entry["folderUri"] as? String {
                return URL(string: folderUri)
            }
            if let workspace = entry["workspace"] as? [String: Any],
               let configPath = workspace["configPath"] as? String {
                return URL(fileURLWithPath: configPath).deletingLastPathComponent()
            }
            return nil
        }
    }
}

private func parseRecentsJSON(_ jsonString: String) -> [URL] {
    guard let data = jsonString.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let entries = json["entries"] as? [[String: Any]] else {
        return []
    }
    return entries.compactMap { entry -> URL? in
        if let folderUri = entry["folderUri"] as? String {
            return URL(string: folderUri)
        }
        if let workspace = entry["workspace"] as? [String: Any],
           let configPath = workspace["configPath"] as? String {
            return URL(fileURLWithPath: configPath).deletingLastPathComponent()
        }
        return nil
    }
}

// MARK: - No-op

struct NoOpRecentsReader: RecentsReader {
    func recents() async throws -> [URL] { [] }
    func openWorkspaces() async throws -> [URL] { [] }
}
