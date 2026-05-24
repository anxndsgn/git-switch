import Foundation

actor GitService {
    static let shared = GitService()

    private let gitURL: URL
    private let envPATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

    init() {
        gitURL = Self.resolveGitBinary()
    }

    static func resolveGitBinary() -> URL {
        let candidates = [
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
            "/usr/bin/git",
        ]
        let fm = FileManager.default
        for path in candidates {
            if fm.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        // Fallback via xcrun
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        task.arguments = ["-f", "git"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !path.isEmpty,
               fm.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        } catch {
            // ignore
        }
        return URL(fileURLWithPath: "/usr/bin/git")
    }

    // MARK: - Global

    func globalIdentity() async throws -> GitIdentity {
        let name = try await getGlobal("user.name")
        let email = try await getGlobal("user.email")
        return GitIdentity(name: name, email: email)
    }

    func setGlobalIdentity(_ identity: Identity) async throws {
        _ = try await run(["config", "--global", "user.name", identity.name])
        _ = try await run(["config", "--global", "user.email", identity.email])
    }

    private func getGlobal(_ key: String) async throws -> String? {
        let result = try await run(["config", "--global", "--get", key])
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Local

    func localIdentity(repo: URL) async throws -> GitIdentity {
        let name = try await getLocal("user.name", repo: repo)
        let email = try await getLocal("user.email", repo: repo)
        return GitIdentity(name: name, email: email)
    }

    func setLocalIdentity(_ identity: Identity, repo: URL) async throws {
        _ = try await run(["-C", repo.path, "config", "--local", "user.name", identity.name])
        _ = try await run(["-C", repo.path, "config", "--local", "user.email", identity.email])
    }

    func unsetLocal(repo: URL) async throws {
        _ = try? await run(["-C", repo.path, "config", "--local", "--unset", "user.name"])
        _ = try? await run(["-C", repo.path, "config", "--local", "--unset", "user.email"])
    }

    private func getLocal(_ key: String, repo: URL) async throws -> String? {
        let result = try? await run(["-C", repo.path, "config", "--local", "--get", key])
        let trimmed = result?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    func toplevel(forFile fileURL: URL) async throws -> URL? {
        let dir = fileURL.deletingLastPathComponent().path
        let result = try? await run(["-C", dir, "rev-parse", "--show-toplevel"])
        let trimmed = result?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : URL(fileURLWithPath: trimmed)
    }

    // MARK: - Run

    @discardableResult
    private func run(_ args: [String]) async throws -> String {
        let task = Process()
        task.executableURL = gitURL
        task.arguments = args
        task.environment = ProcessInfo.processInfo.environment.merging(["PATH": envPATH]) { _, new in new }

        let outPipe = Pipe()
        let errPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = errPipe

        return try await withCheckedThrowingContinuation { continuation in
            task.terminationHandler = { process in
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: outData, encoding: .utf8) ?? ""
                let errorOutput = String(data: errData, encoding: .utf8) ?? ""

                if process.terminationStatus == 0 {
                    continuation.resume(returning: output)
                } else {
                    let msg = errorOutput.isEmpty ? output : errorOutput
                    continuation.resume(throwing: NSError(domain: "GitService",
                                                           code: Int(process.terminationStatus),
                                                           userInfo: [NSLocalizedDescriptionKey: msg]))
                }
            }
            do {
                try task.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
